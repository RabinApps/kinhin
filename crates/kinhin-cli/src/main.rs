//! The `kinhin-rs` command: an early version of `kinhin` in Rust.
#![forbid(unsafe_code)]

use std::process::ExitCode;

use kinhin_cli::Process;

/// Makes the one async runtime of the process.
#[tokio::main]
async fn main() -> ExitCode {
    ExitCode::from(kinhin_cli::run(Process::current()).await)
}
