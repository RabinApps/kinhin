//! `update`. `UpdateCommand.swift`, and the documents that the app reads
//! (`docs/plans/rust-flutter/11-packaging-release.md`).

use std::time::Duration;

use kinhin_core::command::Command;
use kinhin_core::update::{Origin, Progress, Release, UpdateError, Updater};
use kinhin_daemon::{Client, InstalledDaemon, Patience, ProgramInUse, ServiceError};
use serde::Serialize;
use tokio_util::sync::CancellationToken;

use super::service::{self, DRAIN};
use crate::arguments::Update;
use crate::failure::{CANCELLED, Failure, NEEDS_ATTENTION, RUNTIME, USAGE};
use crate::output::Output;
use crate::process::{Input, Machine};

/// More than `daemon restart` waits for what is starting, and then for the new daemon.
const RESTART_TIME: Duration = Duration::from_mins(15);

/// The last line of `update --yes --json`.
#[derive(Default, Serialize)]
#[serde(rename_all = "camelCase")]
struct Outcome {
    /// The new version, or null when there was none.
    installed: Option<String>,
    /// Whether an app that runs has to start again to be the new one.
    restart_app: bool,
    /// Whether the daemon was restarted. Only when that was asked for.
    #[serde(skip_serializing_if = "Option::is_none")]
    daemon_restarted: Option<bool>,
    /// Why not.
    #[serde(skip_serializing_if = "Option::is_none")]
    daemon_error: Option<String>,
}

/// Looks for a newer version, and installs it unless `asked` only wants to know.
pub(super) async fn run(mut machine: Machine, asked: Update, output: &mut Output) -> Result<u8, Failure> {
    if asked.json && !asked.check && !asked.install.yes {
        return Err(Failure::new("--json needs --check or --yes", USAGE));
    }
    if asked.json && asked.install.yes {
        output.use_json_lines();
    }
    let updater = machine.updater()?;
    let ended = machine.listen_in_terminal()?;
    let cancel = CancellationToken::new();
    let request = cancel.clone();
    let listening = tokio::spawn(async move {
        ended.await;
        request.cancel();
    });
    let looking = cancel.run_until_cancelled(updater.newer()).await;
    let newer = looking.unwrap_or(Err(UpdateError::Cancelled)).map_err(failure);
    let done = match newer {
        Ok(newer) if asked.check => Ok(report(&updater, newer.as_ref(), asked.json, output)),
        Ok(Some(release)) => {
            let (input, is_interactive, client) = (machine.input(), machine.is_interactive, machine.client());
            // Before anything is replaced: afterwards this program is no longer where it was. Nobody writes the log.
            // Where there can be no daemon there is none to restart, and the update goes on.
            let service = machine.installed().ok().map(|(service, ..)| service);
            let job = Job {
                is_interactive,
                service: service.filter(InstalledDaemon::is_installed),
                client,
                updater,
                release,
                asked,
                cancel,
            };
            job.run(&input, output).await
        }
        Ok(None) => nothing_newer(&updater, asked.json, output),
        Err(failure) => Err(failure),
    };
    listening.abort();
    done
}

fn failure(error: UpdateError) -> Failure {
    match error {
        UpdateError::Cancelled => Failure::new("cancelled; nothing was changed", CANCELLED),
        error => error.into(),
    }
}

/// Exits with 1 when there is a newer version.
fn report(updater: &Updater, newer: Option<&Release>, is_json: bool, output: &mut Output) -> u8 {
    let check = updater.check(newer);
    if is_json {
        output.print_json(&check);
    } else if let Some(release) = newer {
        let next = match updater.can_install(release) {
            Ok(()) => "run: kinhin update".to_owned(),
            Err(why) => why.to_string(),
        };
        let (version, current) = (release.version(), &check.current);
        output.print(&format!("kinhin {version} is available (this is {current}) — {next}"));
    } else {
        output.print(&up_to_date(updater));
    }
    if check.available { NEEDS_ATTENTION } else { 0 }
}

fn up_to_date(updater: &Updater) -> String {
    match updater.origin {
        Origin::App => UpdateError::AppUpdatesItself.to_string(),
        _ => format!("kinhin {} is up to date", updater.current),
    }
}

/// An update that was asked for, without a newer version. Only the app itself knows whether there is one of it.
fn nothing_newer(updater: &Updater, is_json: bool, output: &mut Output) -> Result<u8, Failure> {
    if updater.origin == Origin::App {
        return Err(UpdateError::AppUpdatesItself.into());
    }
    if is_json {
        output.print_json(&Outcome::default());
    } else {
        output.print(&up_to_date(updater));
    }
    Ok(0)
}

/// The installation of a newer version.
struct Job {
    updater: Updater,
    release: Release,
    asked: Update,
    is_interactive: bool,
    /// The daemon, when it is installed as a service.
    service: Option<InstalledDaemon>,
    client: Client,
    cancel: CancellationToken,
}

