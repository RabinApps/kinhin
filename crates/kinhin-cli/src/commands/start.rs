//! `start`. `RunCommands+Start.swift` and `CommandSupport.swift`.

use std::path::Path;

use kinhin_daemon::{Client, SetupError, Terminal, TerminalError};
use kinhin_schema::rpc::{FleetStatus, RpcMethod};

use super::browser::Browser;
use super::control::refused;
use super::relay::sign_in::SignIn;
use crate::failure::{AUTH, CONFIG, Failure, RUNTIME};
use crate::output::Output;
use crate::process::Machine;

const PAUSED: &str = ", but paused; `kinhin resume` lets it scale";

/// Starts the fleet of the daemon that runs, or a fleet that lasts until the process is asked to end. With `relay` this
/// machine is signed in there first.
pub(super) async fn run(machine: Machine, relay: Option<String>, output: &mut Output) -> Result<u8, Failure> {
    let relay = relay.or_else(|| Some(machine.variable("KINHIN_RELAY_URL")?.to_string_lossy().into_owned()));
    let relay = relay.filter(|address| !address.is_empty());
    let (client, browser) = (machine.client(), Browser::new(&machine));
    if relay.is_none() && client.is_alive().await {
        return start(&client, output).await;
    }
    let (config, listen) = (machine.paths().config(), machine.listener());
    // Ctrl-C ends a sign-in like any other command, so that comes before anyone listens for it.
    let (workshop, writer) = if let Some(address) = relay {
        let (workshop, writer) = machine.workshop()?;
        let sign_in = SignIn {
            workshop: &workshop,
            client: &client,
            browser: Some(browser),
        };
        sign_in.ensure(&address, output).await?;
        if client.is_alive().await {
            return start(&client, output).await;
        }
        (workshop, writer)
    } else {
        machine.workshop()?
    };
    let ended = listen()?;
    let terminal = Terminal {
        workshop,
        writer,
        daemon: client,
        version: super::VERSION.to_owned(),
    };
    let result = terminal.run(ended, |text| output.print(text)).await;
    result.map_err(|error| not_started(error, &config))?;
    Ok(0)
}

/// What to do about a fleet that did not start.
fn not_started(error: TerminalError, config: &Path) -> Failure {
    match error {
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
    }
}

/// Starts the daemon's fleet. It answers yes to a start that its engine then refused: only the status tells.
async fn start(client: &Client, output: &mut Output) -> Result<u8, Failure> {
    let paused = |status: &FleetStatus, otherwise: &'static str| if status.paused { PAUSED } else { otherwise };
    let before = client.status(false).await.map_err(refused)?;
    if before.running {
        let how = paused(&before, "");
        output.print(&format!("the daemon's fleet is already running{how}"));
        return Ok(0);
    }
    client.command(RpcMethod::Start, None).await.map_err(refused)?;
    let after = client.status(false).await.map_err(refused)?;
    if after.running {
        let how = paused(&after, " (`kinhin stop` stops it)");
        output.print(&format!("daemon fleet started{how}"));
        return Ok(0);
    }
    let alerts = after.alerts.unwrap_or_default();
    let why = alerts.iter().find(|alert| alert.source == "startup").map_or_else(
        || "the fleet did not start; `kinhin logs` may say why".to_owned(),
        |alert| format!("the fleet did not start: {}", alert.message),
    );
    Err(Failure::new(why, RUNTIME))
}

#[cfg(test)]
mod tests {
    use kinhin_core::credentials::{CredentialError, StoreError};
    use kinhin_core::paths::Platform;

    use super::*;

    /// On every system, also where a test cannot damage the store of the one who runs it.
    #[test]
    fn a_store_that_cannot_be_read_is_an_auth_failure() {
        let platform = Platform::MacOs;
        let error = CredentialError::Store(StoreError::Unavailable { platform });
        let reason = error.to_string();
        let failure = not_started(SetupError::Credentials(error).into(), Path::new("config.yaml"));
        assert_eq!(failure, Failure::new(reason, AUTH));
    }
}
