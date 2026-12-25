//! Runs the daemon for the Task Scheduler of Windows, without a window of its own or for the daemon.
#![forbid(unsafe_code)]
#![cfg_attr(windows, windows_subsystem = "windows")]

use std::env;
use std::process::ExitCode;

fn main() -> ExitCode {
    ExitCode::from(kinhin_cli::keep_daemon(env::args_os().nth(1)))
}
