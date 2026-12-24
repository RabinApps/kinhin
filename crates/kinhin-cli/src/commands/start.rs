//! `start`. `RunCommands+Start.swift` and `CommandSupport.swift`.

use kinhin_daemon::{Client, SetupError, Terminal, TerminalError};
use kinhin_schema::rpc::{FleetStatus, RpcMethod};

use super::control::refused;
use crate::failure::{AUTH, CONFIG, Failure, RUNTIME};
use crate::output::Output;
use crate::process::Machine;

const PAUSED: &str = ", but paused; `kinhin resume` lets it scale";

/// Starts the fleet of the daemon that runs, or a fleet that lasts until the process is asked to end.
pub(super) async fn run(machine: Machine, output: &mut Output) -> Result<u8, Failure> {
    let client = machine.client();
    if client.is_alive().await {
        let done = start(&client).await?;
        output.print(&done);
        return Ok(0);
    }
    let ended = machine.listen()?;
    let config = machine.paths().config();
    let (workshop, writer) = machine.workshop()?;
    let terminal = Terminal {
        workshop,
        writer,
        daemon: client,
    };
    let result = terminal.run(ended, |text| output.print(text)).await;
    let result = result.map_err(|error| match error {
        TerminalError::Setup(SetupError::NoAccount) => {
            let config = config.display();
            Failure::new(
                format!("config has no forge yet — set your repo (or a gitea: section) in {config} first"),
                CONFIG,
            )
        }
        TerminalError::Setup(SetupError::NoToken(_)) => Failure::new(
            "no account has a token stored. See: kinhin auth list, then kinhin auth set --account NAME",
            AUTH,
        ),
        TerminalError::Setup(error @ SetupError::Credentials(_)) => Failure::new(error.to_string(), AUTH),
        error => error.into(),
    });
    result.and(Ok(0))
}

/// Starts the daemon's fleet. It answers yes to a start that its engine then refused: only the status tells.
async fn start(client: &Client) -> Result<String, Failure> {
    let paused = |status: &FleetStatus, otherwise: &'static str| if status.paused { PAUSED } else { otherwise };
    let before = client.status(false).await.map_err(refused)?;
    if before.running {
        return Ok(format!("the daemon's fleet is already running{}", paused(&before, "")));
    }
    client.command(RpcMethod::Start, None).await.map_err(refused)?;
    let after = client.status(false).await.map_err(refused)?;
    if after.running {
        let how = paused(&after, " (`kinhin stop` stops it)");
        return Ok(format!("daemon fleet started{how}"));
    }
    let alerts = after.alerts.unwrap_or_default();
    let why = alerts.iter().find(|alert| alert.source == "startup").map_or_else(
        || "the fleet did not start; `kinhin logs` may say why".to_owned(),
        |alert| format!("the fleet did not start: {}", alert.message),
    );
    Err(Failure::new(why, RUNTIME))
}
