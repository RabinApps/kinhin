//! The commands about the sandbox users of a Mac. Root runs them, so they read no config, write no log and start only
//! programs of the system.

use std::sync::Arc;

use kinhin_core::os::{Os, SystemOs};
use kinhin_features::sandbox::{Ephemeral, EphemeralCommand, EphemeralEnd, InstallOptions, Installer, UsersError};

use crate::failure::{Failure, NEEDS_ATTENTION, USAGE};
use crate::output::Output;
use crate::process::Machine;

fn installer(machine: &Machine) -> Result<Installer, Failure> {
    let (machine, caller) = machine.sandbox_users()?;
    let id = caller.id.and_then(|id| id.parse().ok());
    Ok(Installer {
        machine,
        os: Arc::new(SystemOs),
        caller: caller.name.zip(id),
    })
}

#[allow(clippy::needless_pass_by_value, reason = "for `map_err`")]
fn failure(error: UsersError) -> Failure {
    Failure::new(error.to_string(), NEEDS_ATTENTION)
}

/// Shows each line as it comes.
fn shown(output: &mut Output) -> impl FnMut(String) + Send {
    |line| output.print(&line)
}

pub(super) async fn install(
    machine: &Machine,
    users: Option<u32>,
    is_dry_run: bool,
    output: &mut Output,
) -> Result<u8, Failure> {
    let options = InstallOptions { users, is_dry_run };
    let installed = installer(machine)?.install(options, shown(output)).await;
    installed.map(|()| 0).map_err(failure)
}

pub(super) async fn uninstall(machine: &Machine, is_dry_run: bool, output: &mut Output) -> Result<u8, Failure> {
    let removed = installer(machine)?.uninstall(is_dry_run, shown(output)).await;
    removed.map(|()| 0).map_err(failure)
}

/// What `sudo` starts for a run.
pub(super) async fn ephemeral(machine: &Machine, words: &[String], output: &mut Output) -> Result<u8, Failure> {
    let (users, caller) = machine.sandbox_users()?;
    let usage = "usage: kinhin sandbox ephemeral create|probe|run SLOT|remove SLOT (only through the rule for sudo)";
    let command = EphemeralCommand::parse(words).ok_or_else(|| Failure::new(usage, USAGE))?;
    let commands = Ephemeral {
        machine: users,
        caller: caller.id,
        digits: Box::new(|| {
            let mut bytes = [0; 4];
            let filled = SystemOs.random(&mut bytes).ok();
            filled.map(|()| format!("{:08x}", u32::from_ne_bytes(bytes)))
        }),
    };
    match commands.run(command).await.map_err(failure)? {
        EphemeralEnd::Print(text) => {
            output.print(text.trim_end());
            Ok(0)
        }
        EphemeralEnd::Become(line) => Err(Failure::new((machine.exec)(&line).to_string(), NEEDS_ATTENTION)),
    }
}
