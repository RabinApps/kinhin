//! `TaskCheckTests.swift`.

use super::*;
use crate::tasks::samples::{Bench, FakeSecrets, Script, task};
use crate::tasks::{RunStatus, TaskProblem};

fn runs(run: &str) -> Task {
    Task {
        run: run.to_owned(),
        ..task("t")
    }
}

fn found(command: &str, version: Option<&str>) -> CheckedTool {
    CheckedTool {
        command: command.to_owned(),
        state: ToolState::Found,
        version: version.map(str::to_owned),
    }
}

const fn missing(command: String) -> CheckedTool {
    CheckedTool {
        command,
        state: ToolState::Missing,
        version: None,
    }
}

/// How often `part` is in `text`.
fn count(text: &str, part: &str) -> usize {
    text.matches(part).count()
}

#[test]
fn each_tool_is_looked_for_once_and_the_task_runs_unchanged() {
    let script = script::script(
        &runs("npm ci\ngo version\nif true; then\n  npm test\nfi\n$(whoami)"),
        HostOs::Linux,
    );
    assert_eq!(count(&script, "command -v 'npm'"), 1, "{script}");
    assert_eq!(count(&script, "command -v"), 2, "{script}");
    let run = "printf 'KINHIN_CHECK run=started\\n'\nnpm ci\ngo version\nif true; then\n  npm test\nfi\n$(whoami)\n";
    assert!(script.contains(run), "{script}");
    assert!(script.ends_with("\nexit $KINHIN_CHECK_RUN_EXIT\n"), "{script}");
}

#[test]
fn what_the_run_installs_is_there_before_the_look() {
    let install = "kinhin-toolchain install node@22 || exit 1\n";
    let script_of = |run: &str| script::script(&runs(run), HostOs::MacOs);
    let script = script_of(&format!("{install}# copied\nnode --version"));
    assert!(
        script.starts_with(&format!("set +e\n{install}KINHIN_TOOL=")),
        "{script}"
    );
    assert_eq!(count(&script, "toolchain install"), 1, "{script}");
    assert!(
        script.contains("run=started\\n'\n# copied\nnode --version\n"),
        "{script}"
    );
    for run in [
        "echo a\nkinhin-toolchain install node",
        "kinhin-toolchain install \\\n  node",
    ] {
        assert!(script_of(run).starts_with("set +e\nKINHIN_TOOL="), "{run}");
    }
}

#[test]
fn a_task_of_windows_is_checked_in_powershell() {
    let script_of = |isolation| {
        let task = Task {
            isolation,
            ..runs("npm ci\nif ($LASTEXITCODE) { exit $LASTEXITCODE }\nexit 1")
        };
        script::script(&task, HostOs::Windows)
    };
    let script = script_of(kinhin_config::TaskIsolation::None);
    assert!(
        script.contains("Get-Command -Name 'npm'") && !script.contains("-Name 'exit'"),
        "{script}"
    );
    assert!(
        script.contains("\n'KINHIN_CHECK run=started'\nnpm ci\nif ("),
        "{script}"
    );
    // In a container is a bash.
    assert!(script_of(kinhin_config::TaskIsolation::Strict).starts_with("set +e\n"));
}

#[test]
fn a_check_is_one_try_that_leaves_nothing() {
    let task = Task {
        retries: 5,
        artifacts: vec!["*.log".to_owned()],
        ..runs("node -v")
    };
    let once = checked(&task, 600, HostOs::Linux);
    assert_eq!((once.retries, once.artifacts.len(), once.notify), (0, 0, false));
    assert_eq!((once.concurrency, once.timeout), (TaskConcurrency::Allow, 600));
    let short = Task { timeout: 30, ..task };
    assert_eq!(checked(&short, 600, HostOs::Linux).timeout, 30);
}

#[test]
fn only_what_is_printed_before_the_task_tells_about_tools() {
    let mut printed = Printed::default();
    let text = "KINHIN_CHECK tool=node state=found version=go version go1.27 x\nnoise\r\nKINHIN_CHECK tool=\n\
                KINHIN_CHECK tool=set state=found\nKINHIN_CHECK tool=go state=missing\nKINHIN_CHECK tool=a state=found \
                version=\nKINHIN_CHECK run=started\nKINHIN_CHECK tool=go state=found\n";
    // In pieces, as a pipe gives them.
    for piece in text.as_bytes().chunks(7) {
        printed.take(std::str::from_utf8(piece).unwrap());
    }
    printed.take("KINHIN_CHECK tool=go state=found\n");
    assert_eq!(
        printed.tool("node".to_owned()),
        found("node", Some("go version go1.27 x"))
    );
    assert_eq!(printed.tool("set".to_owned()), found("set", None));
    assert_eq!(printed.tool("a".to_owned()), found("a", None));
    assert_eq!(printed.tool("go".to_owned()), missing("go".to_owned()));
    assert_eq!(printed.tool("cargo".to_owned()).state, ToolState::Unknown);
}

