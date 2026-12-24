//! How a command fails. `CLIExit` and `CLIError`.

use kinhin_domain::{CategorizedError, ErrorCategory};

/// It ran, and something needs attention.
pub(crate) const NEEDS_ATTENTION: u8 = 1;
/// The command line is wrong.
pub(crate) const USAGE: u8 = 2;
/// The config is the problem.
pub(crate) const CONFIG: u8 = 3;
/// The runtime, the daemon or the engine is the problem.
pub(crate) const RUNTIME: u8 = 4;
/// A token is the problem.
pub(crate) const AUTH: u8 = 5;
/// The user asked the command to end: 128 and the number of SIGINT.
pub(crate) const CANCELLED: u8 = 130;

/// Why a command failed, in the words the user reads, and its exit code.
#[derive(Debug, PartialEq, Eq)]
pub(crate) struct Failure {
    pub(crate) message: String,
    pub(crate) code: u8,
}

impl Failure {
    pub(crate) fn new(message: impl Into<String>, code: u8) -> Self {
        Self {
            message: message.into(),
            code,
        }
    }
}

impl<E: CategorizedError> From<E> for Failure {
    fn from(error: E) -> Self {
        let code = match error.category() {
            ErrorCategory::Config => CONFIG,
            ErrorCategory::Auth => AUTH,
            ErrorCategory::Runtime => RUNTIME,
            ErrorCategory::Other => NEEDS_ATTENTION,
        };
        Self::new(error.to_string(), code)
    }
}

#[cfg(test)]
mod tests {
    use kinhin_testkit::control::FakeError;

    use super::*;

    /// `CLIExitTests.testEveryErrorCategoryHasItsOwnCode`
    #[test]
    fn each_kind_of_error_has_its_code() {
        assert_eq!(Failure::from(FakeError::new("broken")), Failure::new("broken", RUNTIME));
        assert_eq!(Failure::from(FakeError::auth("refused")), Failure::new("refused", AUTH));
        let other = kinhin_core::Error::NoFileName;
        assert_eq!(Failure::from(other).code, NEEDS_ATTENTION);
        let config = kinhin_daemon::SetupError::NoAccount;
        assert_eq!(Failure::from(config).code, CONFIG);
    }
}
