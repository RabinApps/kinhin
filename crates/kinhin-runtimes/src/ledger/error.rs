//! The errors of the ledger.

use std::io;

use kinhin_domain::{CategorizedError, ErrorCategory};

/// Why the ledger could not be read or written. An instance must not start then: its slot may be taken.
#[derive(Debug, thiserror::Error)]
pub enum LedgerError {
    /// The folders of the ledger cannot be made, or belong to another user.
    #[error("the instance ledger cannot be used: {0}")]
    Folder(#[source] kinhin_core::Error),
    /// The lock of the whole ledger cannot be taken.
    #[error("the instance ledger cannot be locked: {0}")]
    Lock(#[source] io::Error),
    /// The records cannot be listed.
    #[error("the instance ledger cannot be read: {0}")]
    Read(#[source] io::Error),
    /// A record cannot be written. With [`io::ErrorKind::WouldBlock`] another process that is alive holds it.
    #[error("the instance record of {name} cannot be written: {source}")]
    Write {
        /// The name in the record.
        name: String,
        /// Why not.
        source: io::Error,
    },
    /// A record that is no longer needed cannot be removed.
    #[error("{0}")]
    Remove(#[source] io::Error),
    /// The name would not be a plain file name.
    #[error("'{0}' cannot be the name of an instance record")]
    InvalidName(String),
}

impl CategorizedError for LedgerError {
    /// Swift throws system errors for these, which it does not sort any further.
    fn category(&self) -> ErrorCategory {
        ErrorCategory::Other
    }
}
