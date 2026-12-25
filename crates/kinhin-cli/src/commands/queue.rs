//! `queue next` and `queue clear`. `QueuePinCommand.swift`.
//!
//! The forge owns the queue. A pin only decides for which job an instance starts first.

use kinhin_daemon::Error;
use kinhin_schema::rpc::{QueuedJobRequest, RpcMethod};

use super::control::refused;
use crate::arguments::QueueCommand;
use crate::failure::{Failure, RUNTIME, USAGE};
use crate::output::Output;
use crate::process::Machine;

const NO_DAEMON: &str = "no daemon running; pinning works through the daemon (kinhin daemon install)";

/// Exits with 0 when the daemon did it, 2 when no such job waits, and 4 when no daemon runs or it refused.
pub(super) async fn run(machine: &Machine, command: QueueCommand, output: &mut Output) -> Result<u8, Failure> {
    let client = machine.client();
    if !client.is_alive().await {
        return Err(Failure::new(NO_DAEMON, RUNTIME));
    }
    let (method, asked, done) = match command {
        QueueCommand::Next { id, at } => {
            let place = at.map(|at| format!(" at place {at}")).unwrap_or_default();
            let done = format!(
                "pinned {id}{place}: its runtime gets priority for the next VM when it can take one, pinned jobs in \
                 order. The forge still picks which job a runner takes."
            );
            // People count from 1.
            let index = at.map(|at| at.saturating_sub(1));
            (RpcMethod::PinQueuedJob, QueuedJobRequest { id, index }, done)
        }
        QueueCommand::Clear { id } => {
            let done = format!("cleared the pin on {id}");
            (RpcMethod::UnpinQueuedJob, QueuedJobRequest { id, index: None }, done)
        }
    };
    let result = client.command_with(method, &asked).await;
    result.map_err(|error| match error {
        // Only its text tells it from other refusals.
        Error::Rejected(why) if why.contains("no queued job") => Failure::new(why, USAGE),
        error => refused(error),
    })?;
    output.print(&done);
    Ok(0)
}
