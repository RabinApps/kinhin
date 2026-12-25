//! `setup repair` and `setup status`. `SetupRepairCommand.swift`.

mod docker;
pub(super) mod status;
mod tools;

use kinhin_daemon::{HostAgentInstaller, InstallError, InstallableTool, host_agents};
use kinhin_domain::HostOs;
use tokio::task::spawn_blocking;

use crate::arguments::{RepairTarget, SetupCommand};
use crate::failure::{Failure, RUNTIME};
use crate::output::Output;
use crate::process::Machine;

/// Runs `command`.
pub(super) async fn run(machine: Machine, command: SetupCommand, output: &mut Output) -> Result<u8, Failure> {
    match command {
        SetupCommand::Status(format) => status::status(machine, format, output).await,
        SetupCommand::Repair { target } => repair(machine, target, output).await,
    }
}

/// Installs `target` unless it is there.
async fn repair(machine: Machine, target: RepairTarget, output: &mut Output) -> Result<u8, Failure> {
    match target {
        RepairTarget::HostAgent => repair_host_agent(machine, output).await,
        RepairTarget::Docker { method, yes } => {
            let (tool, method) = (InstallableTool::Docker, method.as_deref());
            if machine.tools.facts.os == HostOs::Linux {
                let installer = tools::installer(&machine, tool, method)?;
                docker::repair(machine, &installer, yes, output).await
            } else {
                tools::install(&machine, tool, method, output).await
            }
        }
        RepairTarget::Container => tools::install(&machine, InstallableTool::Container, None, output).await,
        RepairTarget::Tart => tools::install(&machine, InstallableTool::Tart, None, output).await,
    }
}

async fn repair_host_agent(machine: Machine, output: &mut Output) -> Result<u8, Failure> {
    let source = machine.agent_source.clone();
    let (workshop, writer) = machine.workshop()?;
    let log = workshop.log.clone();
    let writing = spawn_blocking(|| writer.run());
    let agents = host_agents(workshop.outline().as_ref());
    let installer = HostAgentInstaller::new(workshop.paths.support(), agents, source, workshop.os, log.clone());
    let result = host_agent(&installer, output).await;
    log.close();
    // The log is where one would say that writing it failed.
    drop(writing.await);
    result.map_err(not_installed).and(Ok(0))
}

#[allow(clippy::needless_pass_by_value, reason = "for `map_err`")]
fn not_installed(error: InstallError) -> Failure {
    Failure::new(format!("host runner agent install failed: {error}"), RUNTIME)
}

async fn host_agent(installer: &HostAgentInstaller, output: &mut Output) -> Result<(), InstallError> {
    if installer.is_installed().await? {
        output.print("host runner agent already installed");
        return Ok(());
    }
    output.print("installing the runner agent for host runs…");
    let done = installer.install().await?;
    output.print(&format!("installed {done}"));
    Ok(())
}
