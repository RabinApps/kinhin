//! The daemon as a service of the user's, which runs at login and is started again when it ends: a `LaunchAgent` of launchd on
//! macOS (`Daemon+LaunchAgent.swift`), a user unit of systemd on Linux (`Daemon+Systemd.swift`).
//!
//! It has the names that the Swift command gives it, so installing one kinhin puts it in the place of the other: only one
//! daemon can look after a host.

mod binary;
mod launch_agent;
mod restart;
mod systemd;

use std::ffi::OsString;
use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::Error;
use kinhin_core::clock::Clock;
use kinhin_core::command::{Command, CommandError, CommandRunner};
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::paths::{Paths, Platform};
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::redact::LogRedactor;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{CategorizedError, ErrorCategory, ShellResult, counted};
use tokio_util::sync::CancellationToken;

pub use crate::handoff::HandoffError;
pub use binary::service_binary;
pub(crate) use binary::stable_path;
pub use launch_agent::TartHome;
pub use restart::Patience;

/// Far more than an agent or a unit takes.
const MAX_FILE_BYTES: u64 = 1024 * 1024;

/// Why the service was not installed, restarted or removed. `Daemon.DaemonError`.
#[derive(Debug, thiserror::Error)]
pub enum ServiceError {
    /// This system has no service for it yet.
    #[error(
        "kinhin cannot run as a service on Windows yet: run `kinhin daemon` in a terminal, and leave that open for as long \
         as the fleet should run"
    )]
    NoServiceOnWindows,
    /// A service must not run this program. Holds why.
    #[error("{0}")]
    Refused(String),
    /// Nothing is installed.
    #[error("no daemon is installed — run `kinhin daemon install`")]
    NotInstalled,
    /// launchd still has the old agent, so the new one would not replace it.
    #[error(
        "could not stop the running daemon (launchctl bootout failed: {0}) — run `launchctl bootout \
         gui/$(id -u)/com.kinhin.daemon` and retry"
    )]
    BootoutFailed(String),
    /// launchd did not take the agent.
    #[error("launchctl bootstrap failed: {0}")]
    BootstrapFailed(String),
    /// The service was started, but the daemon does not run.
    #[error("launchctl bootstrapped the daemon but it is not healthy: {0}")]
    StartFailed(String),
    /// systemd did not start the unit. Holds the step and why.
    #[error("systemd did not start the daemon: {0}")]
    UnitFailed(String),
    /// The path of the program holds characters that a systemd unit cannot carry.
    #[error(
        "systemd cannot run a program whose path has quotes, backslashes or control characters ({0:?}); install kinhin in \
         another folder"
    )]
    UnusablePath(String),
    /// The old daemon still runs.
    #[error("could not restart the daemon for this build ({step} failed: {why})")]
    RestartFailed {
        /// The command that was to do it.
        step: &'static str,
        /// What it said.
        why: String,
    },
    /// The drain ended with tasks that a restart would lose.
    #[error(
        "{} still going, so the daemon was not restarted — try again when they end, or `kinhin daemon restart --force` to \
         cancel them",
        counted(*.0, "task run is", "task runs are")
    )]
    TasksStillRunning(i64),
    /// The drain ended while the daemon still did long work on the machine. Holds what.
    #[error(
        "the daemon is still busy with '{0}', so it was not restarted — try again when that has ended, or `kinhin daemon \
         restart --force` to cancel it"
    )]
    WorkStillRunning(&'static str),
    /// It was restarted, but no daemon answers. Holds the newest error in its log.
    #[error(
        "the daemon was restarted but did not answer afterwards, so it is not running.{} If it cannot read its tokens, run \
         `kinhin auth repair`; `kinhin logs` shows more",
        .0.as_ref().map(|error| format!(" The last daemon error: {error}.")).unwrap_or_default()
    )]
    NotAnswering(Option<String>),
    /// A file of the service could not be written or removed.
    #[error("could not change {}: {source}", path.display())]
    File {
        /// The file.
        path: PathBuf,
        /// Why.
        source: kinhin_core::Error,
    },
    /// `launchctl` or `systemctl` did not run.
    #[error(transparent)]
    Command(CommandError),
    /// What the user had set could not be written down for the new daemon.
    #[error("could not hand the fleet over to the new daemon: {0}")]
    Handoff(#[from] HandoffError),
    /// The user asked to stop. What was held back runs again.
    #[error("cancelled")]
    Cancelled,
}

