//! `config`: the first config file, checking it, and moving one to another version or machine. `ConfigCommands.swift`.

use std::fs;
use std::io::{Error, ErrorKind};
use std::path::{Path, PathBuf};

use kinhin_core::os::{FileKind, Os, SystemOs};
use kinhin_core::private_file::write_private_file;
use kinhin_core::state_file::read_bounded;
use kinhin_core::{Error as FileError, host};
use kinhin_daemon::{ImportPlan, MAX_IMPORT_BYTES, SetupError, TransferError, Workshop};
use kinhin_domain::{ForgeId, counted};
use kinhin_schema::rpc::{ConfigValidation, FleetStatus, VmPhase, VmRecord};
use tokio::task::spawn_blocking;

use super::control::refused;
use crate::arguments::ConfigCommand;
use crate::failure::{CONFIG, Failure, NEEDS_ATTENTION, USAGE};
use crate::output::Output;
use crate::process::{Input, Machine};

pub(super) async fn run(machine: Machine, command: ConfigCommand, output: &mut Output) -> Result<u8, Failure> {
    match command {
        ConfigCommand::Init { force } => init(machine, force, output).await,
        ConfigCommand::Validate { file, json } => validate(machine, file, json, output).await,
        ConfigCommand::Migrate { write } => migrate(machine, write, output).await,
        ConfigCommand::Export { file, force } => export(machine, file, force, output).await,
        ConfigCommand::Import { file, yes } => import(machine, file, yes, output).await,
        ConfigCommand::Reload { yes } => reload(machine, yes, output).await,
    }
}

