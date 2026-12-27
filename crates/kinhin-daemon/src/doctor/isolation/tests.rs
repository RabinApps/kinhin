//! `DoctorReportTests` for isolation, the sandbox and the security advice.

use kinhin_fleet::{RefusalCode, RefusedAccount};
use kinhin_runtimes::DockerVersions;
use kinhin_schema::rpc::DoctorReply;

use super::*;
use crate::doctor::tests::{config, healthy};
use crate::doctor::{ConfigFound, Exam, report};

const HOST_ROUTE: &str = "runtimes: {default: docker, tart: {enabled: false}, \
                          routes: [{pattern: acme/api, runtime: host, consent: true}]}";

fn check(name: &'static str, is_ok: bool) -> Check {
    Check {
        name,
        is_ok,
        detail: "the detail".to_owned(),
        minimum: None,
    }
}

/// The report about a machine that has all it needs, but for `found`.
fn report_on(more: &str, found: IsolationFindings) -> DoctorReply {
    report(Exam {
        config: ConfigFound::Good(Box::new(config(more))),
        isolation: found,
        ..healthy()
    })
}

fn host(mode: HostSandboxMode, refusal: Option<&str>, has_agents: Result<bool, String>) -> IsolationFindings {
    IsolationFindings {
        host: Some(HostFindings {
            mode,
            refusal: refusal.map(str::to_owned),
            has_agents,
        }),
        ..IsolationFindings::default()
    }
}

#[test]
fn a_machine_without_findings_is_ready_and_says_what_isolates() {
    let reply = report_on("", IsolationFindings::default());
    assert!(reply.ready);
    assert_eq!((&reply.sandbox, &reply.host_runtime), (&None, &None));
    let security = reply.security.unwrap();
    assert_eq!(security.warnings, [""; 0]);
    assert_eq!(security.isolation.fleet_mode, None);
    assert_eq!(security.isolation.untrusted_default, "strict");
    for name in ["sandbox", "security", "hostRuntime"] {
        assert!(!reply.not_checked.iter().any(|other| other == name));
    }
}

/// `testHostSection`.
#[test]
fn jobs_on_the_machine_need_an_agent_and_no_isolation() {
    let warn = || HostSandboxMode::Warn(vec!["acme/api".to_owned()]);
    for (found, state, fix) in [
        (host(HostSandboxMode::Unisolated, None, Ok(true)), "ready", None),
        (host(warn(), None, Ok(true)), "ready", None),
        (
            host(warn(), None, Ok(false)),
            "missing",
            Some("kinhin setup repair host-agent"),
        ),
        (
            host(warn(), None, Err("no folder".to_owned())),
            "broken",
            Some("no folder"),
        ),
        (
            host(
                HostSandboxMode::Refuse("host route acme/api".to_owned()),
                Some("asks"),
                Ok(true),
            ),
            "broken",
            Some("asks"),
        ),
    ] {
        let reply = report_on(HOST_ROUTE, found);
        let section = reply.host_runtime.unwrap();
        assert_eq!((section.state.as_str(), section.fix.as_deref()), (state, fix));
        assert_eq!((section.ok, reply.ready), (fix.is_none(), fix.is_none()));
        assert_eq!(section.routes, ["acme/api"]);
        assert!(!section.warning.is_empty());
    }
}

/// `testSandboxSection`.
#[test]
fn a_sandboxed_task_needs_the_sandbox() {
    let task = "tasks: [{name: a, run: ls, isolation: shared}]";
    let with = |checks: Vec<Check>| IsolationFindings {
        sandbox: Some(checks),
        ..IsolationFindings::default()
    };
    let sandbox = report_on(task, with(vec![check("node", true)])).sandbox.unwrap();
    assert_eq!((sandbox.ok, sandbox.required, sandbox.fix), (true, true, None));
    let sandbox = report_on(task, with(vec![check("node", true), check("socat", false)]))
        .sandbox
        .unwrap();
    assert_eq!((sandbox.ok, sandbox.required), (false, true));
    assert!(sandbox.fix.unwrap().contains("socat"));
    assert_eq!(sandbox.checks.last().unwrap().detail, "the detail");
    // No command helps against this one.
    let sandbox = report_on(task, with(vec![check("user", false)])).sandbox.unwrap();
    assert_eq!((sandbox.ok, sandbox.fix), (false, None));

    // A host route only hears what it would mean.
    let found = IsolationFindings {
        sandbox: Some(vec![check("node", false)]),
        ..host(HostSandboxMode::Warn(vec!["acme/api".to_owned()]), None, Ok(true))
    };
    let reply = report_on(HOST_ROUTE, found);
    let sandbox = reply.sandbox.unwrap();
    assert_eq!(
        (sandbox.required, sandbox.host_would_block.len(), reply.ready),
        (false, 5, true)
    );
    let found = IsolationFindings {
        sandbox: Some(vec![check("node", false)]),
        ..host(HostSandboxMode::Unisolated, None, Ok(true))
    };
    assert_eq!(report_on(HOST_ROUTE, found).sandbox.unwrap().host_would_block, [""; 0]);
}

