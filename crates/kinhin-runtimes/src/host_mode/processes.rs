//! The processes of this machine: which one is still the one that was started, and how it ends with all it started.
//!
//! The system gives the number of a process that ended to another one. So a process is only known by its number
//! together with the moment it started, and nothing is stopped of which the two do not fit.

#[cfg(unix)]
mod unix;
#[cfg(unix)]
pub(super) use unix::{earlier_daemon, end, enter, identity, leave, start_apart, wait};

#[cfg(windows)]
mod windows;
#[cfg(windows)]
pub(super) use windows::{earlier_daemon, end, enter, identity, leave, start_apart, wait};

use std::io;

use serde::{Deserialize, Serialize};

/// One process, and never another one with its number.
#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub(super) struct Identity {
    /// Its number.
    pub(super) pid: u32,
    /// When it started, as the system writes it. Only good for a comparison.
    pub(super) started: String,
}

impl Identity {
    /// Whether it still runs.
    pub(super) fn is_alive(&self) -> io::Result<bool> {
        identity(self.pid).map(|found| found.as_ref() == Some(self))
    }
}

/// The processes that belong to one runner.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
pub(super) struct Record {
    /// The one that looks after the others and ends with them. An instance of the Swift engine has none.
    pub(super) supervisor: Option<Identity>,
    /// The runner agent; `None` until it runs.
    pub(super) runner: Option<Identity>,
}

impl Record {
    pub(super) fn identities(&self) -> impl Iterator<Item = &Identity> {
        self.supervisor.iter().chain(&self.runner)
    }

    /// Whether some of it still runs.
    pub(super) fn is_alive(&self) -> io::Result<bool> {
        let mut answers = self.identities().map(Identity::is_alive);
        // Without an answer it is not known to have ended.
        let decisive = answers.find(|is_alive| !matches!(is_alive, Ok(false)));
        decisive.unwrap_or(Ok(false))
    }
}
