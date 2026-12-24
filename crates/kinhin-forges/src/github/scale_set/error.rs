//! What can go wrong with a scale set.

use crate::Error;

/// Why a scale set does not work. The texts are Swift's.
#[derive(Debug, thiserror::Error)]
pub enum ScaleSetError {
    /// The token of the message queue has expired. A new one comes with a refreshed session.
    #[error("scale-set message queue token expired")]
    TokenExpired,
    /// Another session is open for the scale set.
    #[error(
        "scale-set session conflict: GitHub still holds an earlier session for this scale set (a previous run that did \
         not shut down cleanly, or another kinhin instance); retrying until it expires"
    )]
    Conflict,
    /// The queue cannot be changed: kinhin does not read it.
    #[error("{0} is not supported for scale-set accounts: jobs are delivered by GitHub, not read from a queue")]
    Unsupported(&'static str),
    /// Nothing listens yet, or any more.
    #[error("scale-set session is not active: the listener is not started")]
    NotListening,
    /// GitHub gave no token to manage scale sets with.
    #[error("scale-set admin token unavailable: {0}")]
    AdminToken(#[source] Box<Error>),
    /// The scale set could not be found or made.
    #[error("scale-set id unavailable: {0}")]
    Id(#[source] Box<Error>),
    /// The answer has something that is not used as it is.
    #[error("scale-set message service failed: {0}")]
    Service(String),
    /// GitHub made no runner.
    #[error("scale-set JIT config generation failed: {0}")]
    Jit(#[source] Box<Error>),
    /// What a listener met last.
    #[error("{0}")]
    Listener(String),
}
