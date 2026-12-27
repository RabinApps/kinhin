//! The `kinhin` command in Rust, an early version.
#![forbid(unsafe_code)]

use std::env;
use std::ffi::OsString;
use std::future::Future;
use std::io::{stdin, stdout};
use std::process::ExitCode;
use std::sync::Arc;

use kinhin_cli::Process;
use kinhin_daemon::{DaemonSocket, HOST_SUPERVISOR_ARGUMENT, RELAY_ARGUMENT, relay, supervise_host_runner};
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
    // The app starts this program again on Windows to reach the daemon.
    if let Some(socket) = relayed_socket(env::args_os()) {
        return run(async {
            relay(
                Arc::new(DaemonSocket::new(socket)),
                tokio::io::stdin(),
                tokio::io::stdout(),
            )
            .await;
            0
        });
    }
    run(kinhin_cli::run(Process::current()))
}

/// The path of the socket in `kinhin __app-relay PATH`. `None` for any other command.
fn relayed_socket(mut arguments: impl Iterator<Item = OsString>) -> Option<OsString> {
    arguments
        .nth(1)
        .filter(|argument| argument == RELAY_ARGUMENT)
        .and_then(|_| arguments.next())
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

/// Runs `command` in the one async runtime of the process, and returns its exit code.
fn run(command: impl Future<Output = u8>) -> ExitCode {
    // Only a system that starts no thread any more has none.
    Runtime::new().map_or(ExitCode::FAILURE, |runtime| {
        let code = runtime.block_on(command);
        // A thread can still wait for a line that nobody will type. The commands have waited for everything else.
        runtime.shutdown_background();
        ExitCode::from(code)
    })
}
