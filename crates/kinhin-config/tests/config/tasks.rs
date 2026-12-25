//! `tasks:`.

use std::collections::BTreeMap;

use kinhin_config::{
    ConfigError, CronExpression, MissedRuns, SandboxProfile, Task, TaskConcurrency, TaskIsolation, TaskRuntime,
    TaskSchedule, TaskSecret,
};
use kinhin_domain::HostOs;

use crate::support::{Disk, assert_loads, assert_refused, assert_refused_on, config, load_with, read};

/// A task called `t` with these keys.
fn yaml(keys: &str) -> String {
    format!("tasks: [{{name: t, run: x, {keys}}}]")
}

fn task(keys: &str) -> Task {
    config(&yaml(keys)).tasks.remove(0)
}

/// Checks that a task called `t` with these keys is refused with this text.
fn assert_keys_refused(cases: &[(&str, &str)]) {
    for (keys, expected) in cases {
        assert_eq!(read(&yaml(keys)).err(), Some(format!("config: {expected}")), "{keys}");
    }
}

fn secret(keychain: &str, in_environment: bool) -> TaskSecret {
    TaskSecret {
        keychain: keychain.to_owned(),
        in_environment,
    }
}

// Swift: TaskConfigTests.testMinimalTaskGetsSecureDefaults, testNoTasksKeyMeansNoTasks.
#[test]
fn a_task_is_kept_apart_unless_it_says_otherwise() {
    let minimal = Task {
        name: "hello".to_owned(),
        run: "echo hi".to_owned(),
        schedule: None,
        runtime: None,
        image: None,
        isolation: TaskIsolation::Strict,
        profile: SandboxProfile::Generic,
        timeout: 3600,
        retries: 0,
        concurrency: TaskConcurrency::Forbid,
        missed: MissedRuns::Skip,
        env: BTreeMap::new(),
        secrets: BTreeMap::new(),
        network: Vec::new(),
        artifacts: Vec::new(),
        allow_read: Vec::new(),
        inspect_tls: false,
        notify: true,
    };
    assert_eq!(config("tasks: [{name: ' hello ', run: ' echo hi '}]").tasks, [minimal]);
    assert_eq!(config("labels: [self-hosted]").tasks, []);
}

