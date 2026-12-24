//! What can go wrong when a forge is asked something.

mod advice;

use std::error::Error as StdError;

use kinhin_domain::{AccountName, CategorizedError, ErrorCategory, ForgeId, RedactedText, Redactor, Timestamp};

use crate::json::JsonError;

pub(crate) use advice::moment;

/// Why a forge gave no usable answer. The messages are Swift's, except for a failed connection and JSON that cannot be
/// read, where Swift shows the system's text.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    /// The forge refused the token, or the token cannot be sent.
    #[error("{}", advice::unauthorized(*.forge))]
    Unauthorized {
        /// The forge.
        forge: ForgeId,
    },
    /// The token may not do this.
    #[error("{} forbidden (403): {why}{}", .forge.display_name(), advice::forbidden(*.forge))]
    Forbidden {
        /// The forge.
        forge: ForgeId,
        /// The start of its answer.
        why: RedactedText,
    },
    /// There is no such thing, or the token cannot see it.
    #[error("{} returned 404 for {what}{}", .forge.display_name(), advice::not_found(*.forge, .what))]
    NotFound {
        /// The forge.
        forge: ForgeId,
        /// The path that was asked for.
        what: String,
    },
    /// The API budget is spent, or too many requests came at once, and it takes longer than kinhin waits.
    #[error("{} rate limit exhausted; resets at {}", .forge.display_name(), advice::moment(*.reset_at))]
    RateLimited {
        /// The forge.
        forge: ForgeId,
        /// When it answers again.
        reset_at: Timestamp,
    },
    /// Any other answer that is no success.
    #[error("{} HTTP {status}: {body}", .forge.display_name())]
    Http {
        /// The forge.
        forge: ForgeId,
        /// The status code.
        status: u16,
        /// The start of the answer.
        body: RedactedText,
    },
    /// The answer is not what the API documents.
    #[error("Could not decode {} response: {what}: {source}", .forge.display_name())]
    Decoding {
        /// The forge.
        forge: ForgeId,
        /// Which answer.
        what: &'static str,
        /// Where it stops making sense.
        source: JsonError,
    },
    /// No complete answer arrived: no connection, a timeout, or one that was cut off.
    #[error("{} did not answer: {why}", .forge.display_name())]
    Network {
        /// The forge.
        forge: ForgeId,
        /// The whole chain of causes.
        why: RedactedText,
        /// The first cause.
        source: reqwest::Error,
    },
    /// The answer is larger than kinhin reads.
    #[error("the response is larger than the {} kinhin accepts", advice::size(*.limit))]
    TooLarge {
        /// The most it reads, in bytes.
        limit: usize,
    },
    /// The repository's own config file is larger than such a file may be.
    #[error("config: .kinhin config file is larger than {} KB", .limit / 1024)]
    ProjectFileTooLarge {
        /// The most it may hold, in bytes.
        limit: usize,
    },
    /// A repository name that would reshape the request; the request was not sent.
    #[error("{} HTTP 0: invalid repository {repository}", .forge.display_name())]
    InvalidRepository {
        /// The forge.
        forge: ForgeId,
        /// The name.
        repository: String,
    },
    /// A GitHub scope that would reshape the request; the request was not sent.
    #[error("GitHub HTTP 0: invalid scope spec {0} — use 'owner/name' or an org name")]
    InvalidGitHubScope(String),
    /// A workflow run was cancelled to queue it again, and never stopped.
    #[error(
        "GitHub is still cancelling workflow run {0}, so it was not re-run. Wait for it to stop, then requeue again."
    )]
    StillCancelling(i64),
    /// The token does not do all that kinhin needs. The message says what to change.
    #[error("{message}")]
    Unverified {
        /// The advice.
        message: RedactedText,
        /// What the forge answered.
        source: Box<Self>,
    },
    /// The GitHub account's `instance` is no address requests can go to.
    #[error(
        "invalid GitHub enterprise instance URL: {0}. Use the base URL (e.g. https://github.example.com or \
         https://SUB.ghe.com), not an /api path"
    )]
    InvalidGitHubInstance(RedactedText),
    /// The account's `instance` is no address requests can go to.
    #[error("invalid Gitea instance URL: {0} — use https://gitea.example.com (no /api suffix)")]
    InvalidGiteaInstance(RedactedText),
    /// The account says `forge: gitea`, but its server is Forgejo, whose waiting jobs are listed elsewhere. Swift shows an
    /// empty queue.
    #[error(
        "the server of account '{0}' is Forgejo, so kinhin does not see its waiting jobs with `forge: gitea` — set \
         `forge: forgejo` for the account, then store its token again: kinhin auth set --account {0}"
    )]
    ForgejoAsGitea(AccountName),
    /// The HTTP client could not be set up, such as when the system's certificates cannot be read.
    #[error("the HTTP client could not be set up: {0}")]
    Setup(#[source] reqwest::Error),
}

