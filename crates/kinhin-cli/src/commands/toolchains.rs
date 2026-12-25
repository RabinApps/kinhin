//! `toolchains`. `ToolchainsCommand.swift`.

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

/// Runs `toolchains`, which without a command shows what there is. None of it needs a daemon.
pub(super) async fn run(machine: Machine, asked: Toolchains, output: &mut Output) -> Result<u8, Failure> {
    let git_ref = asked.git_ref.as_deref();
    let directory = machine.working_directory.clone();
    // Nobody writes the log: what goes wrong is the answer.
    let (workshop, _writer) = machine.workshop()?;
    match asked.command {
        Some(ToolchainsCommand::Detect(asked)) => detect::run(&directory, &asked, output),
        Some(ToolchainsCommand::Inspect { project, git_ref, json }) => {
            inspect::run(&workshop, project, git_ref, json, output).await
        }
        Some(ToolchainsCommand::ListImages) => images::list(&workshop, output).await,
        Some(ToolchainsCommand::Helper { .. }) => {
            let helper = toolchain_helper();
            output.print(helper.strip_suffix('\n').unwrap_or(&helper));
            Ok(0)
        }
        Some(ToolchainsCommand::Prune { dry_run }) => prune::run(&workshop, dry_run, output).await,
        None => match asked.project {
            Some(project) => images::describe(&workshop, &project, git_ref, output).await,
            None => overview::run(&workshop, asked.json, output).await,
        },
    }
}