// Swift: TaskConfigTests.testFullTask.
#[test]
fn every_key_is_read() {
    let text = "
tasks:
  - name: nightly-backup
    run: ./backup.sh --full
    schedule:
      cron: '0 3 * * *'
      timezone: Europe/London
    runtime: docker
    image: ' alpine:3.20 '
    isolation: shared
    timeout: 30m
    retries: 2
    concurrency: queue
    missed: run-once
    env:
      REGION: eu
    secrets:
      API_KEY: backup-api-key
    network:
      - api.example.com
      - '*.s3.amazonaws.com'
    artifacts:
      - out/*.tar.gz
    notify: false
";
    let full = Task {
        name: "nightly-backup".to_owned(),
        run: "./backup.sh --full".to_owned(),
        schedule: Some(TaskSchedule::Cron {
            expression: CronExpression::parse("0 3 * * *").unwrap(),
            time_zone: "Europe/London".to_owned(),
            is_zone_written: true,
        }),
        runtime: Some(TaskRuntime::Docker),
        image: Some("alpine:3.20".to_owned()),
        isolation: TaskIsolation::Shared,
        profile: SandboxProfile::Generic,
        timeout: 1800,
        retries: 2,
        concurrency: TaskConcurrency::Queue,
        missed: MissedRuns::RunOnce,
        env: BTreeMap::from([("REGION".to_owned(), "eu".to_owned())]),
        secrets: BTreeMap::from([("API_KEY".to_owned(), secret("backup-api-key", false))]),
        network: vec!["api.example.com".to_owned(), "*.s3.amazonaws.com".to_owned()],
        artifacts: vec!["out/*.tar.gz".to_owned()],
        allow_read: Vec::new(),
        inspect_tls: false,
        notify: false,
    };
    assert_eq!(config(text).tasks, [full]);
}

// Swift: TaskMultiLineConfigTests.testAMultiLineCommandIsReadBackAsWritten.
#[test]
fn a_command_may_have_many_lines() {
    let text =
        r#"tasks: [{name: t, run: "cd /tmp\n\trm -f x # \"quoted\" \\n\r\necho done\u2028end\e", env: {A: "a\nb"}}]"#;
    let tasks = config(text).tasks;
    assert_eq!(
        tasks[0].run,
        "cd /tmp\n\trm -f x # \"quoted\" \\n\r\necho done\u{2028}end\u{1B}"
    );
    assert_eq!(tasks[0].env["A"], "a\nb");
}

// Swift: TaskConfigTests.testEveryScheduleAndNumericTimeout, and Duration's parser.
#[test]
fn durations_have_units() {
    for (text, seconds) in [
        ("90", 90),
        ("90s", 90),
        ("' 5M '", 300),
        ("6h", 21_600),
        ("1d", 86_400),
        ("2w", 1_209_600),
        ("99999999999999999999", i64::MAX),
        ("9000000000000000000w", i64::MAX),
    ] {
        let schedule = task(&format!("schedule: {{every: {text}}}")).schedule;
        assert_eq!(schedule, Some(TaskSchedule::Every(seconds)), "{text}");
    }
    assert_eq!(task("timeout: 1").timeout, 1);
    assert_eq!(task("timeout: 7d").timeout, 604_800);
}

// Swift: TaskConfigTests.testFullTask, testRejectsBadSettings.
#[test]
fn a_schedule_without_a_zone_is_in_that_of_the_host() {
    let expected = TaskSchedule::Cron {
        expression: CronExpression::parse("@daily").unwrap(),
        time_zone: "Europe/Paris".to_owned(),
        is_zone_written: false,
    };
    assert_eq!(task("schedule: {cron: '@daily'}").schedule, Some(expected));
}

// Swift: TaskConfigTests.testRejectsBadSettings, testUnknownTaskKeyIsReportedLikeAnyConfigTypo.
#[test]
fn a_bad_task_is_refused() {
    let longest = "n".repeat(64);
    assert_loads(&[&format!("tasks: [{{name: {longest}, run: x}}]")]);
    let longer = format!("tasks: [{{name: {longest}n, run: x}}]");
    let too_long = format!(
        "tasks[0].name must be letters, digits, '.', '_' or '-' (at most 64 characters, not starting with '.'), got \
         '{longest}n'"
    );
    assert_refused(&[(&longer, &too_long)]);
    assert_refused(&[
        (
            "tasks: [{run: x}]",
            "tasks[0].name must be letters, digits, '.', '_' or '-' (at most 64 characters, not starting with '.'), \
             got ''",
        ),
        (
            "tasks: [{name: ../etc, run: x}]",
            "tasks[0].name must be letters, digits, '.', '_' or '-' (at most 64 characters, not starting with '.'), \
             got '../etc'",
        ),
        (
            "tasks: [{name: .hidden, run: x}]",
            "tasks[0].name must be letters, digits, '.', '_' or '-' (at most 64 characters, not starting with '.'), \
             got '.hidden'",
        ),
        (
            "tasks: [{name: t}]",
            "tasks[0].run is required (the command or script to run)",
        ),
        (
            "tasks: [{name: t, run: ' '}]",
            "tasks[0].run is required (the command or script to run)",
        ),
        (
            "tasks: [{name: t, run: x}, {name: t, run: y}]",
            "tasks[1].name 't' is used twice",
        ),
        (
            "tasks: [{name: t, run: x, isolaton: none}]",
            "unknown key 'tasks[0].isolaton' — did you mean 'tasks[0].isolation'?. Unknown keys are rejected so a \
             typo cannot silently fall back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
        (
            "tasks: [{name: t, run: x, schedule: {crn: x}}]",
            "unknown key 'tasks[0].schedule.crn' — did you mean 'tasks[0].schedule.cron'?. Unknown keys are rejected \
             so a typo cannot silently fall back to a default; remove the key, or prefix a top-level note with 'x-'",
        ),
        (
            "tasks: [{name: t, run: x, isolation: loose}]",
            "tasks[0].isolation must be one of strict, shared, none, got 'loose'",
        ),
        (
            "tasks: [{name: t, run: x, profile: rust}]",
            "tasks[0].profile must be one of generic, node, xcode, got 'rust'",
        ),
        (
            "tasks: [{name: t, run: x, concurrency: maybe}]",
            "tasks[0].concurrency must be one of forbid, queue, allow, got 'maybe'",
        ),
        (
            "tasks: [{name: t, run: x, missed: sometimes}]",
            "tasks[0].missed must be one of skip, run-once, got 'sometimes'",
        ),
        (
            "tasks: [{name: t, run: x, runtime: vmware}]",
            "tasks[0].runtime must be one of tart, container, docker, sandboxed, got 'vmware'",
        ),
        (
            "tasks: [{name: t, run: x, image: ''}]",
            "tasks[0].image must not be empty",
        ),
        (
            "tasks: [{name: t, run: x, timeout: soon}]",
            "tasks[0].timeout: invalid duration 'soon': use a number and a unit, such as 90s, 30m, 6h or 1d",
        ),
        (
            "tasks: [{name: t, run: x, timeout: 0m}]",
            "tasks[0].timeout: invalid duration '0m': use a number and a unit, such as 90s, 30m, 6h or 1d",
        ),
        (
            "tasks: [{name: t, run: x, timeout: h}]",
            "tasks[0].timeout: invalid duration 'h': use a number and a unit, such as 90s, 30m, 6h or 1d",
        ),
        (
            "tasks: [{name: t, run: x, timeout: 8d}]",
            "tasks[0].timeout must be between 1s and 7d, got '8d'",
        ),
        (
            "tasks: [{name: t, run: x, timeout: []}]",
            "tasks[0].timeout must be Scalar",
        ),
        (
            "tasks: [{name: t, run: x, retries: 11}]",
            "tasks[0].retries must be between 0 and 10, got 11",
        ),
        (
            "tasks: [{name: t, run: x, retries: -1}]",
            "tasks[0].retries must be between 0 and 10, got -1",
        ),
    ]);
}

// Swift: TaskConfigTests.testRejectsBadSettings, for `schedule`.
#[test]
fn a_bad_schedule_is_refused() {
    assert_refused(&[
        (
            "tasks: [{name: t, run: x, schedule: {}}]",
            "tasks[0].schedule needs cron (with an optional timezone) or every",
        ),
        (
            "tasks: [{name: t, run: x, schedule: {timezone: UTC}}]",
            "tasks[0].schedule needs cron (with an optional timezone) or every",
        ),
        (
            "tasks: [{name: t, run: x, schedule: {cron: '0 * * * *', every: 1h}}]",
            "tasks[0].schedule has both cron and every; use one",
        ),
        (
            "tasks: [{name: t, run: x, schedule: {every: 1h, timezone: UTC}}]",
            "tasks[0].schedule.timezone applies to cron, not every",
        ),
        (
            "tasks: [{name: t, run: x, schedule: {every: 59s}}]",
            "tasks[0].schedule.every must be at least 1m, got '59s'",
        ),
        (
            "tasks: [{name: t, run: x, schedule: {every: often}}]",
            "tasks[0].schedule.every: invalid duration 'often': use a number and a unit, such as 90s, 30m, 6h or 1d",
        ),
        (
            "tasks: [{name: t, run: x, schedule: {cron: '0 * * * *', timezone: Mars/Olympus}}]",
            "tasks[0].schedule.timezone 'Mars/Olympus' is not an IANA time zone (Europe/London)",
        ),
        (
            "tasks: [{name: t, run: x, schedule: {cron: '61 * * * *'}}]",
            "tasks[0].schedule.cron: minute field '61': 61 is outside 0-59",
        ),
    ]);
    let error = load_with(&yaml("schedule: {cron: x}"), HostOs::MacOs, &Disk::default()).unwrap_err();
    assert!(matches!(error, ConfigError::Cron { .. }), "{error:?}");
}

// Swift: TaskConfigTests.testASecretCanAlsoBeAnEnvironmentVariable, testSecretValuesLiveOnlyInTheKeychainReference.
#[test]
fn a_secret_is_a_name_in_the_store() {
    let task = task("secrets: {API_TOKEN: report-token, _URL2: {keychain: ' db-url ', env: true}, C: {keychain: c}}");
    let expected = [
        ("API_TOKEN".to_owned(), secret("report-token", false)),
        ("_URL2".to_owned(), secret("db-url", true)),
        ("C".to_owned(), secret("c", false)),
    ];
    assert_eq!(task.secrets, BTreeMap::from(expected));
    assert_eq!(task.env, BTreeMap::new());
}

// Swift: TaskConfigTests.testRejectsBadSettings, testAnEnvSecretNeedsStrictIsolation.
#[test]
fn a_bad_variable_or_secret_is_refused() {
    assert_loads(&[
        &yaml("isolation: shared, secrets: {T: item}"),
        &yaml("isolation: none, secrets: {T: item}"),
    ]);
    assert_keys_refused(&[
        (
            "env: {1BAD: v}",
            "tasks[0].env has '1BAD': environment variable names use letters, digits and '_'",
        ),
        (
            "env: {'': v}",
            "tasks[0].env has '': environment variable names use letters, digits and '_'",
        ),
        ("env: {A: \"a\\0b\"}", "tasks[0].env.A must not contain NUL"),
        (
            "secrets: {A-B: item}",
            "tasks[0].secrets has 'A-B': environment variable names use letters, digits and '_'",
        ),
        (
            "secrets: {T: not a keychain name!}",
            "tasks[0].secrets.T must be a Keychain account name of letters, digits, '.', '_' or '-' (at most 128 \
             characters), got 'not a keychain name!'",
        ),
        (
            "secrets: {T: {keychain: not a keychain name!}}",
            "tasks[0].secrets.T must be a Keychain account name of letters, digits, '.', '_' or '-' (at most 128 \
             characters), got 'not a keychain name!'",
        ),
        (
            "secrets: {T: {keychain: item, env: maybe}}",
            "tasks[0].secrets.T.env must be Bool",
        ),
        (
            "secrets: {T: {keychain: item, extra: 1}}",
            "tasks[0].secrets.T.extra: unknown key 'extra': use keychain and env",
        ),
        (
            "secrets: {T: {value: item, env: true}}",
            "tasks[0].secrets.T.value: unknown key 'value': use keychain and env",
        ),
        ("secrets: {T: {env: true}}", "tasks[0].secrets.T is missing keychain"),
        ("secrets: {T: [item]}", "tasks[0].secrets.T must be Mapping"),
        (
            "env: {T: a}, secrets: {T: item}",
            "tasks[0]: T is set in both env and secrets",
        ),
        (
            "isolation: shared, secrets: {T: {keychain: item, env: true}}",
            "tasks[0].secrets.T: env: true needs isolation strict, because under isolation shared another job of \
             your user can read the environment",
        ),
        (
            "isolation: none, secrets: {T: {keychain: item, env: true}}",
            "tasks[0].secrets.T: env: true needs isolation strict, because under isolation none another job of your \
             user can read the environment",
        ),
    ]);
}

// Swift: ConfigLoader+Tasks.swift, `networkHost`.
#[test]
fn a_task_reaches_hosts_on_the_internet_and_named_ports_here() {
    let hosts = "network: [' API.example.com ', '*.example.com:443', 'localhost:3000', '127.0.0.1:80', '8.8.8.8', \
                 '100.63.0.1', '100.128.0.1', '172.15.0.1', '256.1.1.1', '1.2.3.4.5', '10.example.com', '.']";
    let expected = [
        "api.example.com",
        "*.example.com:443",
        "localhost:3000",
        "127.0.0.1:80",
        "8.8.8.8",
        "100.63.0.1",
        "100.128.0.1",
        "172.15.0.1",
        "256.1.1.1",
        "1.2.3.4.5",
        "10.example.com",
        ".",
    ];
    assert_eq!(task(hosts).network, expected);
    let has = |host: &str| format!("tasks[0].network has '{host}': ");
    for (problem, hosts) in [
        (
            "use a host name such as example.com or *.example.com[:443]",
            &[
                "https://example.com/path",
                "",
                "*",
                "a b",
                "a:0",
                "a:65536",
                "a:+80",
                "a:",
                "a:b",
                "::1",
                "a_b",
                "*.*.a",
            ][..],
        ),
        (
            "private and local network addresses are not allowed",
            &[
                "0.0.0.0",
                "10.0.0.1:80",
                "100.64.0.1",
                "100.127.255.255",
                "169.254.169.254",
                "172.16.0.1",
                "192.168.1.1",
                "224.0.0.1",
                "255.255.255.255",
                "10.1",
                "012.0.0.1",
                "0xa.0.0.1",
                "0x0a000001",
                "167772161",
                "192.168.257",
                "*.0.0.1",
                "*.1:80",
            ],
        ),
        (
            "a loopback host needs a port, such as localhost:3000",
            &[
                "localhost",
                "*.localhost",
                "app.localhost.",
                "127.0.0.1",
                "127.1",
                "0x7f000001",
                "2130706433",
                "6425673729",
            ],
        ),
    ] {
        for host in hosts {
            let expected = format!("{}{problem}", has(host));
            assert_keys_refused(&[(&format!("network: ['{host}']"), &expected)]);
        }
    }
}

// Swift: TaskConfigTests.testRejectsBadSettings, SandboxReadRulesTests.testAllowReadInTheConfig.
#[test]
fn a_bad_path_is_refused() {
    assert_eq!(task("artifacts: [' a/b..c ']").artifacts, ["a/b..c"]);
    assert_keys_refused(&[
        (
            "artifacts: ['']",
            "tasks[0].artifacts has '': use a path relative to the working directory, without '..'",
        ),
        (
            "artifacts: [/etc/passwd]",
            "tasks[0].artifacts has '/etc/passwd': use a path relative to the working directory, without '..'",
        ),
        (
            "artifacts: [~/x]",
            "tasks[0].artifacts has '~/x': use a path relative to the working directory, without '..'",
        ),
        (
            "artifacts: [a/../../outside]",
            "tasks[0].artifacts has 'a/../../outside': use a path relative to the working directory, without '..'",
        ),
    ]);
    assert_eq!(
        task("isolation: shared, allow_read: [~/Projects, ' /opt/sdk ']").allow_read,
        ["~/Projects", "/opt/sdk"]
    );
    assert_keys_refused(&[
        (
            "isolation: shared, allow_read: [relative]",
            "tasks[0].allow_read has 'relative': use an absolute path or ~/…, without '..' or wildcards",
        ),
        (
            "isolation: shared, allow_read: [~other/x]",
            "tasks[0].allow_read has '~other/x': use an absolute path or ~/…, without '..' or wildcards",
        ),
        (
            "isolation: shared, allow_read: [~/a/../.ssh]",
            "tasks[0].allow_read has '~/a/../.ssh': use an absolute path or ~/…, without '..' or wildcards",
        ),
        (
            "isolation: shared, allow_read: [/opt/./x]",
            "tasks[0].allow_read has '/opt/./x': use an absolute path or ~/…, without '..' or wildcards",
        ),
        (
            "isolation: shared, allow_read: ['/opt/*']",
            "tasks[0].allow_read has '/opt/*': use an absolute path or ~/…, without '..' or wildcards",
        ),
        (
            "isolation: shared, allow_read: ['~/.ssh']",
            "tasks[0].allow_read has '~/.ssh': it holds or contains keys or kinhin's own files",
        ),
    ]);
    assert_refused_on(
        HostOs::Windows,
        &[(
            "docker: {image: i}\ntasks: [{name: t, run: x, isolation: shared, allow_read: [/opt/sdk]}]",
            "tasks[0].allow_read: a Windows PC has no sandbox for tasks",
        )],
    );
}

// Swift: TaskConfigTests.testRejectsContradictoryIsolation, TaskProfileConfigTests,
// SandboxReadRulesTests.testAllowReadInTheConfig.
#[test]
fn keys_that_contradict_each_other_are_refused() {
    for (keys, is_sandboxed) in [
        ("isolation: strict", false),
        ("isolation: none", false),
        ("isolation: shared", true),
        ("isolation: shared, runtime: tart", false),
        ("isolation: strict, runtime: container, image: i", false),
        ("isolation: shared, runtime: sandboxed, profile: xcode", true),
        (
            "runtime: sandboxed, allow_read: [/opt/sdk], inspect_tls: true, network: [example.com]",
            true,
        ),
        ("runtime: sandboxed, inspect_tls: true, profile: node", true),
    ] {
        assert_eq!(task(keys).is_sandboxed(), is_sandboxed, "{keys}");
    }
    assert_keys_refused(&[
        (
            "isolation: none, profile: node",
            "tasks[0]: profile applies to the sandbox; remove it with isolation none",
        ),
        (
            "isolation: none, runtime: tart",
            "tasks[0]: isolation none runs on this Mac; remove runtime and image",
        ),
        (
            "isolation: none, image: alpine",
            "tasks[0]: isolation none runs on this Mac; remove runtime and image",
        ),
        (
            "isolation: none, network: [example.com]",
            "tasks[0]: network cannot be enforced with isolation none; remove it",
        ),
        (
            "isolation: none, allow_read: [/opt/sdk]",
            "tasks[0]: allow_read applies to the sandbox; remove it",
        ),
        (
            "isolation: strict, allow_read: [/opt/sdk]",
            "tasks[0]: allow_read applies to the sandbox; remove it",
        ),
        (
            "isolation: shared, runtime: tart, allow_read: [/opt/sdk]",
            "tasks[0]: allow_read applies to the sandbox; remove it",
        ),
        (
            "inspect_tls: true, network: [example.com]",
            "tasks[0]: inspect_tls applies to the sandbox; remove it",
        ),
        (
            "isolation: shared, inspect_tls: true",
            "tasks[0]: inspect_tls needs network hosts to inspect; add network or remove it",
        ),
        (
            "image: alpine",
            "tasks[0].image needs runtime tart, container or docker",
        ),
        (
            "runtime: sandboxed, image: alpine",
            "tasks[0].image needs runtime tart, container or docker",
        ),
    ]);
    assert_refused_on(
        HostOs::Linux,
        &[(
            "docker: {image: i}\ntasks: [{name: t, run: x, isolation: none, image: alpine}]",
            "tasks[0]: isolation none runs on this Linux host; remove runtime and image",
        )],
    );
}