impl Error {
    pub(crate) fn network(forge: ForgeId, source: reqwest::Error, redactor: &dyn Redactor) -> Self {
        let source = source.without_url();
        Self::Network {
            forge,
            why: RedactedText::new(&causes(&source), redactor),
            source,
        }
    }
}

/// An error and all its causes. `reqwest` says only that sending failed; the reason is further down.
fn causes(error: &(dyn StdError + 'static)) -> String {
    let chain = std::iter::successors(Some(error), |error: &&dyn std::error::Error| (*error).source());
    let texts: Vec<_> = chain.map(ToString::to_string).collect();
    texts.join(": ")
}

impl CategorizedError for Error {
    /// Credential and access problems are [`ErrorCategory::Auth`]; outages, throttling and malformed answers are not the
    /// token's fault.
    fn category(&self) -> ErrorCategory {
        match self {
            Self::Unauthorized { .. }
            | Self::Forbidden { .. }
            | Self::NotFound { .. }
            | Self::InvalidGiteaInstance(_) => ErrorCategory::Auth,
            Self::Unverified { source, .. } => source.category(),
            Self::RateLimited { .. }
            | Self::Http { .. }
            | Self::Decoding { .. }
            | Self::TooLarge { .. }
            | Self::InvalidRepository { .. }
            | Self::InvalidGitHubScope(_)
            | Self::StillCancelling(_)
            // Swift's GitHub client turns a failed connection into an error of its own.
            | Self::Network { forge: ForgeId::GitHub, .. } => ErrorCategory::Runtime,
            Self::ProjectFileTooLarge { .. } | Self::ForgejoAsGitea(_) | Self::InvalidGitHubInstance(_) => {
                ErrorCategory::Config
            }
            // Swift passes the system's own errors on, which it does not sort any further.
            Self::Network { .. } | Self::Setup(_) => ErrorCategory::Other,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    struct MaskToken;

    impl Redactor for MaskToken {
        fn redact(&self, text: &str) -> String {
            text.replace("t0ken", "[REDACTED]")
        }
    }

    fn masked(text: &str) -> RedactedText {
        RedactedText::new(text, &MaskToken)
    }

    /// An error of `reqwest`, which has no constructor for one.
    fn unsendable() -> reqwest::Error {
        reqwest::Client::new().get("no address").build().unwrap_err()
    }

    // ErrorCategoryTests, for GitHub
    #[test]
    fn the_messages_only_github_has_match_swift() {
        for (error, message, category) in [
            (
                Error::RateLimited {
                    forge: ForgeId::GitHub,
                    reset_at: Timestamp::from_unix_seconds(1_798_115_445.5).unwrap(),
                },
                "GitHub rate limit exhausted; resets at 2026-12-24 12:30:45 +0000",
                ErrorCategory::Runtime,
            ),
            (
                Error::InvalidGitHubScope("a/b/c".to_owned()),
                "GitHub HTTP 0: invalid scope spec a/b/c — use 'owner/name' or an org name",
                ErrorCategory::Runtime,
            ),
            (
                Error::StillCancelling(7),
                "GitHub is still cancelling workflow run 7, so it was not re-run. Wait for it to stop, then requeue \
                 again.",
                ErrorCategory::Runtime,
            ),
            (
                Error::Unverified {
                    message: masked("PAT lacks t0ken"),
                    source: Box::new(Error::Unauthorized { forge: ForgeId::GitHub }),
                },
                "PAT lacks [REDACTED]",
                ErrorCategory::Auth,
            ),
            (
                Error::InvalidGitHubInstance(masked("https://t0ken@h")),
                "invalid GitHub enterprise instance URL: https://[REDACTED]@h. Use the base URL (e.g. \
                 https://github.example.com or https://SUB.ghe.com), not an /api path",
                ErrorCategory::Config,
            ),
        ] {
            assert_eq!(error.to_string(), message);
            assert_eq!(error.category(), category, "{message}");
        }
    }

    // ForgeTransportTests.testForgeAPIErrorMessagesCarryTheForgeNameAndItsHint
    #[test]
    fn messages_and_categories_match_swift() {
        let forge = ForgeId::Gitea;
        for (error, message, category) in [
            (
                Error::Unauthorized { forge: ForgeId::GitLab },
                "GitLab rejected the access token (401): expired, revoked, or wrong instance. Fix: kinhin auth set \
                 --account NAME with a new token",
                ErrorCategory::Auth,
            ),
            (
                Error::Forbidden {
                    forge,
                    why: masked("no t0ken"),
                },
                "Gitea forbidden (403): no [REDACTED]",
                ErrorCategory::Auth,
            ),
            (
                Error::NotFound {
                    forge: ForgeId::Forgejo,
                    what: "/x".to_owned(),
                },
                "Forgejo returned 404 for /x — check the scope and that Actions are enabled on the instance",
                ErrorCategory::Auth,
            ),
            (
                Error::Http {
                    forge,
                    status: 500,
                    body: masked("down"),
                },
                "Gitea HTTP 500: down",
                ErrorCategory::Runtime,
            ),
            (
                Error::TooLarge { limit: 32 << 20 },
                "the response is larger than the 32 MB kinhin accepts",
                ErrorCategory::Runtime,
            ),
            (
                Error::ProjectFileTooLarge { limit: 16 << 10 },
                "config: .kinhin config file is larger than 16 KB",
                ErrorCategory::Config,
            ),
            (
                Error::InvalidRepository {
                    forge,
                    repository: "a/../b".to_owned(),
                },
                "Gitea HTTP 0: invalid repository a/../b",
                ErrorCategory::Runtime,
            ),
            (
                Error::InvalidGiteaInstance(masked("https://t0ken@h")),
                "invalid Gitea instance URL: https://[REDACTED]@h — use https://gitea.example.com (no /api suffix)",
                ErrorCategory::Auth,
            ),
            (
                Error::ForgejoAsGitea(AccountName::new("work").unwrap()),
                "the server of account 'work' is Forgejo, so kinhin does not see its waiting jobs with `forge: gitea` \
                 — set `forge: forgejo` for the account, then store its token again: kinhin auth set --account work",
                ErrorCategory::Config,
            ),
            (
                Error::Setup(unsendable()),
                "the HTTP client could not be set up: builder error",
                ErrorCategory::Other,
            ),
        ] {
            assert_eq!(error.to_string(), message);
            assert_eq!(error.category(), category, "{message}");
        }
    }

    #[test]
    fn a_network_error_names_every_cause_and_keeps_the_first() {
        let error = Error::network(ForgeId::Gitea, unsendable(), &MaskToken);
        assert_eq!(
            error.to_string(),
            "Gitea did not answer: builder error: relative URL without a base"
        );
        assert_eq!(error.category(), ErrorCategory::Other);
        assert!(error.source().is_some_and(<dyn StdError>::is::<reqwest::Error>));
        let github = Error::network(ForgeId::GitHub, unsendable(), &MaskToken);
        assert_eq!(github.category(), ErrorCategory::Runtime);
    }
}
