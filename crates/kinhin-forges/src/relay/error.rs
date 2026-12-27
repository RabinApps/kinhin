//! What can go wrong with Kinhin Relay. `RelayError` in `RelayModels.swift`.

use kinhin_domain::{AccessProblem, CategorizedError, ErrorCategory, RedactedText};

use super::server::DEFAULT_SERVER;

/// Why Kinhin Relay does not work. The texts are Swift's, but they say "this machine" for "this Mac".
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum RelayError {
    /// The server is no address that the token may go to.
    #[error(
        "'{0}' is not a Kinhin Relay server URL: use https://… (for example {DEFAULT_SERVER}), or http://localhost:… for \
         a relay on this machine"
    )]
    BadServer(RedactedText),
    /// The account has no machine id.
    #[error("'{0}' is not a Kinhin Relay machine id. Sign this machine in again: kinhin auth relay")]
    BadMachineId(String),
    /// The server started no sign-in.
    #[error("Kinhin Relay would not start a sign-in: {0}")]
    SignInRefused(RedactedText),
    /// Nobody approved the code in time.
    #[error("The sign-in code expired before it was approved. Run kinhin auth relay again.")]
    SignInExpired,
    /// Somebody said no in the browser.
    #[error("The sign-in was denied in the browser.")]
    SignInDenied,
    /// The sign-in was approved, and the server did not take the machine.
    #[error("Kinhin Relay approved the sign-in but would not enroll this machine: {0}")]
    ClaimFailed(RedactedText),
    /// The answer is not what the API documents.
    #[error("Kinhin Relay sent an unexpected response ({0})")]
    UnexpectedResponse(&'static str),
    /// The server does not know the token any more.
    #[error(
        "Kinhin Relay no longer accepts this machine's token (it was removed or its token revoked). Sign it in again: \
         kinhin auth relay"
    )]
    Revoked,
    /// Another program connected with the same token.
    #[error(
        "Another program connected to Kinhin Relay as this machine, so kinhin stepped aside. Stop the kinhin-relay CLI \
         or the Kinhin Relay app on this machine."
    )]
    Replaced,
    /// The server did not accept what kinhin sent.
    #[error("Kinhin Relay rejected this machine's connection: {0}")]
    Rejected(RedactedText),
    /// The server needs a newer kinhin.
    #[error(
        "Kinhin Relay needs kinhin {minimum} or later; this is {current}. Update kinhin (kinhin update) to take Relay \
         jobs again."
    )]
    UpdateRequired {
        /// The oldest version it accepts.
        minimum: String,
        /// The version that runs.
        current: String,
    },
    /// No complete answer arrived.
    #[error("Kinhin Relay did not answer: {0}")]
    Unreachable(RedactedText),
    /// The server is older than what was asked of it.
    #[error("This Kinhin Relay server doesn't support {0} yet")]
    NotOnServer(&'static str),
    /// The server refused what was asked of it.
    #[error("Kinhin Relay refused {what}: {reason}")]
    Refused {
        /// What that was.
        what: &'static str,
        /// The HTTP status.
        status: u16,
        /// What the server says.
        reason: RedactedText,
    },
    /// Its runners never take one: each job comes with the config of its runner.
    #[error("Kinhin Relay has no registration tokens")]
    NoRegistrationToken,
    /// The fleet has nowhere to run a job.
    #[error("Kinhin Relay: the fleet has no pool Relay jobs can run in")]
    NoPools,
}

impl CategorizedError for RelayError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::BadServer(_) | Self::BadMachineId(_) => ErrorCategory::Config,
            Self::SignInRefused(_)
            | Self::SignInExpired
            | Self::SignInDenied
            | Self::ClaimFailed(_)
            | Self::Revoked
            | Self::Replaced => ErrorCategory::Auth,
            Self::UnexpectedResponse(_)
            | Self::Rejected(_)
            | Self::UpdateRequired { .. }
            | Self::Unreachable(_)
            | Self::NotOnServer(_)
            | Self::Refused { .. }
            | Self::NoRegistrationToken
            | Self::NoPools => ErrorCategory::Runtime,
        }
    }

    fn access_problem(&self) -> Option<AccessProblem> {
        match self {
            Self::Unreachable(_) => Some(AccessProblem::Unreachable),
            Self::Revoked => Some(AccessProblem::TokenRefused),
            Self::NotOnServer(_) => Some(AccessProblem::NotFound),
            Self::Refused { status, .. } => match status {
                403 => Some(AccessProblem::MissingPermission),
                429 => Some(AccessProblem::RateLimited),
                500.. => Some(AccessProblem::ServerError),
                _ => None,
            },
            _ => None,
        }
    }
}

#[cfg(test)]
mod tests {
    use kinhin_testkit::control::Unmasked;

    use super::*;

    #[test]
    fn a_client_can_tell_the_problems_with_a_token_apart() {
        let refused = |status| RelayError::Refused {
            what: "sharing",
            status,
            reason: RedactedText::new("why", &Unmasked),
        };
        for (error, expected) in [
            (refused(400), None),
            (refused(403), Some(AccessProblem::MissingPermission)),
            (refused(429), Some(AccessProblem::RateLimited)),
            (refused(503), Some(AccessProblem::ServerError)),
            (RelayError::NotOnServer("sharing"), Some(AccessProblem::NotFound)),
            (RelayError::Revoked, Some(AccessProblem::TokenRefused)),
            (RelayError::NoPools, None),
        ] {
            assert_eq!(error.access_problem(), expected, "{error}");
        }
    }

    #[test]
    fn an_error_says_what_to_do_and_whose_fault_it_is() {
        for (error, part, category) in [
            (
                RelayError::BadMachineId("a/b".to_owned()),
                "'a/b' is not a Kinhin Relay machine id",
                ErrorCategory::Config,
            ),
            (
                RelayError::Revoked,
                "Sign it in again: kinhin auth relay",
                ErrorCategory::Auth,
            ),
            (
                RelayError::UpdateRequired {
                    minimum: "0.3.0".to_owned(),
                    current: "0.2.0".to_owned(),
                },
                "needs kinhin 0.3.0 or later; this is 0.2.0",
                ErrorCategory::Runtime,
            ),
        ] {
            assert!(error.to_string().contains(part), "{error}");
            assert_eq!(error.category(), category, "{error}");
        }
    }
}
