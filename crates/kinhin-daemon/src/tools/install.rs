//! Installing what runs jobs, for `kinhin setup repair`. `RuntimeInstaller.swift`.

use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::command::{Command, CommandError, CommandRunner, failure_excerpt};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{CategorizedError, ErrorCategory, HostFacts, HostOs};
use kinhin_schema::rpc::InstallChoice;
use tokio_util::sync::CancellationToken;

use super::options::{self, SOFTNET, SOFTNET_ROOT};

/// How long one command may take. Docker Desktop is a large download.
const COMMAND_TIME: Duration = Duration::from_mins(30);

/// Finds the program with a name.
pub type FindProgram = Arc<dyn Fn(&str) -> Option<PathBuf> + Send + Sync>;

/// What can be installed.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum InstallableTool {
    /// Docker, or something with its command.
    Docker,
    /// Apple's `container`.
    Container,
    /// Tart, and Softnet with it.
    Tart,
}

impl InstallableTool {
    /// What messages call it.
    #[must_use]
    pub const fn title(self) -> &'static str {
        match self {
            Self::Docker => "Docker",
            Self::Container => "Apple container",
            Self::Tart => "tart",
        }
    }

    /// The program that shows that it is there.
    const fn program(self) -> &'static str {
        match self {
            Self::Docker => "docker",
            Self::Container => "container",
            Self::Tart => "tart",
        }
    }

    /// The ways to install it on `host`, the best one first.
    fn choices(self, host: &HostFacts) -> Vec<InstallChoice> {
        match self {
            Self::Docker => options::docker(host),
            Self::Container => options::container(),
            Self::Tart => options::tart(),
        }
    }

    /// Why it cannot run on `host`, if it cannot.
    fn blocked(self, host: &HostFacts) -> Option<String> {
        match self {
            Self::Docker => None,
            Self::Container | Self::Tart if host.os != HostOs::MacOs => {
                let name = if self == Self::Tart { "Tart" } else { self.title() };
                Some(format!("{name} needs a Mac with Apple silicon."))
            }
            Self::Container => options::container_blocked(host),
            Self::Tart => options::tart_blocked(host),
        }
    }
}

/// Why something was not installed.
#[derive(Debug, thiserror::Error)]
pub enum ToolInstallError {
    /// Homebrew installs it, and is not there.
    #[error("Homebrew isn't installed. Install it from https://brew.sh, or download the tool by hand.")]
    NoHomebrew,
    /// It does not run on this machine.
    #[error("{0}")]
    Unsupported(String),
    /// There is no such way.
    #[error("'{method}' is not a way to install {tool}. Use one of: {valid}")]
    UnknownMethod {
        /// What was asked for.
        method: String,
        /// What was to be installed.
        tool: &'static str,
        /// What there is.
        valid: String,
    },
    /// A command failed.
    #[error("{command} failed: {why}")]
    Failed {
        /// The command.
        command: String,
        /// The end of what it wrote.
        why: String,
    },
    /// All went well, and it is not there.
    #[error("The install finished but {0} still isn't on the PATH. Open a new terminal or restart kinhin.")]
    NotThere(&'static str),
    /// Nobody can tell whose access Docker needs.
    #[error("Could not read your user name or groups (`id` failed or is missing).")]
    UnknownUser,
    /// The caller cancelled it. What a command had done by then stays.
    #[error("cancelled")]
    Cancelled,
}

impl CategorizedError for ToolInstallError {
    fn category(&self) -> ErrorCategory {
        ErrorCategory::Runtime
    }
}

/// How Tart's Softnet is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Softnet {
    /// It is installed.
    Installed,
    /// `strict` cannot start a VM.
    Missing,
}

/// Installs tools with Homebrew.
pub struct ToolInstaller {
    /// This machine.
    pub host: HostFacts,
    /// Finds a program.
    pub find: FindProgram,
    /// Runs the commands.
    pub runner: Arc<dyn CommandRunner>,
    /// Masks what they write.
    pub redactor: Arc<LogRedactor>,
}

impl ToolInstaller {
    /// Installs Softnet, and nothing else.
    pub const SOFTNET_COMMAND: &'static str = SOFTNET;
    /// Lets Softnet run as root. It needs `sudo`, so it is only ever shown.
    pub const SOFTNET_ROOT_COMMAND: &'static str = SOFTNET_ROOT;

    /// Whether `tool` is there.
    #[must_use]
    pub fn is_installed(&self, tool: InstallableTool) -> bool {
        (self.find)(tool.program()).is_some()
    }

