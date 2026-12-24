//! What only Unix has: signals and process groups.

use std::fs;
use std::path::Path;
use std::time::{Duration, Instant};

use kinhin_core::command::{Command, CommandRunner, Reach, SystemRunner, TIMED_OUT};
use rustix::process::{Pid, test_kill_process};
use tempfile::tempdir;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use crate::{quick, run, script};

fn timing_out(text: &str) -> Command {
    Command {
        timeout: Duration::from_millis(700),
        ..script(text)
    }
}

/// Whether the process whose id is in `file` ends soon.
async fn ends(file: &Path) -> bool {
    let id = fs::read_to_string(file).unwrap().trim().parse().unwrap();
    let process = Pid::from_raw(id).unwrap();
    for _ in 0..30 {
        // A zombie has ended too, but stays until somebody asks for its status.
        let state = fs::read_to_string(format!("/proc/{id}/stat")).unwrap_or_default();
        if test_kill_process(process).is_err() || state.contains(") Z ") {
            return true;
        }
        sleep(Duration::from_millis(100)).await;
    }
    false
}

#[tokio::test]
async fn a_command_may_clean_up_before_it_ends() {
    let command = timing_out("trap 'echo cleaned; exit 0' TERM; while :; do sleep 0.05; done");
    let result = SystemRunner::new(Reach::Process)
        .run(&command, &CancellationToken::new())
        .await
        .unwrap();
    assert_eq!((result.exit_code, result.stdout.as_str()), (TIMED_OUT, "cleaned\n"));
}

#[tokio::test]
async fn one_that_ignores_the_request_is_killed() {
    let started = Instant::now();
    let command = timing_out("trap '' TERM; while :; do sleep 0.05; done");
    let result = quick(Reach::Process)
        .run(&command, &CancellationToken::new())
        .await
        .unwrap();
    assert_eq!(result.exit_code, TIMED_OUT);
    assert!(started.elapsed() < Duration::from_secs(5));
}

/// The command ends when asked. What it started does not.
#[tokio::test]
async fn the_whole_group_is_killed() {
    let root = tempdir().unwrap();
    let file = root.path().join("pid");
    let command = timing_out(&format!(
        r#"sh -c "trap '' TERM; echo \$\$ > '{}'; exec sleep 30" & wait"#,
        file.display()
    ));
    let mut runner = quick(Reach::Group);
    runner.drain = Duration::from_mins(1);
    let started = Instant::now();
    let result = runner.run(&command, &CancellationToken::new()).await.unwrap();
    assert_eq!(result.exit_code, TIMED_OUT);
    assert!(started.elapsed() < Duration::from_secs(5));
    assert!(ends(&file).await);
}

/// A shell with job control gives each job its own group, which nothing here reaches.
#[tokio::test]
async fn a_process_that_left_the_group_does_not_hold_the_result() {
    for (text, exit_code) in [
        ("set -m; sleep 8 & echo done; exit 7", 7),
        ("set -m; sleep 8 & echo done; wait", TIMED_OUT),
    ] {
        let command = Command {
            program: "bash".into(),
            ..timing_out(text)
        };
        let started = Instant::now();
        let result = quick(Reach::Group)
            .run(&command, &CancellationToken::new())
            .await
            .unwrap();
        assert_eq!((result.exit_code, result.stdout.as_str()), (exit_code, "done\n"));
        assert!(started.elapsed() < Duration::from_secs(5), "{text}");
    }
}

#[tokio::test]
async fn a_signal_is_reported_by_its_number() {
    assert_eq!(run(&script("kill -9 $$")).await.unwrap().exit_code, 9);
}

#[tokio::test]
async fn runs_leave_no_file_open() {
    let open = || fs::read_dir("/dev/fd").unwrap().count();
    let runner = SystemRunner {
        drain: Duration::from_millis(10),
        ..quick(Reach::Process)
    };
    let command = script("sleep 1 & echo out");
    runner.run(&command, &CancellationToken::new()).await.unwrap();
    let before = open();
    for _ in 0..20 {
        runner.run(&command, &CancellationToken::new()).await.unwrap();
    }
    let after = open();
    // At least one for each run, if there were a leak. Other tests may open a few.
    assert!(after < before + 15, "{before} before, {after} after");
}
