//! Running programs for real: `ShellTests` and its siblings in Swift.
//!
//! They run `sh`, which Windows has with Git.
#![cfg(test)]

mod guarded;
mod run;
#[cfg(unix)]
mod signals;
mod stopping;

use std::time::Duration;

use kinhin_core::command::{Command, CommandError, CommandRunner, Reach, SystemRunner};
use kinhin_domain::ShellResult;
use tokio_util::sync::CancellationToken;

/// Short periods, so that a test of them is short.
const fn quick(reach: Reach) -> SystemRunner {
    SystemRunner {
        reach,
        grace: Duration::from_millis(300),
        drain: Duration::from_millis(300),
    }
}

fn script(text: &str) -> Command {
    Command {
        timeout: Duration::from_secs(20),
        ..Command::new("sh", ["-c", text])
    }
}

async fn run(command: &Command) -> Result<ShellResult, CommandError> {
    SystemRunner::new(Reach::Process)
        .run(command, &CancellationToken::new())
        .await
}
