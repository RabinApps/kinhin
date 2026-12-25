//! The container of one job: a copy of the folder, and one step after the other in it.

use std::path::Path;
use std::time::Duration;

use kinhin_core::command::{Command, CommandError, OnText};
use kinhin_domain::{Secret, ShellResult};
use tokio_util::sync::CancellationToken;

use super::script::{END_ALL, HANDED_ON, HandedOn, PREPARE, WORKSPACE, handed_on, own_arguments, step_arguments};
use crate::tasks::DockerExecution;

/// How long the copy of the folder may take, and giving it to the user of the image.
const COPYING: Duration = Duration::from_mins(15);
/// How much of what the steps hand on is read, in bytes. The container is not trusted.
const MOST_HANDED_ON: usize = 1024 * 1024;
/// How much of the end of what a step prints is kept, in bytes: four for each character of the report.
const RETAINED: usize = 4 * super::runner::LONGEST_OUTPUT;

/// A container with a copy of the folder.
pub(super) struct Room<'a> {
    execution: &'a DockerExecution,
    /// Its processor, as `runner.arch` names it.
    pub(super) arch: String,
}

/// Why a command around the steps did not do its work.
#[derive(Debug, PartialEq, Eq)]
pub(super) enum Trouble {
    Cancelled,
    Failed(String),
}

impl From<CommandError> for Trouble {
    fn from(error: CommandError) -> Self {
        match error {
            CommandError::Cancelled => Self::Cancelled,
            error => Self::Failed(error.to_string()),
        }
    }
}

/// A script, and how it runs.
pub(super) struct Script<'a> {
    pub(super) text: String,
    pub(super) folder: &'a str,
    pub(super) shell: &'a str,
    pub(super) timeout: Duration,
}

impl<'a> Room<'a> {
    /// Copies `folder` into the container of `execution`. Docker reads it as the user of this process, so nothing goes in
    /// that they cannot read, and a link goes in as a link.
    pub(super) async fn furnish(
        execution: &'a DockerExecution,
        folder: &Path,
        cancel: &CancellationToken,
    ) -> Result<Self, Trouble> {
        let id = execution.id().as_str();
        let prepare = execution.docker(own_arguments(id, PREPARE));
        let prepared = require(execution, "preparing it", &prepare, cancel).await?;
        let mut lines = prepared.lines();
        let (owner, arch) = (lines.next().unwrap_or_default(), lines.next().unwrap_or_default());
        let (from, to) = (folder.to_string_lossy().into_owned(), format!("{id}:{WORKSPACE}"));
        let copy = Command {
            timeout: COPYING,
            ..execution.docker(["cp", "--", &from, &to])
        };
        require(execution, "copying the folder", &copy, cancel).await?;
        // The copy is of root, and the steps run as the user of the image.
        let hand_over = ["exec", "--user", "0", id, "chown", "-R", "-h", "--", owner, WORKSPACE];
        let hand_over = Command {
            timeout: COPYING,
            ..execution.docker(hand_over)
        };
        require(execution, "handing over the folder", &hand_over, cancel).await?;
        let arch = match arch {
            "x86_64" => "X64",
            "aarch64" | "arm64" => "ARM64",
            other => other,
        };
        let arch = arch.to_owned();
        Ok(Self { execution, arch })
    }

    /// Runs `script` to its end. `on_text` gets what it prints, on both outputs.
    pub(super) async fn run(
        &self,
        script: Script<'_>,
        cancel: &CancellationToken,
        on_text: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let arguments = step_arguments(self.execution.id().as_str(), script.folder, script.shell);
        let command = Command {
            input: Some(Secret::new(script.text.into_bytes())),
            timeout: script.timeout,
            retained_output: Some(RETAINED),
            ..self.execution.docker(arguments)
        };
        let result = self.execution.stream(&command, cancel, on_text).await?;
        // What the script says about errors is in its output. This is of `docker`.
        if !result.stderr.is_empty() {
            on_text(&result.stderr);
        }
        Ok(ShellResult {
            stdout: result.stdout + &result.stderr,
            stderr: String::new(),
            ..result
        })
    }

    /// Ends what a step left running that took too long. `docker exec` alone leaves it.
    pub(super) async fn end_all(&self, cancel: &CancellationToken) -> Result<(), Trouble> {
        let id = self.execution.id().as_str();
        let end = self.execution.docker(own_arguments(id, END_ALL));
        // Its shell goes too on some systems, so its exit code says nothing.
        self.execution.stream(&end, cancel, &mut ignore).await?;
        Ok(())
    }

    /// What the steps so far handed on to the next ones.
    pub(super) async fn handed_on(&self, cancel: &CancellationToken) -> Result<HandedOn, Trouble> {
        let read = own_arguments(self.execution.id().as_str(), HANDED_ON);
        let read = Command {
            output_limit: Some(MOST_HANDED_ON),
            ..self.execution.docker(read)
        };
        let printed = require(self.execution, "reading GITHUB_ENV", &read, cancel).await?;
        Ok(handed_on(&printed))
    }
}

/// What `command` prints, when it succeeds.
async fn require(
    execution: &DockerExecution,
    what: &str,
    command: &Command,
    cancel: &CancellationToken,
) -> Result<String, Trouble> {
    let result = execution.stream(command, cancel, &mut ignore).await?;
    if result.exit_code == 0 {
        return Ok(result.stdout);
    }
    Err(Trouble::Failed(format!(
        "{what} failed: {}",
        execution.excerpt(&result)
    )))
}

fn ignore(_: &str) {}
