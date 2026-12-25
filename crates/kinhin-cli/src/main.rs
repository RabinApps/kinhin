//! The `kinhin` command in Rust, an early version.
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
    #[cfg(unix)]
    if let Some(code) = detach() {
        return code;
    }
    #[cfg(windows)]
    if env::args_os()
        .nth(1)
        .is_some_and(|argument| argument == kinhin_daemon::TASK_SUPERVISOR_ARGUMENT)
    {
        let code = kinhin_daemon::supervise_task();
        // An exit code of Windows can be larger than an `ExitCode` holds. Only then: `exit` skips the end of a program, where
        // the coverage tool writes what ran.
        let Ok(code) = u8::try_from(code).or(Err(code)).map_err(std::process::exit);
        return ExitCode::from(code);
    }
    #[cfg(target_os = "linux")]
    if let Some(command) = kinhin_cli::OutsideCommand::of(env::args_os()) {
        return ExitCode::from(command.run(Process::current()));
    }
    run()
}

/// `kinhin sandbox detach PROGRAM ARGUMENTS`: becomes that program, without a connection to `launchd`. Only kinhin itself
/// starts a run like this, so the help does not name it. `None` for any other command.
#[cfg(unix)]
fn detach() -> Option<ExitCode> {
    /// Nothing was run.
    const NOT_RUN: u8 = 98;

    let mut arguments = env::args_os().skip(1);
    let command: Vec<_> = arguments.by_ref().take(2).collect();
    if command != ["sandbox", "detach"] {
        return None;
    }
    let arguments: Vec<_> = arguments.collect();
    let this = env::current_exe().and_then(std::fs::canonicalize).unwrap_or_default();
    eprintln!("kinhin: {}", kinhin_features::sandbox::detach(&this, &arguments));
    Some(ExitCode::from(NOT_RUN))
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
