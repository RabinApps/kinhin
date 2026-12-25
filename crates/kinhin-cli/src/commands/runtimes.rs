//! `runtimes`: which runtimes take jobs, how much of the machine each has, and which jobs go where.
//! `RuntimesCommand.swift`.

mod route;
pub(super) mod show;
mod size;

use kinhin_daemon::{Client, SetupError, Workshop};
use serde_json::Value;

use super::control::refused;
use crate::arguments::{Runtimes, RuntimesCommand};
use crate::failure::{CONFIG, Failure, USAGE};
use crate::output::Output;
use crate::process::Machine;

pub(super) async fn run(machine: Machine, asked: Runtimes, output: &mut Output) -> Result<u8, Failure> {
    let client = machine.client();
    // Nobody writes the log: what goes wrong is the answer.
    let (workshop, _) = machine.workshop()?;
    match asked.command {
        Some(RuntimesCommand::Route { command }) => route::run(&workshop, &client, command, output).await,
        Some(RuntimesCommand::Size(size)) => size::run(&workshop, &client, size, output).await,
        None => {
            let found = workshop.runtimes_overview(!asked.no_health).await;
            let found = found.map_err(|error| without_config(error, CONFIG))?;
            if asked.json {
                output.print_json(&show::document(&found));
            } else {
                output.print(&show::text(&found));
            }
            Ok(0)
        }
    }
}

/// The `--json` document.
pub(super) async fn document(workshop: &Workshop, looks: bool) -> Result<Value, Failure> {
    let found = workshop.runtimes_overview(looks).await;
    let found = found.map_err(|error| without_config(error, CONFIG))?;
    Ok(serde_json::to_value(show::document(&found)).unwrap_or_default())
}

/// Why the config file is of no use here.
pub(super) fn without_config(error: SetupError, code: u8) -> Failure {
    let text = match error {
        SetupError::NoConfig(path) => format!("no config at {} — run: kinhin config init", path.display()),
        error => format!("config.yaml can't be used — {error}"),
    };
    Failure::new(text, code)
}

/// The same for a command that changes it, which was asked for something that cannot be.
fn unchangeable(error: SetupError) -> Failure {
    without_config(error, USAGE)
}

/// Has a daemon that runs use the new config file. Returns whether it does, or `None` when none runs.
pub(super) async fn reload(client: &Client) -> Option<Result<(), String>> {
    if !client.is_alive().await {
        return None;
    }
    let done = client.reload_config().await;
    Some(done.map_err(|error| refused(error).message))
}
