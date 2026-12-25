//! Running a container command line tool (`docker`, `container`).

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::command::{Command, CommandError, CommandRunner, OnText, failure_excerpt};
use kinhin_core::log::Log;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{RuntimeError, Secret, ShellResult};
use tokio_util::sync::CancellationToken;

use crate::Error;

/// What the runtimes need from the rest of the process.
#[derive(Clone)]
pub struct Services {
    /// Runs the tools.
    pub runner: Arc<dyn CommandRunner>,
    /// Masks what a failed tool said.
    pub redactor: Arc<LogRedactor>,
    /// Takes what is worth knowing and does not fail a call.
    pub log: Log,
}

/// An installed container command line tool.
#[derive(Clone)]
pub struct Tool {
    program: PathBuf,
    services: Services,
    /// Variables that its commands get besides ours.
    environment: BTreeMap<String, Secret<String>>,
}

impl Tool {
    /// The tool at `program`.
    #[must_use]
    pub const fn new(program: PathBuf, services: Services) -> Self {
        Self {
            program,
            services,
            environment: BTreeMap::new(),
        }
    }

    /// The same, whose commands get the variable `name`.
    pub(crate) fn with_variable(mut self, name: &str, value: String) -> Self {
        self.environment.insert(name.to_owned(), Secret::new(value));
        self
    }

    /// Where it is.
    #[must_use]
    pub fn program(&self) -> &Path {
        &self.program
    }

    /// What it needs from the rest of the process.
    #[must_use]
    pub const fn services(&self) -> &Services {
        &self.services
    }

    /// A command of this tool.
    #[must_use]
    pub fn command<A: Into<String>>(&self, arguments: impl IntoIterator<Item = A>, timeout: Duration) -> Command {
        Command {
            timeout,
            environment: self.environment.clone(),
            ..Command::new(&self.program, arguments)
        }
    }

    /// Runs `command` to its end. One that ran and failed is a result.
    ///
    /// # Errors
    /// When there is no result: it did not start, or `cancel` was cancelled first.
    pub async fn run(&self, command: &Command, cancel: &CancellationToken) -> Result<ShellResult, RuntimeError> {
        self.services.runner.run(command, cancel).await.map_err(no_result)
    }

    /// As [`Tool::run`], handing over standard output as it is written.
    pub(crate) async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, RuntimeError> {
        let result = self.services.runner.stream(command, cancel, on_stdout).await;
        result.map_err(no_result)
    }

    /// `result`, or the error that says that `what` failed.
    ///
    /// # Errors
    /// When the command failed.
    pub fn require(&self, result: ShellResult, what: impl Into<String>) -> Result<ShellResult, RuntimeError> {
        if result.succeeded() {
            return Ok(result);
        }
        Err(Error::CommandFailed {
            what: what.into(),
            detail: self.excerpt(&result),
        }
        .into())
    }

    /// What a failed command said, masked.
    #[must_use]
    pub fn excerpt(&self, result: &ShellResult) -> String {
        failure_excerpt(result, &self.services.redactor)
    }
}

/// The only place that turns a command without a result into an error, so a cancelled one is always
/// [`RuntimeError::Cancelled`].
pub(crate) fn no_result(error: CommandError) -> RuntimeError {
    match error {
        CommandError::Cancelled => RuntimeError::Cancelled,
        other => Error::Command(other).into(),
    }
}

/// Whether the failed command said one of `phrases`, in any case.
pub(crate) fn says(result: &ShellResult, phrases: &[&str]) -> bool {
    let stderr = result.stderr.to_lowercase();
    phrases.iter().any(|phrase| stderr.contains(phrase))
}
