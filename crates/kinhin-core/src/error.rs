//! The errors of this crate.

use std::fmt;
use std::io;

use kinhin_domain::{CategorizedError, ErrorCategory};

/// Why a file, a directory or a lock could not be used.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    /// The machine refused a call.
    #[error(transparent)]
    Os(#[from] io::Error),
    /// Something that is not a directory stands where one is needed.
    #[error("not a directory")]
    NotADirectory,
    /// The directory's owner could replace what is inside it at will.
    #[error("a private directory belongs to another user (uid {uid}); not using it")]
    UntrustedOwner {
        /// Who owns it.
        uid: u32,
    },
    /// The path does not end in a file name.
    #[error("the path has no file name")]
    NoFileName,
    /// The private file was not written. Whatever was at its path is unchanged.
    #[error("{source}")]
    NotWritten {
        /// What stopped the write.
        source: io::Error,
        /// Set when the temporary file could not be removed either.
        leftover: Option<io::Error>,
    },
    /// A FIFO, a device or a directory stands where a state file is expected.
    #[error("not a regular file")]
    NotARegularFile,
    /// The state file is larger than a state file may be.
    #[error("{size} bytes is over the {limit}-byte limit")]
    TooLarge {
        /// The size of the file.
        size: u64,
        /// The most it may hold.
        limit: u64,
    },
    /// The state file held more than it claimed when it was opened.
    #[error("grew past the {limit}-byte limit")]
    GrewPastLimit {
        /// The most it may hold.
        limit: u64,
    },
}

impl CategorizedError for Error {
    /// Swift throws system errors for these, which it does not sort any further.
    fn category(&self) -> ErrorCategory {
        ErrorCategory::Other
    }
}

/// Work that failed without stopping the caller, which must still log it.
#[derive(Debug)]
pub struct Warning {
    /// What was being done, such as "securing /path".
    pub what: String,
    /// Why it failed.
    pub error: Error,
}

impl fmt::Display for Warning {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{} failed: {}", self.what, self.error)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn file_errors_are_in_no_special_category() {
        assert_eq!(Error::NotADirectory.category(), ErrorCategory::Other);
        assert_eq!(
            Error::Os(io::ErrorKind::NotFound.into()).category(),
            ErrorCategory::Other
        );
    }
}
