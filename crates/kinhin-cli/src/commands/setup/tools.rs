//! `setup repair docker`, `container` and `tart` with Homebrew. `SetupRepairCommand.install` and `ensureSoftnet`.

use std::sync::Arc;

use kinhin_daemon::{InstallableTool, Softnet, ToolInstallError, ToolInstaller};
use tokio_util::sync::CancellationToken;

use crate::failure::{CANCELLED, Failure, USAGE};
use crate::output::Output;
use crate::process::Machine;

/// What installs `tool` with `method`. One that there is not is a wrong command line, also when the tool is there already.
pub(super) fn installer(
    machine: &Machine,
    tool: InstallableTool,
    method: Option<&str>,
) -> Result<ToolInstaller, Failure> {
    let installer = ToolInstaller {
        host: machine.tools.facts,
        find: Arc::clone(&machine.tools.find),
        runner: Arc::clone(&machine.runner),
        redactor: Arc::new(machine.redactor()?),
    };
    let checked = installer.check_method(tool, method);
    checked
        .map_err(|error| Failure::new(error.to_string(), USAGE))
        .map(|()| installer)
}

/// Installs `tool` unless it is there. A request to end the process also ends the command that runs then.
pub(super) async fn install(
    machine: &Machine,
    tool: InstallableTool,
    method: Option<&str>,
    output: &mut Output,
) -> Result<u8, Failure> {
    let (installer, ended) = (installer(machine, tool, method)?, machine.listen_in_terminal()?);
    let cancel = CancellationToken::new();
    let request = cancel.clone();
    let listening = tokio::spawn(async move {
        ended.await;
        request.cancel();
    });
    let done = if installer.is_installed(tool) {
        output.print(&format!("{} is already installed", tool.title()));
        add_softnet(&installer, tool, &cancel, output).await
    } else {
        install_missing(&installer, tool, method, &cancel, output).await
    };
    listening.abort();
    match done {
        Ok(()) => Ok(0),
        Err(ToolInstallError::Cancelled) => {
            output.note("cancelled — what was installed by then stays");
            Ok(CANCELLED)
        }
        Err(error) => Err(error.into()),
    }
}

async fn install_missing(
    installer: &ToolInstaller,
    tool: InstallableTool,
    method: Option<&str>,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<(), ToolInstallError> {
    let (choice, command) = installer.choose(tool, method)?;
    output.print(&format!("installing {}: {command}", choice.title));
    let is_docker = tool == InstallableTool::Docker;
    if is_docker {
        // The license of Docker Desktop is worth knowing before it is installed.
        output.print(&choice.detail);
    }
    installer.install(tool, &command, cancel).await?;
    output.print(&if is_docker {
        "installed Docker".to_owned()
    } else {
        format!("installed {}. {}", tool.title(), choice.detail)
    });
    Ok(())
}

/// `strict`, the usual isolation, starts no VM without Softnet, and a Tart that did not come from here can lack it.
async fn add_softnet(
    installer: &ToolInstaller,
    tool: InstallableTool,
    cancel: &CancellationToken,
    output: &mut Output,
) -> Result<(), ToolInstallError> {
    if tool != InstallableTool::Tart {
        return Ok(());
    }
    let root = ToolInstaller::SOFTNET_ROOT_COMMAND;
    match installer.softnet() {
        Err(why) => output.print(&format!("Tart is installed, but Softnet can't be set up here: {why}")),
        Ok(Softnet::Installed) => output.print(&format!(
            "Softnet is installed. If strict VMs don't start, give it root (one-time): {root}"
        )),
        Ok(Softnet::Missing) => {
            let command = ToolInstaller::SOFTNET_COMMAND;
            output.print(&format!("installing Softnet: {command}"));
            installer.run(command, cancel).await?;
            output.print(&format!("installed Softnet. Give it root (one-time): {root}"));
        }
    }
    Ok(())
}
