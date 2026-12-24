//! The errors of this crate: `RPCError`, and of `Daemon.DaemonError` the two cases of the lock. The messages are Swift's.

use std::io;
use std::path::PathBuf;

use kinhin_domain::{CategorizedError, ErrorCategory};

/// Why the daemon could not serve, or could not be called.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    /// Another process, or another lock in this one, holds the daemon lock.
    #[error("a daemon is already running")]
    AlreadyRunning,
    /// The daemon lock could not be taken for another reason.
    #[error("could not take the daemon lock: cannot use {}: {source}", path.display())]
    LockFailed {
        /// The lock file, or its directory.
        path: PathBuf,
        /// What the machine said.
        source: kinhin_core::Error,
    },
    /// The machine gave no socket.
    #[error("could not create unix socket")]
    SocketCreateFailed(#[source] io::Error),
    /// The socket's path is taken or cannot be used.
    #[error("could not bind socket at {} (is another daemon running?)", path.display())]
    BindFailed {
        /// The socket.
        path: PathBuf,
        /// What the machine said.
        source: io::Error,
    },
    /// The machine refused to listen.
    #[error("could not listen on socket")]
    ListenFailed(#[source] io::Error),
    /// The path does not fit in the address of a Unix socket.
    #[error("socket path too long")]
    SocketPathTooLong,
    /// The socket or its directory could not be closed to other users.
    #[error("could not restrict {} to the current user", path.display())]
    PermissionsFailed {
        /// The socket or its directory.
        path: PathBuf,
        /// What the machine said.
        source: kinhin_core::Error,
    },
    /// A process answers on the socket.
    #[error("another daemon is already serving {}", .0.display())]
    AlreadyServing(PathBuf),
    /// Something else is at the path, such as a symbolic link, or it belongs to another user. It is left alone.
    #[error("{} is not a socket directory or socket owned by this user", path.display())]
    UnsafeSocketPath {
        /// The socket or its directory.
        path: PathBuf,
        /// What the machine said, when it was the one to refuse.
        source: Option<io::Error>,
    },
    /// Nothing listens on the socket.
    #[error("could not connect to daemon at {} — is `kinhin daemon` running?", path.display())]
    ConnectionFailed {
        /// The socket.
        path: PathBuf,
        /// What the machine said; `None` when there is no socket.
        source: Option<io::Error>,
    },
    /// The request could not be sent.
    #[error("the connection to the daemon broke: {0}")]
    ConnectionBroke(#[source] io::Error),
    /// No answer came in time, or the daemon closed the connection without one. A change may still complete.
    #[error("daemon did not answer in time")]
    Timeout(#[source] Option<io::Error>),
    /// The daemon answered that it could not do it.
    #[error("daemon rejected the request: {0}")]
    Rejected(String),
    /// The answer is larger than an answer may be.
    #[error("daemon answered with more data than a response may hold")]
    ResponseTooLarge,
    /// The answer, or its payload, is not one this version can read.
    #[error("could not read the daemon's answer: {0}")]
    UnreadableAnswer(#[source] serde_json::Error),
    /// The parameters have no JSON form.
    #[error("could not write the request: {0}")]
    UnwritableRequest(#[source] serde_json::Error),
    /// The daemon is from before benchmarks.
    #[error("benchmarks are not supported here: this daemon predates benchmarks — restart it after updating kinhin")]
    NoBenchmarks,
    /// This system has no way to reach a daemon yet.
    #[error("the daemon's RPC is not available on Windows yet")]
    NoTransport,
}

impl CategorizedError for Error {
    fn category(&self) -> ErrorCategory {
        ErrorCategory::Runtime
    }
}