impl CategorizedError for ServiceError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::NoServiceOnWindows
            | Self::BootoutFailed(_)
            | Self::BootstrapFailed(_)
            | Self::StartFailed(_)
            | Self::UnitFailed(_)
            | Self::UnusablePath(_)
            | Self::RestartFailed { .. }
            | Self::TasksStillRunning(_)
            | Self::WorkStillRunning(_)
            | Self::NotAnswering(_)
            | Self::Command(_) => ErrorCategory::Runtime,
            // The command line, or what is on the disk.
            Self::Refused(_) | Self::NotInstalled | Self::File { .. } | Self::Handoff(_) | Self::Cancelled => {
                ErrorCategory::Other
            }
        }
    }
}

impl From<CommandError> for ServiceError {
    fn from(error: CommandError) -> Self {
        match error {
            CommandError::Cancelled => Self::Cancelled,
            error => Self::Command(error),
        }
    }
}

/// What the service of this user is made with.
pub struct ServiceHost {
    /// Whose service it is. As a value, so that every system tests both.
    pub platform: Platform,
    /// Where kinhin's files are.
    pub paths: Paths,
    /// The user's home folder.
    pub home: PathBuf,
    /// `XDG_CONFIG_HOME`, for systemd. Ignored unless it is absolute.
    pub xdg_config_home: Option<OsString>,
    /// `KINHIN_LAUNCH_AGENTS_DIR`: the folder of the `LaunchAgents`, so that a test never touches the user's own.
    pub launch_agents: Option<OsString>,
    /// The value of `PATH`, where `systemctl` is.
    pub path: Option<OsString>,
    /// The file system.
    pub os: Arc<dyn Os>,
    /// The date.
    pub clock: Arc<dyn Clock>,
    /// Runs `launchctl` and `systemctl`.
    pub runner: Arc<dyn CommandRunner>,
    /// The log of the process.
    pub log: Log,
    /// Masks credentials.
    pub redactor: Arc<LogRedactor>,
}

/// Who runs services here.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Manager {
    Launchd,
    Systemd,
}

/// What was there before an install.
enum Before {
    Nothing,
    /// A service that this file describes.
    Service(Vec<u8>),
    Unreadable,
}

/// The service, installed or not.
pub struct InstalledDaemon {
    host: ServiceHost,
    manager: Manager,
    /// The file that describes it.
    file: PathBuf,
}

impl InstalledDaemon {
    /// The service of this user. Nothing is read or changed yet.
    ///
    /// # Errors
    /// [`ServiceError::NoServiceOnWindows`].
    pub fn new(host: ServiceHost) -> Result<Self, ServiceError> {
        let (manager, file) = match host.platform {
            Platform::MacOs => (Manager::Launchd, launch_agent::file(&host)),
            Platform::Linux => (Manager::Systemd, systemd::file(&host)),
            Platform::Windows => return Err(ServiceError::NoServiceOnWindows),
        };
        Ok(Self { host, manager, file })
    }

    /// Whether the file that describes it is there.
    #[must_use]
    pub fn is_installed(&self) -> bool {
        self.host.os.metadata(&self.file).is_ok()
    }

