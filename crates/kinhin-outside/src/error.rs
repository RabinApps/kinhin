//! The errors of this crate.

use std::io;

use kinhin_domain::{CategorizedError, ErrorCategory, RuntimeError};

/// Why a runner outside its guest, or a step of it, goes no further.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    /// The runner, or a guest behind it, asked for something that nobody looked at.
    #[error("kinhin refuses this: {0}")]
    Refused(String),
    /// An instance cannot start, or a step of it has to end.
    #[error("{instance} keeps its runner outside the VM: {reason}")]
    Unavailable {
        /// The instance.
        instance: String,
        /// What is wrong.
        reason: String,
    },
    /// The kernel cannot hold the runner in, so nothing of it starts.
    #[error("Landlock cannot confine Atlassian's runner: {0}")]
    NoLandlock(String),
    /// What a call of the runner waited for failed, with the reason in words, because several calls can wait for it.
    #[error("{0}")]
    Step(String),
    /// The container runtime failed.
    #[error(transparent)]
    Runtime(RuntimeError),
    /// Whoever asked is gone, or the instance ends.
    #[error("cancelled")]
    Cancelled,
    /// The machine refused something.
    #[error(transparent)]
    Io(#[from] io::Error),
    /// A private file could not be written.
    #[error(transparent)]
    File(#[from] kinhin_core::Error),
}

impl Error {
    /// A request that is refused.
    pub(crate) fn refused(what: impl Into<String>) -> Self {
        Self::Refused(what.into())
    }

    /// `instance` cannot go on, for `reason`.
    pub(crate) fn unavailable(instance: &str, reason: impl Into<String>) -> Self {
        Self::Unavailable {
            instance: instance.to_owned(),
            reason: reason.into(),
        }
    }
}

impl From<RuntimeError> for Error {
    fn from(error: RuntimeError) -> Self {
        match error {
            RuntimeError::Cancelled => Self::Cancelled,
            other => Self::Runtime(other),
        }
    }
}

impl CategorizedError for Error {
    fn category(&self) -> ErrorCategory {
        ErrorCategory::Runtime
    }
}
