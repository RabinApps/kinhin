//! The binary itself, on every system. `e2e.rs` has the rest, on Unix.

use std::process::Command;

fn kinhin(folder: &std::path::Path, arguments: &[&str]) -> (Option<i32>, String, String) {
    let output = Command::new(env!("CARGO_BIN_EXE_kinhin-rs"))
        .args(arguments)
        .env("KINHIN_SUPPORT_DIR", folder)
        .env("KINHIN_TOKEN_STORE", "env")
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
