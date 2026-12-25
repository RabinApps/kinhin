//! How the service of the daemon fails.

use std::path::PathBuf;

use kinhin_core::command::CommandError;
use kinhin_domain::{CategorizedError, ErrorCategory, counted};

use crate::handoff::HandoffError;

/// Why the service was not installed, restarted or removed. `Daemon.DaemonError`.
#[derive(Debug, thiserror::Error)]
pub enum ServiceError {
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
    /// Windows did not say who the user is.
    #[error("Windows did not say who you are (whoami /user), so there can be no task that is only yours")]
    UnknownUser,
    /// The program that starts the daemon without a window is not there. Holds where it should be.
    #[error("{} is missing, which starts the daemon without a window; install kinhin again", .0.display())]
    NoLauncher(PathBuf),
    /// The daemon that answers does not belong to the service, and would keep that from starting.
    #[error("a daemon runs already that is not installed; end it (Ctrl-C in its terminal) and try again")]
    OtherDaemon,
    /// The Task Scheduler does not have the task, or its daemon does not run. Holds why.
    #[error("the Task Scheduler does not run the daemon: {0}")]
    TaskFailed(String),
    /// The task is still there.
    #[error("the Task Scheduler did not remove the task of the daemon: {0}")]
    TaskNotRemoved(String),
    /// A path holds something that the Task Scheduler replaces.
    #[error(
        "the Task Scheduler cannot use a path with quotes, '%', '$(' or control characters ({0:?}); use another folder"
    )]
    UnusableTaskPath(String),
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
            Self::UnknownUser
            | Self::NoLauncher(_)
            | Self::OtherDaemon
            | Self::TaskFailed(_)
            | Self::TaskNotRemoved(_)
            | Self::UnusableTaskPath(_)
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