#[test]
fn a_run_that_prints_without_end_fills_no_memory() {
    let mut printed = Printed::default();
    for _ in 0..100 {
        printed.take(&"é".repeat(2_048));
    }
    assert!(printed.line.len() <= LONGEST_LINE && printed.end.len() <= 2 * KEPT + 4_096);
}

#[tokio::test(start_paused = true)]
async fn a_check_tells_what_the_run_printed_and_how_it_ended() {
    let prints = [
        "KINHIN_CHECK tool=node state=found version=v22\n",
        "KINHIN_CHECK run=started\nhello\n",
    ];
    let script = Script {
        prints: prints.map(str::to_owned).to_vec(),
        code: 2,
        ..Script::default()
    };
    let bench = Bench::new([script]);
    let mut started = Vec::new();
    let mut on_event = |event: RunEvent<'_>| {
        if let RunEvent::Started(record) = event {
            started.push(record.id.clone());
        }
    };
    let cancel = CancellationToken::new();
    let report = bench.runner.check(&runs("node -v"), 600, &cancel, &mut on_event).await;
    assert_eq!(report.tools, [found("node", Some("v22"))]);
    assert_eq!((report.run_status, report.run_exit_code), (RunStatus::Failed, Some(2)));
    assert_eq!(report.log_tail, prints.concat().trim_end());
    assert_eq!(started, [report.run_id.as_str()]);
    let stored = bench.runner.store.run("t", None).unwrap();
    assert_eq!((stored.id, stored.trigger), (report.run_id, RunTrigger::Check));
}

#[tokio::test(start_paused = true)]
async fn a_run_that_does_not_start_leaves_the_tools_unknown() {
    let refusal = super::super::StartError::Refused(TaskProblem::Sandbox {
        problem: super::super::SandboxProblem::UsersNeedMac {},
    });
    let bench = Bench::new([Script {
        refusal: Some(refusal),
        ..Script::default()
    }]);
    let report = bench
        .runner
        .check(&runs("node -v"), 600, &CancellationToken::new(), &mut |_| {})
        .await;
    assert_eq!(report.summary(), "1 tool not probed · the run failed (exit ?)");
    assert!(report.run_reason.is_some());
}

#[test]
fn a_value_that_was_given_stands_in_for_the_stored_one() {
    let stored = [("a", "old"), ("b", "stored")].map(|(item, value)| (item.to_owned(), Ok(value.to_owned())));
    let given = GivenSecrets {
        values: BTreeMap::from([("a".to_owned(), Secret::new("new".to_owned()))]),
        others: Arc::new(FakeSecrets(BTreeMap::from(stored))),
    };
    let read = |item| given.read(item).unwrap().map(|value| value.expose().clone());
    assert_eq!(
        [read("a"), read("b"), read("c")],
        [Some("new".to_owned()), Some("stored".to_owned()), None]
    );
}

/// What `/bin/sh` prints for `run`, with `path` and nothing else in its `PATH`.
#[cfg(unix)]
fn printed_by_sh(run: &str, path: &str) -> Printed {
    let mut command = std::process::Command::new("/bin/sh");
    let script = script::script(&runs(run), host::OS);
    let output = command.args(["-c", &script]).env("PATH", path).output().unwrap();
    let mut printed = Printed::default();
    printed.take(&String::from_utf8(output.stdout).unwrap());
    printed
}

#[cfg(unix)]
#[test]
fn a_real_shell_finds_what_is_there() {
    use std::os::unix::fs::PermissionsExt;

    let folder = tempfile::TempDir::new().unwrap();
    let tool = folder.path().join("a-tool");
    std::fs::write(&tool, "#!/bin/sh\necho 1.2.3\necho more\n").unwrap();
    std::fs::set_permissions(&tool, std::fs::Permissions::from_mode(0o755)).unwrap();
    let path = format!("/usr/bin:/bin:{}", folder.path().display());
    let printed = printed_by_sh("set -e\necho hi\na-tool --run\nno-such-tool", &path);
    let tools = ["set", "echo", "a-tool", "no-such-tool"].map(|name| printed.tool(name.to_owned()));
    let expected = [
        found("set", None),
        found("echo", None),
        found("a-tool", Some("1.2.3")),
        missing("no-such-tool".to_owned()),
    ];
    assert_eq!(tools, expected);
    assert!(
        printed.end.contains("run=started\nhi\n1.2.3\nmore\n"),
        "{}",
        printed.end
    );
}
