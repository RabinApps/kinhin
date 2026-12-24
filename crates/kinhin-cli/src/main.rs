//! The `kinhin-rs` command: an early version of `kinhin` in Rust.
#![forbid(unsafe_code)]

use std::env;
use std::io::{stdin, stdout};
use std::process::ExitCode;

use kinhin_cli::Process;
use kinhin_daemon::{HOST_SUPERVISOR_ARGUMENT, supervise_host_runner};

fn main() -> ExitCode {
    // The daemon starts this program again to look after a runner on the machine itself. That needs no async runtime.
    if env::args_os()
        .nth(1)
        .is_some_and(|argument| argument == HOST_SUPERVISOR_ARGUMENT)
    {
        supervise_host_runner(&mut stdin(), &mut stdout());
        return ExitCode::SUCCESS;
    }
    run()
}

/// Makes the one async runtime of the process.
#[tokio::main]
async fn run() -> ExitCode {
    ExitCode::from(kinhin_cli::run(Process::current()).await)
}
