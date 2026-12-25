//! `watch`. `RunCommands.watch`.

use kinhin_daemon::Error;
use tokio::time::sleep;

use super::live::{REFRESH, REFRESHING, until_left};
use super::status::timestamp;
use crate::failure::Failure;
use crate::output::Output;
use crate::process::Machine;
use crate::report::report;

/// Shows the status again and again until Ctrl-C. A daemon that ends or breaks meanwhile can come back.
pub(super) async fn run(machine: &Machine, output: &mut Output) -> Result<u8, Failure> {
    until_left(machine, async {
        loop {
            let frame = frame(machine).await?;
            output.clear_screen("\n");
            output.print(&frame);
            sleep(REFRESH).await;
        }
    })
    .await
}

async fn frame(machine: &Machine) -> Result<String, Failure> {
    let status = machine.client().status(true).await;
    let now = timestamp(machine.clock.wall())?;
    Ok(match status {
        Ok(status) => format!("{}\n{REFRESHING}", report(&status, now)),
        Err(Error::ConnectionFailed { .. }) => "daemon not running…".to_owned(),
        Err(error) => format!("daemon error: {error} (retrying every 2s — Ctrl-C to exit)"),
    })
}
