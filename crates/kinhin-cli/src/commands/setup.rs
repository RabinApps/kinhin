//! `setup repair`. `SetupRepairCommand.swift`, for the only thing this version can install.

use kinhin_daemon::{HostAgentInstaller, InstallError, host_agents};
use tokio::task::spawn_blocking;

use crate::arguments::RepairTarget;
use crate::failure::{Failure, RUNTIME};
use crate::output::Output;
use crate::process::Machine;

/// Installs `target` unless it is there.
pub(super) async fn repair(machine: Machine, target: RepairTarget, output: &mut Output) -> Result<u8, Failure> {
    let source = machine.agent_source.clone();
    let (workshop, writer) = machine.workshop()?;
    let log = workshop.log.clone();
    let writing = spawn_blocking(|| writer.run());
    let agents = host_agents(workshop.outline().as_ref());
    let installer = HostAgentInstaller::new(workshop.paths.support(), agents, source, workshop.os, log.clone());
    let result = match target {
        RepairTarget::HostAgent => host_agent(&installer, output).await,
    };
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
