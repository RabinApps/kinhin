//! The commands. `RunCommands.swift`.

mod alerts;
mod auth;
mod bundle;
mod config;
mod control;
mod doctor;
mod eta;
mod foreground;
mod heal;
mod image;
mod issue;
mod keychain;
mod reset;
mod sandbox;
mod secret;
mod service;
mod setup;
mod start;
mod status;
mod task;
mod telemetry;
mod toolchains;
mod update;
mod video;
mod workflow;

use kinhin_daemon::{Daemon, SocketDoorway};
use kinhin_domain::Redactor;

use crate::arguments::{AuthCommand, Command, ConfigCommand, SetupCommand, TelemetryCommand};
use crate::failure::Failure;
use crate::output::Output;
use crate::process::Machine;
use control::Action;

/// The version of this program, which the daemon reports too.
pub(crate) const VERSION: &str = env!("CARGO_PKG_VERSION");
/// How many log lines are shown when `-n` is no number, and the most there can be.
const LOG_LINES: (usize, usize) = (50, 5_000);

/// Runs `command` and returns the exit code of a command that did not fail.
pub(crate) async fn run(command: Command, machine: Machine, output: &mut Output) -> Result<u8, Failure> {
    match command {
        Command::Daemon { service: None } => Box::pin(daemon(machine)).await,
        Command::Daemon { service: Some(command) } => service::run(machine, command, output).await,
        Command::Status(format) => status::run(machine, format, output).await,
        Command::Start => Box::pin(start::run(machine, output)).await,
        Command::Stop(format) => control::run(&machine, Action::Stop, format, output).await,
        Command::Pause(format) => control::run(&machine, Action::Pause, format, output).await,
        Command::Resume(format) => control::run(&machine, Action::Resume, format, output).await,
        Command::Logs { count } => logs(&machine, &count, output),
        Command::Doctor { bundle: Some(file), .. } => bundle::run(machine, file.first(), output).await,
        Command::Doctor {
            format, check_tokens, ..
        } => doctor::run(machine, format, check_tokens, output).await,
        Command::Heal { format, decision: None } => heal::show(machine, format, output).await,
        Command::Heal {
            decision: Some(decision),
            ..
        } => heal::decide(&machine, &decision, output).await,
        Command::Eta { format, command } => eta::run(&machine, format, command, output).await,
        Command::Telemetry { format, command } => {
            let own = command.map(TelemetryCommand::format).unwrap_or_default();
            telemetry::run(machine, format.or(own), output).await
        }
        Command::Image { command } => image::run(machine, command, output).await,
        Command::Issue { print, json } => issue::run(machine, print, json, output).await,
        Command::Alerts { command } => alerts::run(machine, command, output).await,
        Command::Auth { set, command } => auth::run(machine, command.unwrap_or(AuthCommand::Set(set)), output).await,
        Command::Config { force, command } => {
            config::run(machine, command.unwrap_or(ConfigCommand::Init { force }), output).await
        }
        Command::Reset { scope, yes } => reset::run(machine, scope.as_deref(), yes, output).await,
        Command::Sandbox { command } => sandbox::run(machine, command, output).await,
        Command::Task { command } => task::run(machine, command, output).await,
        Command::Toolchains(asked) => toolchains::run(machine, asked, output).await,
        Command::Update(asked) => update::run(machine, asked, output).await,
        Command::KeychainVerify => keychain::verify(machine, output).await,
        Command::Version => {
            output.print(&format!("kinhin {VERSION}"));
            Ok(0)
        }
        Command::Video { command } => video::run(machine, command, output).await,
        Command::Workflow { command } => workflow::run(machine, command, output).await,
        Command::Setup { command } => setup::run(machine, command, output).await,
        Command::SetupStatus(format) => setup::run(machine, SetupCommand::Status(format), output).await,
    }
}

async fn daemon(machine: Machine) -> Result<u8, Failure> {
    // Before anything is started, so that a request to end is never missed.
    let ended = machine.listen()?;
    let (workshop, writer) = machine.workshop()?;
    let doorway = SocketDoorway::new(workshop.os.clone(), &workshop.paths);
    let daemon = Daemon {
        workshop,
        writer,
        doorway: std::sync::Arc::new(doorway),
        version: VERSION.to_owned(),
    };
    daemon.run(ended).await.map_err(Failure::from).and(Ok(0))
}

/// Shows the end of the log file.
fn logs(machine: &Machine, count: &str, output: &mut Output) -> Result<u8, Failure> {
    let (usual, most) = LOG_LINES;
    let count = count
        .parse::<i64>()
        .map_or(usual, |count| usize::try_from(count).unwrap_or(1));
    let count = count.clamp(1, most);
    let redactor = machine.redactor()?;
    let newest = newest_lines(machine, count);
    if newest.is_empty() {
        output.print(&format!(
            "no log lines yet; logs live at {}",
            machine.paths().logs().display()
        ));
    }
    for line in newest {
        output.print(&redactor.redact(&line));
    }
    Ok(0)
}

/// The last lines of the log file. A log that is missing or cannot be read is an empty one, as in Swift.
fn newest_lines(machine: &Machine, count: usize) -> Vec<String> {
    let log = std::fs::read(machine.paths().logs().join("kinhin.log")).unwrap_or_default();
    let log = String::from_utf8_lossy(&log);
    let newest = log.lines().rev().filter(|line| !line.is_empty()).take(count);
    let mut newest: Vec<_> = newest.map(ToOwned::to_owned).collect();
    newest.reverse();
    newest
}
