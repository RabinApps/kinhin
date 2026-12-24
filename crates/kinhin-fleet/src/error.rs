//! What can go wrong in the engine.

use kinhin_domain::{AccountName, DateError, ForgeError, RuntimeError};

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
    /// The stored token could not be read.
    #[error("the token of account '{account}' could not be read: {source}")]
    UnreadableToken {
        /// The account.
        account: AccountName,
        /// Why.
        source: kinhin_core::Error,
    },
    /// The forge refused it or did not answer.
    #[error(transparent)]
    Forge(ForgeError),
}

impl From<kinhin_forges::Error> for ConnectError {
    fn from(error: kinhin_forges::Error) -> Self {
        Self::Forge(error.into())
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
