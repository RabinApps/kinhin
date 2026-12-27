//! What can go wrong in the engine.

use kinhin_core::credentials::CredentialError;
use kinhin_domain::{
    AccessProblem, AccountName, CategorizedError, DateError, ErrorCategory, ForgeError, ForgeId, RedactedText,
    RuntimeError,
};
use kinhin_plan::healing::Outcome;

use crate::eta::EtaError;

/// Why an engine cannot be made.
#[derive(Debug, thiserror::Error)]
pub enum EngineError {
    /// The machine's clock is set to a date that no record can hold.
    #[error("the clock of this machine is wrong: {0}")]
    Clock(#[from] DateError),
}

/// Why [`Engine::start`](crate::Engine::start) left the fleet stopped.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum StartError {
    /// No account could be attached. This is the last reason, which is also in the status.
    #[error("{0}")]
    NoForge(String),
    /// The engine was stopped before it had started.
    #[error("the fleet was stopped before it had started")]
    Stopped,
    /// The engine broke down while it started. The status says how.
    #[error("the fleet engine failed while it started")]
    Failed,
}

/// Why an account has no forge.
#[derive(Debug, thiserror::Error)]
pub enum ConnectError {
    /// Nobody stored a token for it.
    #[error("account '{0}' has no token stored — run: kinhin auth set --account {0}")]
    NoToken(AccountName),
    /// Nobody signed the machine in to Kinhin Relay for it.
    #[error("account '{0}' has no machine token — run: kinhin auth relay --account {0}")]
    NotSignedIn(AccountName),
    /// The stored token could not be read.
    #[error("the token of account '{account}' could not be read: {}", .source.reason())]
    UnreadableToken {
        /// The account.
        account: AccountName,
        /// Why.
        source: CredentialError,
    },
    /// Looking for the token broke down.
    #[error("the token of account '{account}' could not be read: {source}")]
    TokenReadFailed {
        /// The account.
        account: AccountName,
        /// How.
        source: tokio::task::JoinError,
    },
    /// The forge refused it or did not answer.
    #[error(transparent)]
    Forge(ForgeError),
}

impl ConnectError {
    /// Whether the forge was not even asked, because there is no token to show it.
    pub(crate) const fn is_about_token(&self) -> bool {
        match self {
            Self::NoToken(_) | Self::NotSignedIn(_) | Self::UnreadableToken { .. } | Self::TokenReadFailed { .. } => {
                true
            }
            Self::Forge(_) => false,
        }
    }
}

impl CategorizedError for ConnectError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::NoToken(_) | Self::NotSignedIn(_) => ErrorCategory::Auth,
            Self::UnreadableToken { source, .. } => source.category(),
            Self::TokenReadFailed { .. } => ErrorCategory::Runtime,
            Self::Forge(error) => error.category(),
        }
    }

    fn access_problem(&self) -> Option<AccessProblem> {
        match self {
            Self::NoToken(_) | Self::NotSignedIn(_) | Self::UnreadableToken { .. } | Self::TokenReadFailed { .. } => {
                None
            }
            Self::Forge(error) => error.access_problem(),
        }
    }
}

impl From<kinhin_forges::Error> for ConnectError {
    fn from(error: kinhin_forges::Error) -> Self {
        Self::Forge(error.into())
    }
}

impl From<kinhin_forges::relay::RelayError> for ConnectError {
    fn from(error: kinhin_forges::relay::RelayError) -> Self {
        Self::Forge(error.into())
    }
}

/// Why the engine did not do what a client asked for. The texts are those of Swift's `EngineError`, which clients show.
#[derive(Debug, thiserror::Error)]
pub enum ActionError {
    /// The name is not one of kinhin's, or no instance has it.
    #[error("'{0}' is not a VM managed by kinhin")]
    UnknownVm(String),
    /// No job in the queue has this id, or several begin with it.
    #[error("no queued job '{0}': it may have already started (run `kinhin queue` for the current list)")]
    UnknownQueuedJob(String),
    /// The instance's pipeline has no such job, or the job no such step. Holds the job.
    #[error("'{0}' is not a job of this VM's pipeline")]
    UnknownPipelineJob(String),
    /// The jobs that wait on this forge cannot be queued again or skipped.
    #[error("no queue implementation for {}", .0.display_name())]
    NoQueueActions(ForgeId),
    /// The account could not be attached with a new token: the forge refused it or did not answer. What was attached
    /// before stays.
    #[error("{problem}")]
    NotAttached {
        /// Why, with the account's name. The status shows the same.
        problem: RedactedText,
        /// What kind of failure that was.
        category: ErrorCategory,
    },
    /// Healing has no event with this id.
    #[error("'{0}' is not a healing event — see `kinhin heal` for the open ones")]
    UnknownHealingEvent(String),
    /// The event does not wait for the user.
    #[error("healing event {id} is {}, not waiting on you", .outcome.as_str())]
    HealingEventClosed {
        /// The event.
        id: String,
        /// How far it is.
        outcome: Outcome,
    },
    /// Nothing is repaired while the fleet is stopped.
    #[error("the fleet is stopped; start it before approving a fix")]
    HealingStopped,
    /// The history behind the estimates could not be used.
    #[error(transparent)]
    Eta(#[from] EtaError),
    /// The forge failed.
    #[error(transparent)]
    Forge(#[from] ForgeError),
}

impl CategorizedError for ActionError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::UnknownVm(_)
            | Self::UnknownQueuedJob(_)
            | Self::UnknownPipelineJob(_)
            | Self::NoQueueActions(_)
            | Self::UnknownHealingEvent(_)
            | Self::HealingEventClosed { .. }
            | Self::HealingStopped
            | Self::Eta(_) => ErrorCategory::Runtime,
            Self::NotAttached { category, .. } => *category,
            Self::Forge(error) => error.category(),
        }
    }
}

/// Why an instance did not get as far as its job.
#[derive(Debug, thiserror::Error)]
pub(crate) enum LifecycleError {
    /// Someone else ended it, and that one removes the instance.
    #[error("cancelled")]
    Cancelled,
    /// The instance failed.
    #[error(transparent)]
    Runtime(#[from] RuntimeError),
    /// The forge failed, or the runner's registration.
    #[error(transparent)]
    Forge(#[from] ForgeError),
}