/// Writes the config file that a setup starts from. One that is there stays, unless `force` says otherwise.
async fn init(machine: Machine, force: bool, output: &mut Output) -> Result<u8, Failure> {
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

/// Checks `file`, or the config of this machine. `ConfigCommands.runValidate`.
async fn validate(machine: Machine, file: Option<PathBuf>, json: bool, output: &mut Output) -> Result<u8, Failure> {
    let file = file.map(|file| machine.working_directory.join(file).components().collect());
    let (workshop, _) = machine.workshop()?;
    let work = spawn_blocking(move || {
        let file: PathBuf = file.unwrap_or_else(|| workshop.paths.config());
        workshop.validate_file(&file)
    });
    let found = work.await.map_err(SetupError::from).map_err(Failure::from);
    found.and_then(|found| show_validation(&found, json, output))
}

fn show_validation(found: &ConfigValidation, json: bool, output: &mut Output) -> Result<u8, Failure> {
    if json {
        output.print_json(found);
        return Ok(if found.valid { 0 } else { CONFIG });
    }
    if let Some(error) = &found.error {
        return Err(Failure::new(error.clone(), CONFIG));
    }
    output.print(&summary(found));
    for note in found.notes.iter().flatten() {
        output.note(&format!("note: {note}"));
    }
    Ok(0)
}

/// `ConfigCommands.validate`
fn summary(found: &ConfigValidation) -> String {
    let accounts = found.accounts.iter();
    let accounts = accounts.map(|account| format!("{} ({}, {})", account.name, account.forge, account.scope));
    format!(
        "config OK: {}: {} account(s) — {}; labels {}; {} runtime route(s)",
        found.path,
        found.accounts.len(),
        accounts.collect::<Vec<_>>().join(", "),
        found.labels.join(","),
        found.runtime_routes
    )
}

/// Translates the old keys. Without `write` it only shows the result. `ConfigCommands.migrate`.
async fn migrate(machine: Machine, write: bool, output: &mut Output) -> Result<u8, Failure> {
    let (workshop, _) = machine.workshop()?;
    let plan = workshop.plan_migration().await?;
    for change in &plan.changes {
        output.note(&format!("migrated: {change}"));
    }
    for warning in &plan.warnings {
        output.warn(warning);
    }
    if plan.changes.is_empty() {
        // Swift also says that nothing is old when it had to leave an old key.
        output.note(if plan.warnings.is_empty() {
            "config already uses the current schema; nothing to migrate"
        } else {
            "nothing was migrated"
        });
    } else if write {
        let (path, backup) = (plan.path.clone(), plan.backup.clone());
        workshop.write_migration(plan).await?;
        output.print(&format!(
            "wrote {} (original kept at {})",
            path.display(),
            backup.display()
        ));
    } else {
        output.print(plan.text.strip_suffix('\n').unwrap_or(&plan.text));
    }
    Ok(0)
}

/// The file that `asked` names, or `None` for the standard stream.
fn named(machine: &Machine, asked: Option<PathBuf>) -> Option<PathBuf> {
    let file = asked.filter(|file| file != Path::new("-"))?;
    // Without the `./` that one can start with.
    Some(machine.working_directory.join(file).components().collect())
}

fn wrong(text: String) -> Failure {
    Failure::new(text, USAGE)
}

async fn export(machine: Machine, file: Option<PathBuf>, force: bool, output: &mut Output) -> Result<u8, Failure> {
    let file = named(&machine, file);
    let (workshop, _) = machine.workshop()?;
    let export = workshop.export_config().await?;
    if let Some(file) = &file {
        write_export(file, &export.text, force, &workshop)?;
        let name = file.file_name().unwrap_or_default().display();
        output.print(&format!("wrote {} — tokens are not included", file.display()));
        output.print(&format!("next: on the other machine run `kinhin config import {name}`"));
    } else {
        output.print(export.text.strip_suffix('\n').unwrap_or(&export.text));
    }
    if export.is_masked {
        output.warn(
            "[REDACTED] stands for a secret that was cut out, such as the address of a webhook. Write the value in before \
             the import",
        );
    }
    Ok(0)
}

fn write_export(file: &Path, text: &str, force: bool, workshop: &Workshop) -> Result<(), Failure> {
    let path = file.display();
    if fs::symlink_metadata(file).is_ok() && !force {
        return Err(wrong(format!("{path} already exists (use --force to overwrite)")));
    }
    // An export can have gaps where secrets were, and the config would then be lost.
    let is_config = |config: PathBuf| fs::canonicalize(file).is_ok_and(|file| file == config);
    if fs::canonicalize(workshop.paths.config()).is_ok_and(is_config) {
        return Err(wrong(format!("{path} is the config file itself")));
    }
    write_private_file(&SystemOs, text.as_bytes(), file)
        .map_err(|error| Failure::new(format!("{path} was not written: {error}"), Failure::from(error).code))
}

async fn import(mut machine: Machine, file: Option<PathBuf>, yes: bool, output: &mut Output) -> Result<u8, Failure> {
    let usage = "usage: kinhin config import FILE [--yes] (FILE - reads stdin)";
    let asked = file.ok_or_else(|| wrong(usage.to_owned()))?;
    let (file, input) = (named(&machine, Some(asked)), machine.input());
    let incoming = read(file.as_deref(), &input).await?;
    let client = machine.client();
    let (workshop, _) = machine.workshop()?;
    let plan = workshop.plan_import(incoming).await?;
    let is_applied = !plan.is_unchanged && (!plan.replaces() || yes);
    if is_applied {
        workshop.import_config(plan.clone()).await?;
    }
    let is_running = is_applied && client.is_alive().await;
    for line in report(&plan, is_applied, is_running) {
        output.print(&line);
    }
    Ok(0)
}

/// Asks when a fleet runs, and says afterwards what still does.
async fn reload(mut machine: Machine, yes: bool, output: &mut Output) -> Result<u8, Failure> {
    let (client, input) = (machine.client(), machine.input());
    if !client.is_alive().await {
        output.print("no daemon running; the next one starts with the config as it is then");
        return Ok(NEEDS_ATTENTION);
    }
    let status = client.status(false).await.map_err(refused)?;
    if status.running && !yes {
        if !machine.is_interactive {
            return Err(wrong(format!(
                "the fleet is running ({}); add --yes to reload without a question",
                at_work(&status)
            )));
        }
        output.print(&format!("The fleet is running: {}. They go on.", at_work(&status)));
        output.ask("Use the config file as it is now? [y/N]: ");
        let answer = input.line().await.unwrap_or_default().to_lowercase();
        if !["y", "yes"].contains(&answer.as_str()) {
            output.print("cancelled — the config in use did not change");
            return Ok(0);
        }
    }
    client.reload_config().await.map_err(refused)?;
    let status = client.status(false).await.map_err(refused)?;
    output.print(&if status.running {
        format!("config reloaded; the fleet is still running: {}", at_work(&status))
    } else {
        "config reloaded; the fleet is not running".to_owned()
    });
    Ok(0)
}

/// How much the fleet of `status` has going on.
fn at_work(status: &FleetStatus) -> String {
    let is_active = |record: &&VmRecord| !matches!(record.phase, VmPhase::Deleting | VmPhase::Failed);
    let active: Vec<_> = status.records.iter().filter(is_active).collect();
    let busy = active.iter().filter(|record| record.phase == VmPhase::Busy).count();
    let instances = counted(active.len(), "instance", "instances");
    format!("{instances}, {busy} with a job")
}

async fn read(file: Option<&Path>, input: &Input) -> Result<Vec<u8>, Failure> {
    let Some(file) = file else {
        let all = input.all(MAX_IMPORT_BYTES).await;
        return all.map_err(|error| wrong(format!("cannot read standard input: {error}")));
    };
    let path = file.display();
    read_file(file).map_err(|error| match error {
        FileError::TooLarge { .. } | FileError::GrewPastLimit { .. } => TransferError::too_large().into(),
        FileError::Os(error) if error.kind() == ErrorKind::NotFound => wrong(format!("cannot read {path}")),
        error => wrong(format!("cannot read {path}: {error}")),
    })
}

/// Not through a link, which can lead to a file that nobody meant.
fn read_file(file: &Path) -> Result<Vec<u8>, FileError> {
    if SystemOs.symlink_metadata(file)?.kind == FileKind::Symlink {
        let text = "it is a link. Name the file it leads to";
        return Err(Error::new(ErrorKind::InvalidInput, text).into());
    }
    read_bounded(&SystemOs, file, MAX_IMPORT_BYTES)
}

/// What happened, and then what this machine still needs. `ConfigCommands.importReport`.
fn report(plan: &ImportPlan, is_applied: bool, is_running: bool) -> Vec<String> {
    let (path, backup, noun) = (plan.path.display(), &plan.backup, host::OS.noun());
    let mut lines = if plan.is_unchanged {
        vec![format!("{path} already matches; nothing to import")]
    } else if is_applied {
        let kept = format!("previous config kept at {}", backup.display());
        let mut lines = vec![format!("imported into {path}")];
        lines.extend(plan.replaces().then_some(kept));
        lines
    } else {
        let name = backup.file_name().unwrap_or_default().display();
        vec![
            format!("valid config; it would replace {path}"),
            format!("run again with --yes to replace it (the current one is kept as {name})"),
        ]
    };
    lines.extend(plan.warnings.iter().map(|warning| format!("warning: {warning}")));
    if !plan.review.is_empty() {
        lines.push(format!(
            "review: this config sets keys that run code, name a server or choose what runs on this {noun} and how:"
        ));
        lines.extend(plan.review.iter().map(|setting| format!("  {setting}")));
    }
    if !plan.without_token.is_empty() {
        lines.push(format!("tokens to store on this {noun}:"));
        let missing = plan.without_token.iter();
        lines.extend(missing.map(|account| {
            let (name, forge) = (&account.name, account.forge.as_str());
            // The machine of the other config is not this one.
            let command = if account.forge == ForgeId::KinhinRelay {
                "relay"
            } else {
                "set"
            };
            format!("  kinhin auth {command} --account {name}   ({forge})")
        }));
    }
    if is_applied || plan.is_unchanged {
        // Swift names `kinhin setup status`, which this version does not have.
        lines.push(format!(
            "next: `kinhin doctor` shows what is still missing on this {noun}"
        ));
    }
    if is_running {
        lines.push("the running fleet uses the new config after you restart the app or the daemon".to_owned());
    }
    lines
}
