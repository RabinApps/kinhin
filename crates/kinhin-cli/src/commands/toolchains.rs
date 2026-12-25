//! `toolchains`. `ToolchainsCommand.swift`.

mod add;
mod detect;
mod evidence;
mod images;
mod inspect;
mod overview;
mod prune;

use kinhin_daemon::toolchain_helper;

use crate::arguments::{Toolchains, ToolchainsCommand};
use crate::failure::Failure;
use crate::output::Output;
use crate::process::Machine;

pub(super) use images::prepare_project;

/// Runs `toolchains`, which without a command shows what there is. None of it needs a daemon. Only `add` has a log: elsewhere
/// what goes wrong is the answer, and nobody writes it.
pub(super) async fn run(machine: Machine, asked: Toolchains, output: &mut Output) -> Result<u8, Failure> {
    let git_ref = asked.git_ref.as_deref();
    match asked.command {
        Some(ToolchainsCommand::Add { ids, pool }) => add::run(machine, ids, pool, output).await,
        Some(ToolchainsCommand::Detect(asked)) => detect::run(&machine.working_directory, &asked, output),
        Some(ToolchainsCommand::Inspect { project, git_ref, json }) => {
            inspect::run(&machine.workshop()?.0, project, git_ref, json, output).await
        }
        Some(ToolchainsCommand::ListImages) => images::list(&machine.workshop()?.0, output).await,
        Some(ToolchainsCommand::Helper { .. }) => {
            let helper = toolchain_helper();
            output.print(helper.strip_suffix('\n').unwrap_or(&helper));
            Ok(0)
        }
        Some(ToolchainsCommand::Prune { dry_run }) => prune::run(&machine.workshop()?.0, dry_run, output).await,
        None => match asked.project {
            Some(project) => images::describe(&machine.workshop()?.0, &project, git_ref, output).await,
            None => overview::run(&machine.workshop()?.0, asked.json, output).await,
        },
    }
}
