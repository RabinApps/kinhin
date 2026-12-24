//! Asks root for the users of one run, through `sudo`. `EphemeralUserProvisioner.swift`.
//!
//! It has no rights of its own, and builds each command line itself.

use std::sync::Arc;
use std::time::Duration;

use kinhin_core::command::{Command, CommandRunner, failure_excerpt};
use kinhin_core::redact::LogRedactor;
use tokio_util::sync::CancellationToken;

use super::layout::{PROGRAM, PerTaskUser};

/// Making a user takes seconds, and removing one also has to end its processes.
const LONGEST: Duration = Duration::from_mins(5);

/// Makes, uses and removes the users of single runs.
#[derive(Clone)]
pub(crate) struct Provisioner {
    pub(crate) commands: Arc<dyn CommandRunner>,
    pub(crate) redactor: Arc<LogRedactor>,
}

impl Provisioner {
    /// `sudo` never asks for a password here: it fails when the rule is not there.
    fn sudo(words: &[&str]) -> Command {
        let start = ["-i", "/usr/bin/sudo", "-n", PROGRAM, "sandbox", "ephemeral"];
        Command {
            directory: Some("/".into()),
            timeout: LONGEST,
            ..Command::new("/usr/bin/env", start.iter().chain(words).copied())
        }
    }

    /// What it printed, or why it failed.
    async fn ask(&self, words: &[&str]) -> Result<String, String> {
        // Nobody cancels this: a user that is half made or half removed is of no use to anyone.
        let result = self.commands.run(&Self::sudo(words), &CancellationToken::new()).await;
        let result = result.map_err(|error| error.to_string())?;
        if result.exit_code == 0 {
            return Ok(result.stdout);
        }
        Err(failure_excerpt(&result, &self.redactor))
    }

    pub(crate) async fn create(&self) -> Result<PerTaskUser, String> {
        let made = self.ask(&["create"]).await;
        let made = made.map_err(|why| format!("could not make a user for this run: {why}"))?;
        PerTaskUser::parse_with_slot(&made).ok_or("sudo did not say which user it made for this run".to_owned())
    }

    /// The command line of a shell as `user`. It reads its script from its standard input.
    pub(crate) fn shell(user: &PerTaskUser) -> Command {
        Self::sudo(&["run", &user.slot.to_string()])
    }

    /// Removes `user`, its processes and its files.
    pub(crate) async fn remove(&self, slot: u32) -> Result<(), String> {
        self.ask(&["remove", &slot.to_string()]).await.map(drop)
    }

    /// Whether users can be made here, or why not.
    pub(crate) async fn probe(&self) -> Result<(), String> {
        let probed = self.ask(&["probe"]).await;
        probed
            .map(drop)
            .map_err(|why| format!("users for single runs cannot be made: {why}"))
    }
}
