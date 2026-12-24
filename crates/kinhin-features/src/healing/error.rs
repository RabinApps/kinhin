//! Why a model gave no advice.

use std::time::Duration;

/// What can go wrong between kinhin and a model.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    /// The system's certificates or proxy settings cannot be read.
    #[error("the connection to Ollama could not be set up: {0}")]
    Setup(#[source] reqwest::Error),
    /// Logs may not be sent there.
    #[error("the Ollama host is not allowed: it must be this machine or an https server, without a user or password")]
    Host,
    /// It took too long.
    #[error("the model did not answer within {}s", .0.as_secs())]
    TimedOut(Duration),
    /// It cannot be reached. The address is left out.
    #[error("Ollama cannot be reached: {0}")]
    Network(#[source] reqwest::Error),
    /// It answered with an error.
    #[error("Ollama answered HTTP {status} on /{path}")]
    Status {
        /// The status.
        status: u16,
        /// What was asked.
        path: &'static str,
    },
    /// It sent more than an answer can have.
    #[error("Ollama sent more than {0} bytes")]
    TooLarge(usize),
    /// The answer is not in the form that was asked for.
    #[error("the answer cannot be read: {0}")]
    Unreadable(#[from] serde_json::Error),
    /// The model chose nothing.
    #[error("{0} gave no choice")]
    NoChoice(String),
    /// The model chose something that was not offered.
    #[error("{model} chose {choice:?}, which is not one of the options")]
    NotAnOption {
        /// The model.
        model: String,
        /// What it chose.
        choice: String,
    },
}
