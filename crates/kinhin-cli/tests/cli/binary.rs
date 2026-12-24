//! The binary itself, on every system. `e2e.rs` has the rest, on Unix.

use std::process::Command;

fn kinhin(folder: &std::path::Path, arguments: &[&str]) -> (Option<i32>, String, String) {
    let output = Command::new(env!("CARGO_BIN_EXE_kinhin-rs"))
        .args(arguments)
        .env("KINHIN_SUPPORT_DIR", folder)
        .env("KINHIN_TOKEN_STORE", "env")
        // Nothing here may find the services of whoever runs the tests.
        .env("KINHIN_LAUNCH_AGENTS_DIR", folder)
        .env("XDG_CONFIG_HOME", folder)
        .output()
        .unwrap();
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
    assert_eq!(code, Some(if cfg!(windows) { 4 } else { 1 }));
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

/// There is no transport on Windows yet, so nobody could control a daemon there.
#[cfg(windows)]
#[test]
fn a_daemon_on_windows_says_that_it_cannot_serve() {
    let folder = tempfile::tempdir().unwrap();
    let (code, _, stderr) = kinhin(folder.path(), &["daemon"]);
    assert_eq!(code, Some(4));
    assert!(
        stderr.contains("the daemon's RPC is not available on Windows yet"),
        "{stderr}"
    );
}