#[test]
fn a_task_that_cannot_run_is_named() {
    let found = IsolationFindings {
        blocked: vec![("a".to_owned(), "no Docker".to_owned())],
        ..IsolationFindings::default()
    };
    let reply = report_on("", found);
    let blocked = reply.blocked_tasks.first().unwrap();
    assert_eq!((blocked.name.as_str(), blocked.problem.as_str()), ("a", "no Docker"));
    assert!(!reply.ready);
}

/// `testSecuritySection`: advice alone is no reason not to be ready, a refused account is.
#[test]
fn what_strict_refuses_is_not_ready() {
    let pair = |key: &str| (key.to_owned(), "why".to_owned());
    let account = |name: &str| RefusedAccount {
        name: name.to_owned(),
        code: RefusalCode::NoOneJobLimit,
        reason: "why".to_owned(),
    };
    let refused = |entries: &[&str], accounts: &[&str]| IsolationFindings {
        refused: StrictRefusals {
            entries: entries.iter().copied().map(pair).collect(),
            accounts: accounts.iter().copied().map(account).collect(),
        },
        ..IsolationFindings::default()
    };
    for (entries, accounts, is_ready) in [
        (&["accounts.gitea on host"][..], &[][..], true),
        (&["accounts.gitea"], &["gitea"], false),
        (&["docker"], &[], false),
    ] {
        let reply = report_on("", refused(entries, accounts));
        let security = reply.security.unwrap();
        assert_eq!((security.ok, reply.ready), (is_ready, is_ready));
        assert_eq!(security.refused_accounts, accounts);
        assert_eq!(security.warnings, [format!("{}: why", entries.concat())]);
    }
}

#[test]
fn what_strict_bitbucket_jobs_wait_for_is_named() {
    let found = IsolationFindings {
        outside_lacks: ["socat is not installed".to_owned()].into(),
        ..IsolationFindings::default()
    };
    let warnings = report_on("", found).security.unwrap().warnings;
    assert_eq!(warnings, ["strict Bitbucket jobs wait: socat is not installed"]);
}

#[test]
fn everything_that_weakens_the_isolation_is_named() {
    let account = "{name: a, forge: gitea, scope: acme/api, instance: 'http://git.example.com', \
                   allow_insecure_http: true, isolation: none}";
    let more = "docker: {image: runner}\nisolation: none\nprojects: [{pattern: acme/api, isolation: shared}]\n\
                runner_sandbox: true\nruntimes: {default: docker, tart: {enabled: false}, \
                routes: [{pattern: acme/api, runtime: host, consent: true, isolation: none}]}";
    let config = crate::doctor::tests::config_with(HostOs::Linux, account, more);
    let mut exam = healthy();
    exam.docker.versions = Some(DockerVersions {
        desktop: None,
        runc: Some("1.1.0".to_owned()),
    });
    let found = IsolationFindings {
        has_plain_tokens: true,
        ..IsolationFindings::default()
    };
    let found = security(&config, &found, &exam.docker);
    assert!(found.ok);
    assert_eq!(found.insecure_http_accounts, ["a"]);
    let isolation = &found.isolation;
    assert_eq!(isolation.fleet_mode.as_deref(), Some("none"));
    assert!(isolation.runner_sandbox);
    assert_eq!(isolation.unisolated, ["the fleet", "account a", "route acme/api"]);
    assert_eq!(isolation.overrides.get("project acme/api").unwrap(), "shared");
    let starts = [
        "tokens are stored",
        "account 'a' sends",
        "isolation: none for the fleet",
        "isolation: none for account a",
    ];
    let starts = starts
        .into_iter()
        .chain(["isolation: none for route", "runc 1.1.0 has known"]);
    assert_eq!(found.warnings.len(), 6);
    for (warning, start) in found.warnings.iter().zip(starts) {
        assert!(warning.starts_with(start));
    }
}

/// The security of a Mac whose only account is on `forge`.
fn security_on_a_mac(forge: &str, more: &str) -> DoctorReplySecurity {
    let account = format!("{{name: team, forge: {forge}, scope: acme/api}}");
    let more = format!("runtimes: {{default: tart}}\nimage: base\n{more}");
    let config = crate::doctor::tests::config_with(HostOs::MacOs, &account, &more);
    security(&config, &IsolationFindings::default(), &healthy().docker)
}

/// `testSecuritySection`: the cache holds programs that the jobs of others run.
#[test]
fn a_cache_that_a_job_can_write_is_named() {
    let project = |more: &str| format!("projects: [{{pattern: acme/api, {more}}}]");
    for (more, is_writable) in [
        ("share_cache: true, isolation: none", true),
        ("share_cache: true, isolation: shared", false),
        ("share_cache: true", false),
        ("isolation: none", false),
    ] {
        let found = security_on_a_mac("github", &project(more));
        assert_eq!(found.shared_cache_writable, Some(is_writable), "{more}");
        let mut warnings = found.warnings.iter();
        let is_said = warnings.any(|text| text.starts_with("a project has share_cache on with isolation: none"));
        assert_eq!(is_said, is_writable, "{more}");
        assert!(found.ok, "it is advice");
    }
}

