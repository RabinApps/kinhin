//! The kinhin command. So far it runs the daemon and controls it; see `docs/plans/rust-flutter/08-cli.md` for the rest.
//!
//! Its texts, JSON documents and exit codes are those of the Swift command, except for the usage and help texts, which
//! are clap's. [`run`] is the whole command; the binary only makes the async runtime for it.
//!
//! | Module | What it does |
//! |---|---|
//! | `arguments` | The command line |
//! | `process` | What a command gets from the process it runs in |
//! | `commands` | The commands |
//! | `background` | What runs the daemon for the Task Scheduler of Windows |
//! | `failure` | How a command fails, and the exit code of that |
//! | `outside` | What kinhin calls itself for a runner outside its containers, on Linux |
//! | `output` | Text and JSON that cannot drive the terminal |
//! | `findings` | What the doctor found, for a person |
//! | `requirements` | What a token has to be allowed to do |
//! | `report` | The fleet's status for a person |
//! | `terminal` | Hides what a person types |
#![forbid(unsafe_code)]

mod arguments;
mod background;
mod commands;
mod failure;
mod findings;
mod output;
#[cfg(target_os = "linux")]
mod outside;
mod process;
mod report;
mod requirements;
mod terminal;

pub use background::keep_daemon;
#[cfg(target_os = "linux")]
pub use outside::OutsideCommand;
pub use process::{EndRequest, Executable, Process, RunInTerminal, ToolHost};
pub use terminal::Hidden;

use arguments::parse;

/// Runs the command `process` was started with, and returns its exit code:
///
/// | Code | Meaning |
/// |---|---|
/// | 0 | Done, or healthy |
/// | 1 | It ran, and something needs attention, such as no daemon; or a failure of no other kind |
/// | 2 | The command line is wrong |
/// | 3, 4, 5 | The config, the runtime or daemon, or a token is the problem |
/// | 130 | The user asked it to end before it was done |
pub async fn run(process: Process) -> u8 {
    let (machine, mut output) = process.split();
    match parse(&machine.arguments) {
        Ok(arguments) => {
            output.use_json(arguments.command.as_ref().is_some_and(arguments::Command::is_json));
            // On Windows it is too large to keep in the one of the caller.
            match Box::pin(commands::run(arguments.command, machine, &mut output)).await {
                Ok(code) => code,
                Err(failure) => output.fail(&failure),
            }
        }
        Err(stop) => stop.show(&mut output),
    }
}

/// Looks after the runner in the folder that `arguments` name, until that ends or `process` is asked to. Returns the exit
/// status.
#[cfg(target_os = "linux")]
pub async fn help_outside_runner(process: Process, arguments: Vec<String>) -> u8 {
    let (machine, mut output) = process.split();
    match machine.outside_helper(arguments) {
        Ok((helper, asked)) => helper.run(asked).await,
        Err(failure) => output.fail(&failure),
    }
}
