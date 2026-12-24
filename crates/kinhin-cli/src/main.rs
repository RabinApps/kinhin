//! The `kinhin-rs` command: an early version of `kinhin` in Rust.
#![forbid(unsafe_code)]

use std::env;
use std::io::{stdin, stdout};
use std::process::ExitCode;

use kinhin_cli::Process;
use kinhin_daemon::{HOST_SUPERVISOR_ARGUMENT, supervise_host_runner};
use tokio::runtime::Runtime;

fn main() -> ExitCode {
    // The daemon starts this program again to look after a runner on the machine itself. That needs no async runtime.
    if env::args_os()
        .nth(1)
        .is_some_and(|argument| argument == HOST_SUPERVISOR_ARGUMENT)
    {
        supervise_host_runner(&mut stdin(), &mut stdout());
        return ExitCode::SUCCESS;
    }
    #[cfg(windows)]
    if env::args_os()
        .nth(1)
        .is_some_and(|argument| argument == kinhin_daemon::TASK_SUPERVISOR_ARGUMENT)
    {
        // An exit code of Windows can be larger than an `ExitCode` holds.
        std::process::exit(kinhin_daemon::supervise_task());
    }
    run()
}

/// Makes the one async runtime of the process.
fn run() -> ExitCode {
    // Only a system that starts no thread any more has none.
    Runtime::new().map_or(ExitCode::FAILURE, |runtime| {
        let code = runtime.block_on(kinhin_cli::run(Process::current()));
        // A thread can still wait for a line that nobody will type. The commands have waited for everything else.
        runtime.shutdown_background();
        ExitCode::from(code)
    })
}
