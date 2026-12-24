//! Why a config does not load.

use kinhin_domain::{CategorizedError, ErrorCategory};

use crate::cron::CronError;
use crate::telemetry::CaFileError;
use crate::yaml::{DecodeError, SyntaxError};

/// A config that does not load. Displays as one line that names the key and what it must be.
#[derive(Debug, thiserror::Error)]
#[non_exhaustive]
pub enum ConfigError {
    /// The text is not YAML.
    #[error("config: not valid YAML — {0}")]
    Syntax(#[from] SyntaxError),
    /// The text of a repository's own config file is not YAML.
    #[error("config: .kinhin config file is not valid YAML: {source}")]
    ProjectFileSyntax {
        /// What is wrong with it.
        source: SyntaxError,
    },
    /// `telemetry.ca_file` cannot be used.
    #[error("config: telemetry.ca_file: {0}")]
    CaFile(#[from] CaFileError),
    /// `tasks[].schedule.cron` is no cron expression.
    #[error("config: {key}: {source}")]
    Cron {
        /// The key.
        key: String,
        /// What is wrong with the expression.
        source: CronError,
    },
    /// A value is not what its key takes, or contradicts another. The text says which and why.
    #[error("config: {0}")]
    Invalid(String),
}

impl ConfigError {
    /// This error with `key` before the text, for a section that has the same rules in several places.
    pub(crate) fn under(&self, key: &str) -> Self {
        let text = self.to_string();
        Self::Invalid(format!("{key}: {}", text.strip_prefix("config: ").unwrap_or(&text)))
    }
}

impl From<DecodeError> for ConfigError {
    fn from(error: DecodeError) -> Self {
        Self::Invalid(error.to_string())
    }
}

impl CategorizedError for ConfigError {
    fn category(&self) -> ErrorCategory {
        ErrorCategory::Config
    }
}

/// What every section returns.
pub(crate) type Result<T> = std::result::Result<T, ConfigError>;

/// Returns [`ConfigError::Invalid`] with a formatted text.
macro_rules! invalid {
    ($($text:tt)+) => {
        return Err($crate::error::ConfigError::Invalid(format!($($text)+)))
    };
}
