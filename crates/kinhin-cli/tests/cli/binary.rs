//! The binary itself, on every system. `e2e.rs` has the rest, on Unix.

use std::path::Path;
use std::process::{Command, Stdio};
use std::thread::sleep;
use std::time::{Duration, Instant};

fn command(folder: &Path, arguments: &[&str]) -> Command {
    let mut command = Command::new(env!("CARGO_BIN_EXE_kinhin-rs"));
    command
        .args(arguments)
        .env("KINHIN_SUPPORT_DIR", folder)
        .env("KINHIN_TOKEN_STORE", "env")
        // Nothing here may find the services of whoever runs the tests.
        .env("KINHIN_LAUNCH_AGENTS_DIR", folder)
        .env("XDG_CONFIG_HOME", folder);
    command
}

fn kinhin(folder: &Path, arguments: &[&str]) -> (Option<i32>, String, String) {
    let output = command(folder, arguments).output().unwrap();
    let text = |bytes: Vec<u8>| String::from_utf8(bytes).unwrap();
    (output.status.code(), text(output.stdout), text(output.stderr))
}

#[test]
fn the_exit_code_and_the_streams_are_those_of_the_command() {
    let folder = tempfile::tempdir().unwrap();
    let (code, stdout, stderr) = kinhin(folder.path(), &["--version"]);
    assert_eq!(
        (code, stdout.starts_with("kinhin-rs "), stderr.as_str()),
        (Some(0), true, "")
    );
    let (code, stdout, stderr) = kinhin(folder.path(), &["nope"]);
    assert_eq!(
        (code, stdout.as_str(), stderr.starts_with("kinhin: ")),
        (Some(2), "", true)
    );
    let (code, ..) = kinhin(folder.path(), &["status"]);
    assert_eq!(code, Some(1));
    // There is no service in this folder, so nothing is restarted.
    let (code, stdout, stderr) = kinhin(folder.path(), &["daemon", "restart"]);
    let (expected, why) = if cfg!(windows) {
        (4, "kinhin cannot run as a service on Windows yet")
    } else {
        (1, "no daemon is installed")
    };
    assert_eq!((code, stdout.as_str()), (Some(expected), ""));
    assert!(stderr.starts_with(&format!("kinhin: {why}")), "{stderr}");
}

/// The daemon starts this program again beside each runner on the machine itself.
#[test]
fn it_is_also_what_looks_after_a_runner() {
    let folder = tempfile::tempdir().unwrap();
    // Standard input is empty, so there is no order in it.
    let (code, stdout, stderr) = kinhin(folder.path(), &["__host-runner"]);
    assert_eq!((code, stderr.as_str()), (Some(0), ""));
    assert!(stdout.starts_with("kinhin-host-runner: EOF"), "{stdout}");
}

/// Over the socket, or the named pipe on Windows. `e2e.rs` has more, on Unix.
#[test]
fn a_daemon_and_its_clients_talk() {
    let folder = tempfile::tempdir().unwrap();
    let mut daemon = command(folder.path(), &["daemon"])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .unwrap();
    let start = Instant::now();
    while kinhin(folder.path(), &["status"]).1 == "daemon: not running\n" && start.elapsed() < Duration::from_secs(30) {
        sleep(Duration::from_millis(100));
    }
    let status = kinhin(folder.path(), &["status"]);
    let second = kinhin(folder.path(), &["daemon"]);
    daemon.kill().unwrap();
    daemon.wait().unwrap();
    assert!(status.1.starts_with("engine: "), "{status:?}");
    assert_eq!(second.0, Some(4));
    assert!(second.2.contains("a daemon is already running"), "{second:?}");
    let after = kinhin(folder.path(), &["status"]);
    assert_eq!((after.0, after.1.as_str()), (Some(1), "daemon: not running\n"));
}