/// `testIsolationPosture`
#[test]
fn accounts_whose_runners_read_each_others_credentials_are_named() {
    let shared = "runners_per_vm: 2\nisolation: shared";
    for (forge, more, names) in [
        ("bitbucket", shared, &["team"][..]),
        ("github", shared, &[]),
        ("bitbucket", "runners_per_vm: 1\nisolation: shared", &[]),
        ("bitbucket", &*format!("{shared}\nrunner_sandbox: true"), &[]),
    ] {
        let found = security_on_a_mac(forge, more);
        let exposed = found.isolation.shared_guests_without_runner_users.unwrap();
        assert_eq!(exposed, names, "{forge} {more}");
        let warning = "account 'team' shares VMs between runners (runners_per_vm 2) and its forge does not keep them \
                       apart: runners in one VM can read each other's credentials";
        assert_eq!(found.warnings.iter().any(|text| text == warning), !names.is_empty());
    }
}

/// The task that `more` describes, on Linux.
fn problem(os: HostOs, more: &str, sandbox: Option<&[Check]>, docker: Option<&RuntimeHealth>) -> String {
    let config = config(&format!("tasks: [{{name: a, run: ls, {more}}}]"));
    task_problem(
        config.tasks.first().unwrap(),
        os,
        sandbox,
        docker,
        os == HostOs::MacOs,
        Some("no users"),
    )
    .unwrap_or_default()
}

#[test]
fn a_task_runs_where_all_it_needs_is_there() {
    let linux = |more, sandbox, docker| problem(HostOs::Linux, more, sandbox, docker);
    let (good, bad) = ([check("node", true)], [check("node", true), check("socat", false)]);
    let missing = RuntimeHealth::Missing {
        tool: "docker".to_owned(),
        fix: "install it".to_owned(),
    };
    let broken = RuntimeHealth::Broken("it does not answer".to_owned());
    let slow = RuntimeHealth::TimedOut("it is slow".to_owned());
    let (host, sandboxed, docker) = (
        "isolation: none",
        "isolation: shared",
        "isolation: strict, runtime: docker",
    );
    for (found, expected) in [
        (linux(host, None, Some(&broken)), ""),
        (linux(sandboxed, Some(&good), Some(&broken)), ""),
        (linux(sandboxed, None, None), ""),
        (linux(sandboxed, Some(&bad), None), "socat: the detail"),
        (linux("isolation: shared, profile: xcode", Some(&good), None), "Xcode"),
        (linux(docker, None, None), ""),
        (linux(docker, Some(&bad), Some(&RuntimeHealth::Ready)), ""),
        (
            linux(docker, None, Some(&missing)),
            "docker is not installed: install it",
        ),
        (linux(docker, None, Some(&broken)), "it does not answer"),
        (linux(docker, None, Some(&slow)), "it is slow"),
        (
            linux("isolation: strict, runtime: tart", None, None),
            "this Linux host has no Tart VMs",
        ),
        (problem(HostOs::Windows, host, None, None), ""),
        // Its administrator has not allowed it there.
        (problem(HostOs::MacOs, host, None, None), ""),
        (
            problem(HostOs::MacOs, "isolation: strict, runtime: sandboxed", None, None),
            "no users",
        ),
        (
            problem(HostOs::MacOs, sandboxed, Some(&bad), None),
            "tasks that run as your own user are off",
        ),
        (
            problem(HostOs::Windows, sandboxed, None, None),
            "the sandbox (runtime: sandboxed) is not",
        ),
    ] {
        assert!(found.contains(expected));
        assert_eq!(found.is_empty(), expected.is_empty());
    }
}

#[test]
fn a_mac_says_whether_tasks_can_have_a_user_of_their_own() {
    let users = IsolationUsers {
        fix: None,
        installed: false,
        ok: false,
        per_task_users: None,
        problems: Vec::new(),
        tool_problems: Vec::new(),
        users: Vec::new(),
    };
    let found = IsolationFindings {
        sandbox_user: Some(users.clone()),
        needs_sandbox_user: true,
        ..IsolationFindings::default()
    };
    // The tasks that need them are listed with the reason.
    let reply = report_on("", found);
    assert!(reply.ready);
    let told = reply.sandbox_user.unwrap();
    assert!(told.required);
    assert_eq!(told.status, users);
}

/// The loader refuses it too, but a task can come from a draft.
#[test]
fn a_container_cannot_hold_a_task_to_hosts() {
    let mut task = config("tasks: [{name: a, run: ls, isolation: strict, runtime: docker}]")
        .tasks
        .remove(0);
    task.network.push("example.com".to_owned());
    let found = task_problem(&task, HostOs::Linux, None, None, false, None).unwrap();
    assert!(found.contains("no host allow-list"));
}
