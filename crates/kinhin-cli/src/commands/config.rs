//! `config init`. `ConfigCommands.configInit`.

use kinhin_daemon::SetupError;
use tokio::task::spawn_blocking;

use crate::failure::Failure;
use crate::output::Output;
use crate::process::Machine;

/// Writes the config file that a setup starts from. One that is there stays, unless `force` says otherwise.
pub(super) async fn init(machine: Machine, force: bool, output: &mut Output) -> Result<u8, Failure> {
    // Nobody writes the log: what goes wrong is the answer.
    let (workshop, _) = machine.workshop()?;
    let path = workshop.paths.config().display().to_string();
    let work = spawn_blocking(move || workshop.init_config(force)).await;
    let wrote = work.map_err(SetupError::from).map_err(Failure::from);
    if wrote.and_then(|wrote| wrote.map_err(Failure::from))? {
        output.print(&format!("wrote {path}"));
        output.print(&format!("next: set your repo in {path}, then `kinhin auth set`"));
    } else {
        output.print(&format!("config already exists at {path} (use --force to overwrite)"));
    }
    Ok(0)
}