    /// Whether Softnet is there, or why it cannot be.
    ///
    /// # Errors
    /// [`ToolInstallError::Unsupported`] on a Mac that is too old for it.
    pub fn softnet(&self) -> Result<Softnet, ToolInstallError> {
        let blocked = InstallableTool::Tart.blocked(&self.host);
        blocked.map(ToolInstallError::Unsupported).map_or(Ok(()), Err)?;
        let found = (self.find)("softnet");
        Ok(found.map_or(Softnet::Missing, |_| Softnet::Installed))
    }

    /// Checks that `method` is a way to install `tool`.
    ///
    /// # Errors
    /// [`ToolInstallError::UnknownMethod`]
    pub fn check_method(&self, tool: InstallableTool, method: Option<&str>) -> Result<(), ToolInstallError> {
        let valid: Vec<_> = tool
            .choices(&self.host)
            .into_iter()
            .map(|choice| choice.method)
            .collect();
        match method {
            Some(method) if !valid.iter().any(|valid| valid == method) => Err(ToolInstallError::UnknownMethod {
                method: method.to_owned(),
                tool: tool.title(),
                valid: valid.join(", "),
            }),
            Some(_) | None => Ok(()),
        }
    }

    /// The way to install `tool`: `method`, or the best one. It has a command.
    ///
    /// # Errors
    /// When there is none that kinhin can carry out here.
    pub fn choose(
        &self,
        tool: InstallableTool,
        method: Option<&str>,
    ) -> Result<(InstallChoice, String), ToolInstallError> {
        self.check_method(tool, method)?;
        let unsupported = |why: String| Err(ToolInstallError::Unsupported(why));
        if let Some(why) = tool.blocked(&self.host) {
            return unsupported(why);
        }
        let mut choices = tool.choices(&self.host).into_iter();
        let is_meant = |choice: &InstallChoice| method.is_none_or(|method| choice.method == method);
        let Some(choice) = choices.find(is_meant) else {
            let noun = self.host.os.noun();
            return unsupported(format!("{} has no install option for this {noun}.", tool.title()));
        };
        let Some(command) = choice.command.clone() else {
            let page = choice.manual_url.unwrap_or_default();
            return unsupported(format!(
                "kinhin cannot install {} here. Download it from {page}, install it and open it once.",
                choice.title
            ));
        };
        if (self.find)("brew").is_none() {
            return Err(ToolInstallError::NoHomebrew);
        }
        Ok((choice, command))
    }

    /// Runs `line`, commands of a [`choose`](Self::choose) or [`SOFTNET_COMMAND`](Self::SOFTNET_COMMAND), one after the
    /// other up to the first that fails.
    ///
    /// # Errors
    /// When one fails or is cancelled.
    pub async fn run(&self, line: &str, cancel: &CancellationToken) -> Result<(), ToolInstallError> {
        for command in line.split(" && ") {
            self.run_one(command, cancel).await?;
        }
        Ok(())
    }

    /// Installs `tool` with the commands `line`.
    ///
    /// # Errors
    /// When one fails or is cancelled, or the tool is not there afterwards.
    pub async fn install(
        &self,
        tool: InstallableTool,
        line: &str,
        cancel: &CancellationToken,
    ) -> Result<(), ToolInstallError> {
        self.run(line, cancel).await?;
        if self.is_installed(tool) {
            Ok(())
        } else {
            Err(ToolInstallError::NotThere(tool.program()))
        }
    }

    async fn run_one(&self, line: &str, cancel: &CancellationToken) -> Result<(), ToolInstallError> {
        let failed = |why: String| ToolInstallError::Failed {
            command: line.to_owned(),
            why,
        };
        let mut words = line.split_whitespace();
        let name = words.next().unwrap_or_default();
        // The runner does not search the PATH, where a job could have put something else.
        let program = (self.find)(name).ok_or_else(|| match name {
            "brew" => ToolInstallError::NoHomebrew,
            name => failed(format!("{name} was not found")),
        })?;
        let command = Command {
            timeout: COMMAND_TIME,
            ..Command::new(program, words)
        };
        match self.runner.run(&command, cancel).await {
            Ok(result) if result.succeeded() => Ok(()),
            Ok(result) => Err(failed(failure_excerpt(&result, &self.redactor))),
            Err(CommandError::Cancelled) => Err(ToolInstallError::Cancelled),
            Err(error) => Err(failed(error.to_string())),
        }
    }
}

#[cfg(test)]
mod tests;