    /// What it is called: `LaunchAgent (com.kinhin.daemon)`.
    pub(crate) const fn name(&self) -> &'static str {
        match self.manager {
            Manager::Launchd => "LaunchAgent (com.kinhin.daemon)",
            Manager::Systemd => "service (kinhin.service)",
        }
    }

    /// Whether [`install`](Self::install) uses the `tart_home:` of the config: a `LaunchAgent` carries it.
    #[must_use]
    pub fn carries_tart_home(&self) -> bool {
        self.manager == Manager::Launchd
    }

    /// Writes the service for the program `binary`, which [`service_binary`] gave, and starts it. A daemon that runs is
    /// replaced, so installing again after an upgrade picks up the new program.
    ///
    /// An install that fails leaves the service as it was, so that nothing looks installed that does not run. Swift leaves
    /// the new file.
    ///
    /// # Errors
    /// [`ServiceError`] with the step that failed.
    pub async fn install(
        &self,
        binary: &str,
        tart_home: TartHome,
        cancel: &CancellationToken,
    ) -> Result<(), ServiceError> {
        let (text, name) = match self.manager {
            Manager::Launchd => (self.agent(binary, tart_home), "launchagent"),
            Manager::Systemd => (systemd::unit(binary)?, "systemd unit"),
        };
        let before = self.before();
        self.write_file(text.as_bytes())?;
        let written = format!("{name} written to {}", self.file.display());
        self.log().info("daemon", &written);
        let loaded = match self.manager {
            Manager::Launchd => self.load_agent(cancel).await,
            Manager::Systemd => self.load_unit(cancel).await,
        };
        if loaded.is_err() {
            self.undo(before).await;
        }
        loaded
    }

    /// The file as it is now.
    fn before(&self) -> Before {
        match read_bounded(&*self.host.os, &self.file, MAX_FILE_BYTES) {
            Ok(text) => Before::Service(text),
            Err(Error::Os(error)) if error.kind() == ErrorKind::NotFound => Before::Nothing,
            Err(_) => Before::Unreadable,
        }
    }

    /// Takes an install back. What goes wrong here is only logged: the user has to know why the install failed.
    async fn undo(&self, before: Before) {
        // The one of the install may be what ended it.
        let cancel = &CancellationToken::new();
        let undone = match before {
            Before::Nothing => self.uninstall(cancel).await,
            Before::Service(text) => match self.write_file(&text) {
                Ok(()) => {
                    match self.manager {
                        Manager::Launchd => self.reload_agent(cancel).await,
                        Manager::Systemd => self.reload_unit(cancel).await,
                    }
                    Ok(())
                }
                error => error,
            },
            Before::Unreadable => {
                let text = "the service that was there could not be read, so the new one stays";
                self.log().warn("daemon", text);
                return;
            }
        };
        let text = match undone {
            Ok(()) => "the install failed, and the service is as it was before".to_owned(),
            Err(error) => format!("the install failed and could not be taken back: {error}"),
        };
        self.log().warn("daemon", &text);
    }

    /// Stops the daemon and removes the service. Stopping is best effort, because it may not run; that the file goes is what
    /// matters. The instances and their jobs stay, for the next daemon.
    ///
    /// # Errors
    /// When the file cannot be removed.
    pub async fn uninstall(&self, cancel: &CancellationToken) -> Result<(), ServiceError> {
        match self.manager {
            Manager::Launchd => self.uninstall_agent(cancel).await,
            Manager::Systemd => self.uninstall_unit(cancel).await,
        }
    }

    fn log(&self) -> &Log {
        &self.host.log
    }

    async fn run(
        &self,
        program: &Path,
        arguments: &[&str],
        seconds: u64,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, CommandError> {
        let command = Command {
            timeout: Duration::from_secs(seconds),
            ..Command::new(program, arguments.iter().copied())
        };
        self.host.runner.run(&command, cancel).await
    }

    /// Logs that `what` did not run. A command that ran and failed is not worth a line: that is how one says that there was
    /// nothing to stop.
    fn note_failure(&self, what: &str, result: Result<ShellResult, CommandError>) {
        match result {
            Ok(_) | Err(CommandError::Cancelled) => {}
            Err(error) => self.log().warn("daemon", &format!("{what} failed: {error}")),
        }
    }

    /// Writes the file that describes the service.
    fn write_file(&self, text: &[u8]) -> Result<(), ServiceError> {
        let Self { host, file, .. } = self;
        let folder = file.parent().unwrap_or(file);
        create_private_directory(&*host.os, folder)
            .and_then(|()| write_private_file(&*host.os, text, file))
            .map_err(|source| self.unchanged(source))
    }

    fn remove_file(&self) -> Result<(), ServiceError> {
        if !self.is_installed() {
            return Ok(());
        }
        let removed = self.host.os.remove_file(&self.file);
        removed.map_err(|error| self.unchanged(error.into()))
    }

    fn unchanged(&self, source: kinhin_core::Error) -> ServiceError {
        ServiceError::File {
            path: self.file.clone(),
            source,
        }
    }
}