impl Job {
    async fn run(self, input: &Input, output: &mut Output) -> Result<u8, Failure> {
        self.updater.can_install(&self.release)?;
        if !self.asked.install.yes && !self.is_confirmed(input, output).await? {
            output.print("cancelled — nothing was changed");
            return Ok(0);
        }
        let is_json = self.asked.json;
        let version = self.release.version().to_string();
        let mut on_progress = |step| show(step, is_json, &version, output);
        let package = self
            .updater
            .download(&self.release, &self.cancel, &mut on_progress)
            .await;
        let package = package.map_err(failure)?;
        let in_use = self.stop_daemon(output).await?;
        let mut on_progress = |step| show(step, is_json, &version, output);
        let done = self.updater.install(package, &self.cancel, &mut on_progress).await;
        let restarted = match in_use {
            // Also when nothing was installed: then it is the old one.
            Some(in_use) => Some(self.start_daemon(&in_use, output).await),
            None if done.is_ok() => self.restart(output).await,
            None => None,
        };
        if let (Err(_), Some(Err(why))) = (&done, &restarted) {
            output.warn(&format!(
                "the daemon was stopped for the update and does not run: {why}"
            ));
        }
        done.map_err(failure)?;
        Ok(self.report(&version, restarted, output))
    }

    async fn is_confirmed(&self, input: &Input, output: &mut Output) -> Result<bool, Failure> {
        if !self.is_interactive {
            let text = "kinhin update needs --yes when stdin is not a terminal";
            return Err(Failure::new(text, USAGE));
        }
        let (version, current) = (self.release.version(), &self.updater.current);
        output.ask(&format!("Install kinhin {version} in the place of {current}? [y/N]: "));
        let answer = self.cancel.run_until_cancelled(input.line()).await;
        let answer = answer.ok_or_else(|| failure(UpdateError::Cancelled))?;
        let answer = answer.unwrap_or_default().to_lowercase();
        Ok(["y", "yes"].contains(&answer.as_str()))
    }

    /// Ends the daemon where its program could not be replaced otherwise, if a restart was asked for. What would be lost by
    /// that is waited for, and nothing is installed when that takes too long.
    async fn stop_daemon(&self, output: &mut Output) -> Result<Option<ProgramInUse<'_>>, Failure> {
        let asked = self.service.as_ref().filter(|_| self.asked.install.restart_daemon);
        let Some(in_use) = asked.and_then(InstalledDaemon::program_in_use) else {
            return Ok(None);
        };
        if !self.asked.json {
            output.print("stopping the daemon");
        }
        let stopped = in_use
            .stop(&self.client, Patience::new(Some(DRAIN)), &self.cancel)
            .await;
        stopped.map_err(|error| match error {
            ServiceError::Cancelled => failure(UpdateError::Cancelled),
            error => error.into(),
        })?;
        Ok(Some(in_use))
    }

    /// Starts it again. This program does it: the task runs what is in the place of the old one by now.
    async fn start_daemon(&self, in_use: &ProgramInUse<'_>, output: &mut Output) -> Result<String, String> {
        self.say_restarting(output);
        let started = in_use.start(&self.client, Patience::new(None)).await;
        started.map(service::restarted).map_err(|error| error.to_string())
    }

    fn say_restarting(&self, output: &mut Output) {
        if self.asked.json {
            output.print_json(&Restarting { step: "restart" });
        } else {
            output.print("restarting the daemon");
        }
    }

    /// Has the new program restart the daemon, if that was asked for and there is one. It waits for what would be lost, and
    /// leaves the old daemon alone when that takes too long.
    async fn restart(&self, output: &mut Output) -> Option<Result<String, String>> {
        if !self.asked.install.restart_daemon || self.service.is_none() {
            return None;
        }
        self.say_restarting(output);
        let command = Command {
            timeout: RESTART_TIME,
            ..Command::new(&self.updater.program, ["daemon", "restart"])
        };
        let done = self.updater.runner.run(&command, &self.cancel).await;
        Some(match done {
            Ok(result) if result.succeeded() => Ok(last_line(&result.stdout).to_owned()),
            Ok(result) => Err(last_line(&result.stderr).trim_start_matches("kinhin: ").to_owned()),
            Err(error) => Err(error.to_string()),
        })
    }

    /// The version is installed, so a daemon that was not restarted is said beside that, not in its place.
    fn report(&self, version: &str, restarted: Option<Result<String, String>>, output: &mut Output) -> u8 {
        let code = if matches!(restarted, Some(Err(_))) { RUNTIME } else { 0 };
        if self.asked.json {
            let is_restarted = restarted.as_ref().is_some_and(Result::is_ok);
            output.print_json(&Outcome {
                installed: Some(version.to_owned()),
                restart_app: true,
                daemon_restarted: self.asked.install.restart_daemon.then_some(is_restarted),
                daemon_error: restarted.and_then(Result::err),
            });
            return code;
        }
        output.print(&format!("kinhin {version} is installed"));
        match restarted {
            Some(Ok(said)) => output.print(&said),
            Some(Err(why)) => output.note(&format!(
                "kinhin: the daemon was not restarted: {why}\nrun: kinhin daemon restart"
            )),
            None if self.service.is_some() => {
                output.print("the daemon that runs is still the old version until: kinhin daemon restart");
            }
            None => {}
        }
        code
    }
}

/// Says what the update does now.
fn show(step: Progress, is_json: bool, version: &str, output: &mut Output) {
    match (is_json, step) {
        (true, step) => output.print_json(&step),
        // One line for each step is enough for a person.
        (false, Progress::Download { fraction }) if fraction > 0.0 => {}
        (false, Progress::Download { .. }) => output.print(&format!("downloading kinhin {version}")),
        (false, Progress::Verify) => output.print("checking it"),
        (false, Progress::Install) => output.print("installing it"),
    }
}

/// The step after those of [`Progress`].
#[derive(Serialize)]
struct Restarting {
    step: &'static str,
}

/// The lines before it are the log.
fn last_line(text: &str) -> &str {
    text.trim_end().lines().next_back().unwrap_or_default()
}
