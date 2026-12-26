//! Installing what runs jobs, for `kinhin setup repair`. `RuntimeInstaller.swift`.

use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::command::{Command, CommandError, CommandRunner, OnText, failure_excerpt};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{CategorizedError, ErrorCategory, HostFacts, HostOs, RuntimeId, Secret};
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

    /// The one that `runtime` needs. Jobs on the machine itself need none, and Hyper-V is a part of Windows.
    #[must_use]
    pub const fn of(runtime: RuntimeId) -> Option<Self> {
        match runtime {
            RuntimeId::Docker => Some(Self::Docker),
            RuntimeId::AppleContainer => Some(Self::Container),
            RuntimeId::Tart => Some(Self::Tart),
            RuntimeId::HyperV | RuntimeId::Host => None,
        }
    }

    /// The runtime that needs it.
    pub(crate) const fn runtime(self) -> RuntimeId {
        match self {
            Self::Docker => RuntimeId::Docker,
            Self::Container => RuntimeId::AppleContainer,
            Self::Tart => RuntimeId::Tart,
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
enum Softnet {
    /// It is installed.
    Installed,
    /// `strict` cannot start a VM.
    Missing,
}

/// What is to be done to have a tool.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Installation {
    /// What to say first.
    before: Vec<String>,
    /// The commands, if any are needed.
    pub command: Option<String>,
    /// What has to be there after them.
    result: Option<InstallableTool>,
    /// What to say once they have succeeded.
    after: Option<String>,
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
    /// The `PATH` of the commands, when it is not that of this process. That of a service of launchd lacks the programs from
    /// Homebrew, and some of those start each other.
    pub search_path: Option<String>,
}

impl ToolInstaller {
    /// Whether `tool` is there.
    #[must_use]
    pub fn is_installed(&self, tool: InstallableTool) -> bool {
        (self.find)(tool.program()).is_some()
    }

    /// Whether Softnet is there, or why it cannot be.
    ///
    /// # Errors
    /// [`ToolInstallError::Unsupported`] on a Mac that is too old for it.
    fn softnet(&self) -> Result<Softnet, ToolInstallError> {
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
    fn choose(&self, tool: InstallableTool, method: Option<&str>) -> Result<(InstallChoice, String), ToolInstallError> {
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
        if choice.needs_terminal {
            return unsupported(format!(
                "{} asks for a password while it is installed, so that takes a terminal: `kinhin setup repair {}`",
                choice.title,
                tool.program()
            ));
        }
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

    /// Checks that `tool` is there.
    ///
    /// # Errors
    /// When it cannot run on this machine or is not installed.
    pub(crate) fn require(&self, tool: InstallableTool) -> Result<(), ToolInstallError> {
        let why = tool.blocked(&self.host).or_else(|| {
            let is_missing = !self.is_installed(tool);
            is_missing.then(|| format!("{} is not installed.", tool.title()))
        });
        why.map(ToolInstallError::Unsupported).map_or(Ok(()), Err)
    }

    /// What it takes to have `tool`, by way of `method` or the best one. A Tart that did not come from here can lack Softnet,
    /// without which `strict`, the usual isolation, starts no VM.
    ///
    /// # Errors
    /// When kinhin cannot do it here.
    pub fn plan(&self, tool: InstallableTool, method: Option<&str>) -> Result<Installation, ToolInstallError> {
        self.check_method(tool, method)?;
        if !self.is_installed(tool) {
            return self
                .choose(tool, method)
                .map(|(choice, command)| missing(tool, choice, command));
        }
        let mut done = Installation {
            before: vec![format!("{} is already installed", tool.title())],
            command: None,
            result: None,
            after: None,
        };
        if tool != InstallableTool::Tart {
            return Ok(done);
        }
        match self.softnet() {
            Err(why) => done
                .before
                .push(format!("Tart is installed, but Softnet can't be set up here: {why}")),
            Ok(Softnet::Installed) => done.before.push(format!(
                "Softnet is installed. If strict VMs don't start, give it root (one-time): {SOFTNET_ROOT}"
            )),
            Ok(Softnet::Missing) => {
                done.before.push(format!("installing Softnet: {SOFTNET}"));
                done.command = Some(SOFTNET.to_owned());
                done.after = Some(format!("installed Softnet. Give it root (one-time): {SOFTNET_ROOT}"));
            }
        }
        Ok(done)
    }

    /// Does what [`plan`](Self::plan) found, and tells `say` line by line how it goes.
    ///
    /// # Errors
    /// When a command fails or is cancelled, or the tool is not there afterwards.
    pub async fn carry_out(
        &self,
        plan: &Installation,
        cancel: &CancellationToken,
        say: &mut OnText<'_>,
    ) -> Result<(), ToolInstallError> {
        plan.before.iter().for_each(|line| say(line));
        if let Some(command) = &plan.command {
            self.run(command, cancel).await?;
        }
        let missing = plan.result.filter(|tool| !self.is_installed(*tool));
        if let Some(tool) = missing {
            return Err(ToolInstallError::NotThere(tool.program()));
        }
        plan.after.iter().for_each(|line| say(line));
        Ok(())
    }

    /// Runs `line`, commands of a [`plan`](Self::plan) or others that a runtime needs, one after the
    /// other up to the first that fails.
    ///
    /// # Errors
    /// When one fails or is cancelled.
    pub(crate) async fn run(&self, line: &str, cancel: &CancellationToken) -> Result<(), ToolInstallError> {
        for command in line.split(" && ") {
            let words: Vec<_> = command.split_whitespace().map(str::to_owned).collect();
            self.run_words(&words, cancel).await?;
        }
        Ok(())
    }

    /// Runs the program that the first of `words` names with the others as its arguments.
    ///
    /// # Errors
    /// When it fails or is cancelled.
    pub(crate) async fn run_words(&self, words: &[String], cancel: &CancellationToken) -> Result<(), ToolInstallError> {
        let failed = |why: String| ToolInstallError::Failed {
            command: words.join(" "),
            why,
        };
        let (name, arguments) = words
            .split_first()
            .map_or(("", &[][..]), |(name, rest)| (name.as_str(), rest));
        // The runner does not search the PATH, where a job could have put something else.
        let program = (self.find)(name).ok_or_else(|| match name {
            "brew" => ToolInstallError::NoHomebrew,
            name => failed(format!("{name} was not found")),
        })?;
        let path = self.search_path.iter().cloned().map(Secret::new);
        let command = Command {
            timeout: COMMAND_TIME,
            environment: path.map(|path| ("PATH".to_owned(), path)).collect(),
            ..Command::new(program, arguments.iter().cloned())
        };
        match self.runner.run(&command, cancel).await {
            Ok(result) if result.succeeded() => Ok(()),
            Ok(result) => Err(failed(failure_excerpt(&result, &self.redactor))),
            Err(CommandError::Cancelled) => Err(ToolInstallError::Cancelled),
            Err(error) => Err(failed(error.to_string())),
        }
    }
}

/// How to install `tool`, which is not there, with `command`.
fn missing(tool: InstallableTool, choice: InstallChoice, command: String) -> Installation {
    let first = format!("installing {}: {command}", choice.title);
    // The license of Docker Desktop is worth knowing before it is installed.
    let (before, after) = if tool == InstallableTool::Docker {
        (vec![first, choice.detail], "installed Docker".to_owned())
    } else {
        (vec![first], format!("installed {}. {}", tool.title(), choice.detail))
    };
    Installation {
        before,
        command: Some(command),
        result: Some(tool),
        after: Some(after),
    }
}

#[cfg(test)]
mod tests;
