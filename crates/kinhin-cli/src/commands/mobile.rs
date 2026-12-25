//! `mobile`. `MobileCommand.swift`.

use std::path::Path;
use std::sync::Arc;

use kinhin_core::os::{Os, SystemOs};
use kinhin_features::mobile::{MobileError, MobilePlatform, MobileReport, MobileSetup, set_up};

use super::live::one_line;
use crate::arguments::{ChosenFramework, Ci, MobileCommand, StartMobile};
use crate::failure::{Failure, NEEDS_ATTENTION, USAGE};
use crate::output::Output;
use crate::process::Machine;

pub(super) fn run(machine: &Machine, command: MobileCommand, output: &mut Output) -> Result<u8, Failure> {
    let MobileCommand::Init(asked) = command;
    let folder = &machine.working_directory;
    let setup = setup(asked, folder);
    let system: Arc<dyn Os> = Arc::new(SystemOs);
    let report = set_up(&system, &setup).map_err(|error| failure(&error))?;
    show(&report, setup.is_dry_run, output);
    Ok(0)
}

fn setup(asked: StartMobile, folder: &Path) -> MobileSetup {
    MobileSetup {
        folder: asked.dir.map_or_else(|| folder.to_owned(), |dir| folder.join(dir)),
        framework: match asked.framework {
            Some(ChosenFramework::Named(framework)) => Some(framework),
            Some(ChosenFramework::Auto) | None => None,
        },
        ci: match asked.ci.ci {
            Some(Ci::System(system)) => Some(system),
            Some(Ci::Auto) | None => None,
        },
        force: asked.force,
        is_dry_run: asked.dry_run,
    }
}

fn failure(error: &MobileError) -> Failure {
    let code = if error.is_usage() { USAGE } else { NEEDS_ATTENTION };
    Failure::new(one_line(&error.to_string()), code)
}

fn show(report: &MobileReport, is_dry_run: bool, output: &mut Output) {
    let platforms: Vec<_> = report.platforms.iter().map(|on| MobilePlatform::name(*on)).collect();
    let platforms = if platforms.is_empty() {
        "none".to_owned()
    } else {
        platforms.join(" ")
    };
    let ci = report.ci.map(|ci| format!(" ci={}", ci.name())).unwrap_or_default();
    let (framework, folder) = (report.framework.name(), report.folder.display().to_string());
    let folder = one_line(&folder);
    output.print(&format!(
        "mobile init: framework={framework} platforms={platforms}{ci} dir={folder}"
    ));
    if is_dry_run {
        output.print("mobile init: dry run, nothing will be written");
    }
    for line in &report.lines {
        output.print(line);
    }
    output.print(&match &report.pipeline {
        _ if is_dry_run => "mobile init: dry run complete. Nothing was written.".to_owned(),
        Some(pipeline) => format!(
            "mobile init: done. Add the secrets listed in {pipeline}, then run\n             'bundle install' and 'bundle \
             exec fastlane lanes' from each platform folder."
        ),
        None => "mobile init: done.".to_owned(),
    });
}
