//! `setup repair docker`, `container` and `tart` with Homebrew. `SetupRepairCommand.install` and `ensureSoftnet`.

use std::sync::Arc;

use kinhin_daemon::{InstallableTool, ToolInstallError, ToolInstaller};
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
        search_path: None,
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
    let plan = installer.plan(tool, method);
    let done = match plan {
        Ok(plan) => {
            installer
                .carry_out(&plan, &cancel, &mut |line| output.print(line))
                .await
        }
        Err(why) => Err(why),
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
