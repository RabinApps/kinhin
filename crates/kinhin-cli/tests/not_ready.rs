//! The command refuses to pretend it works.

use std::process::Command;

#[test]
fn says_it_is_not_ready_and_fails() {
    let output = Command::new(env!("CARGO_BIN_EXE_kinhin-rs")).output().unwrap();

    assert_eq!(output.status.code(), Some(1));
    assert!(output.stdout.is_empty());
    assert_eq!(
        String::from_utf8(output.stderr).unwrap(),
        "kinhin-rs is not ready for use yet: use the kinhin command\n"
    );
}
