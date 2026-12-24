//! The kinhin command.
#![forbid(unsafe_code)]

use std::process::ExitCode;

/// The Rust command serves nothing yet. It says so and fails, so that no script mistakes it for the Swift one.
fn main() -> ExitCode {
    eprintln!("kinhin-rs is not ready for use yet: use the kinhin command");
    ExitCode::FAILURE
}
