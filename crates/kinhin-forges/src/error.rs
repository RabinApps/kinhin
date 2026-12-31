//! What can go wrong when a forge is asked something.

mod access;
mod advice;

use std::error::Error as StdError;

use kinhin_domain::{
    AccessProblem, AccountName, CategorizedError, ErrorCategory, ForgeId, RedactedText, Redactor, Timestamp,
};

use crate::github::ScaleSetError;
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
    #[error("{} HTTP 0: invalid {} {repository}", .forge.display_name(), repository_word(*.forge))]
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
    /// The account's `instance` is no address requests can go to.
    #[error("invalid GitLab instance URL: {0}. Use https://gitlab.example.com (no /api suffix)")]
    InvalidGitLabInstance(RedactedText),
    /// The GitLab token cannot do all that kinhin needs.
    #[error(
        "the GitLab token is missing scopes: {}. It needs create_runner, manage_runner and read_api",
        .0.join(", ")
    )]
    InsufficientGitLabScopes(Vec<&'static str>),
    /// The GitLab release cannot create runners.
    #[error("GitLab {0} is too old: kinhin needs GitLab 16.0 or later (the runner creation API)")]
    UnsupportedGitLab(String),
    /// The answer can be read, but holds something that is not used as it is.
    #[error("Could not decode {} response: {what}", .forge.display_name())]
    UnusableAnswer {
        /// The forge.
        forge: ForgeId,
        /// What is wrong with it.
        what: &'static str,
    },
    /// The Buildkite account names no organization and cluster.
    #[error("invalid Buildkite scope '{0}': use 'org-slug/cluster' (the cluster's name or id)")]
    InvalidBuildkiteScope(String),
    /// The Buildkite organization has no such cluster.
    #[error("no cluster '{cluster}' in the Buildkite organization '{organization}'")]
    UnknownBuildkiteCluster {
        /// The organization.
        organization: String,
        /// The name or id the account has.
        cluster: String,
    },
    /// The Buildkite token cannot do all that kinhin needs.
    #[error(
        "the Buildkite token is missing scopes: {}. It needs read_agents, write_agents, read_builds, read_clusters, \
         write_clusters",
        .0.join(", ")
    )]
    InsufficientBuildkiteScopes(Vec<&'static str>),
    /// The agents would join a queue that the Buildkite cluster does not have.
    #[error(
        "the Buildkite cluster '{cluster}' has no queue '{queue}' ({}); set the account's labels to `queue=<key>` of an \
         existing queue",
        advice::queues(.available)
    )]
    UnknownBuildkiteQueue {
        /// The name of the cluster.
        cluster: String,
        /// The queue the labels name.
        queue: String,
        /// The queues it has.
        available: Vec<String>,
    },
    /// The next page of a list is not on the API of the forge, and the token would go there.
    #[error(
        "{} returned a pagination link outside its API ({link}); refusing to send the token there",
        .forge.display_name()
    )]
    UntrustedLink {
        /// The forge.
        forge: ForgeId,
        /// Where it leads.
        link: RedactedText,
    },
    /// The Bitbucket account names no workspace or repository.
    #[error("invalid Bitbucket scope '{0}': use '<workspace>' or '<workspace>/<repo-slug>'")]
    InvalidBitbucketScope(String),
    /// Bitbucket has no such workspace or repository, or does not show it to the token.
    #[error("no Bitbucket workspace or repository '{0}': check the slugs and that the token can see them")]
    UnknownBitbucketScope(String),
    /// Bitbucket made a runner and did not show the secret it starts with.
    #[error(
        "Bitbucket created runner '{0}' but did not return its OAuth client secret: the secret is shown only once, so \
         kinhin deleted the runner again and will create a new one on the next attempt"
    )]
    MissingBitbucketSecret(String),
    /// The account's `instance` is no address requests can go to.
    #[error(
        "invalid Azure DevOps organization URL: {0}. Use https://dev.azure.com/ORG (or your server's collection URL)"
    )]
    InvalidAzureInstance(RedactedText),
    /// The Azure DevOps organization has no such pool.
    #[error("no agent pool '{0}' in this organization (create it under Organization settings → Agent pools)")]
    UnknownAzurePool(String),
    /// The token sees the Azure DevOps pool and cannot add or remove its agents.
    #[error(
        "the token cannot manage the agent pool '{0}': it needs the Agent Pools (Read & manage) scope and the \
         Administrator role on the pool"
    )]
    UnmanageableAzurePool(String),
    /// The account says `forge: gitea`, but its server is Forgejo, whose waiting jobs are listed elsewhere. Swift shows an
    /// empty queue.
    #[error(
        "the server of account '{0}' is Forgejo, so kinhin does not see its waiting jobs with `forge: gitea` — set \
         `forge: forgejo` for the account, then store its token again: kinhin auth set --account {0}"
    )]
    ForgejoAsGitea(AccountName),
    /// A GitHub scale set does not work.
    #[error(transparent)]
    ScaleSet(#[from] ScaleSetError),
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
pub(crate) fn causes(error: &(dyn StdError + 'static)) -> String {
    let chain = std::iter::successors(Some(error), |error: &&dyn std::error::Error| (*error).source());
    let texts: Vec<_> = chain.map(ToString::to_string).collect();
    texts.join(": ")
}

/// What a forge calls a repository.
fn repository_word(forge: ForgeId) -> &'static str {
    if forge == ForgeId::GitLab {
        "project"
    } else {
        "repository"
    }
}

impl CategorizedError for Error {
    /// Credential and access problems are [`ErrorCategory::Auth`]; outages, throttling and malformed answers are not the
    /// token's fault.
    fn category(&self) -> ErrorCategory {
        match self {
            Self::Unauthorized { .. }
            | Self::Forbidden { .. }
            | Self::NotFound { .. }
            | Self::InvalidGiteaInstance(_)
            | Self::InvalidGitLabInstance(_)
            | Self::InsufficientGitLabScopes(_)
            | Self::UnsupportedGitLab(_)
            | Self::InvalidBuildkiteScope(_)
            | Self::UnknownBuildkiteCluster { .. }
            | Self::InsufficientBuildkiteScopes(_)
            | Self::UnknownBuildkiteQueue { .. }
            | Self::UntrustedLink { .. }
            | Self::InvalidBitbucketScope(_)
            | Self::UnknownBitbucketScope(_)
            | Self::MissingBitbucketSecret(_)
            | Self::InvalidAzureInstance(_)
            | Self::UnknownAzurePool(_)
            | Self::UnmanageableAzurePool(_) => ErrorCategory::Auth,
            Self::Unverified { source, .. } => source.category(),
            Self::RateLimited { .. }
            | Self::Http { .. }
            | Self::Decoding { .. }
            | Self::UnusableAnswer { .. }
            | Self::TooLarge { .. }
            | Self::InvalidRepository { .. }
            | Self::InvalidGitHubScope(_)
            | Self::StillCancelling(_)
            // Whatever is behind it, the token was good when the account was attached.
            | Self::ScaleSet(_)
            // Swift's GitHub client turns a failed connection into an error of its own.
            | Self::Network { forge: ForgeId::GitHub, .. } => ErrorCategory::Runtime,
            Self::ProjectFileTooLarge { .. } | Self::ForgejoAsGitea(_) | Self::InvalidGitHubInstance(_) => {
                ErrorCategory::Config
            }
            // Swift passes the system's own errors on, which it does not sort any further.
            Self::Network { .. } | Self::Setup(_) => ErrorCategory::Other,
        }
    }

    fn access_problem(&self) -> Option<AccessProblem> {
        access::problem(self)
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
                Error::InvalidGitLabInstance(masked("https://t0ken@h")),
                "invalid GitLab instance URL: https://[REDACTED]@h. Use https://gitlab.example.com (no /api suffix)",
                ErrorCategory::Auth,
            ),
            (
                Error::InsufficientGitLabScopes(vec!["create_runner", "read_api"]),
                "the GitLab token is missing scopes: create_runner, read_api. It needs create_runner, manage_runner \
                 and read_api",
                ErrorCategory::Auth,
            ),
            (
                Error::UnsupportedGitLab("15.11.2".to_owned()),
                "GitLab 15.11.2 is too old: kinhin needs GitLab 16.0 or later (the runner creation API)",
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

    // BuildkiteError, and ErrorCategoryTests for it
    #[test]
    fn the_messages_only_buildkite_has_match_swift() {
        let unknown_queue = |available: &[&str]| Error::UnknownBuildkiteQueue {
            cluster: "Mac Fleet".to_owned(),
            queue: "macs".to_owned(),
            available: available.iter().map(|queue| (*queue).to_owned()).collect(),
        };
        for (error, message, category) in [
            (
                Error::UnusableAnswer {
                    forge: ForgeId::Buildkite,
                    what: "a name in the answer is not usable in an address",
                },
                "Could not decode Buildkite response: a name in the answer is not usable in an address",
                ErrorCategory::Runtime,
            ),
            (
                Error::InvalidBuildkiteScope("acme".to_owned()),
                "invalid Buildkite scope 'acme': use 'org-slug/cluster' (the cluster's name or id)",
                ErrorCategory::Auth,
            ),
            (
                Error::UnknownBuildkiteCluster {
                    organization: "acme".to_owned(),
                    cluster: "Mac Fleet".to_owned(),
                },
                "no cluster 'Mac Fleet' in the Buildkite organization 'acme'",
                ErrorCategory::Auth,
            ),
            (
                Error::InsufficientBuildkiteScopes(vec!["read_builds", "write_clusters"]),
                "the Buildkite token is missing scopes: read_builds, write_clusters. It needs read_agents, \
                 write_agents, read_builds, read_clusters, write_clusters",
                ErrorCategory::Auth,
            ),
            (
                unknown_queue(&["kinhin", "linux"]),
                "the Buildkite cluster 'Mac Fleet' has no queue 'macs' (it has: kinhin, linux); set the account's \
                 labels to `queue=<key>` of an existing queue",
                ErrorCategory::Auth,
            ),
            (
                unknown_queue(&[]),
                "the Buildkite cluster 'Mac Fleet' has no queue 'macs' (it has none); set the account's labels to \
                 `queue=<key>` of an existing queue",
                ErrorCategory::Auth,
            ),
            (
                Error::UntrustedLink {
                    forge: ForgeId::Buildkite,
                    link: masked("https://t0ken.example.com"),
                },
                "Buildkite returned a pagination link outside its API (https://[REDACTED].example.com); refusing to \
                 send the token there",
                ErrorCategory::Auth,
            ),
        ] {
            assert_eq!(error.to_string(), message);
            assert_eq!(error.category(), category, "{message}");
        }
    }

    // AzureDevOpsError, and ErrorCategoryTests for it
    #[test]
    fn the_messages_only_azure_devops_has_match_swift() {
        for (error, message) in [
            (
                Error::InvalidAzureInstance(masked("https://t0ken@h")),
                "invalid Azure DevOps organization URL: https://[REDACTED]@h. Use https://dev.azure.com/ORG (or your \
                 server's collection URL)",
            ),
            (
                Error::UnknownAzurePool("Mac Fleet".to_owned()),
                "no agent pool 'Mac Fleet' in this organization (create it under Organization settings → Agent pools)",
            ),
            (
                Error::UnmanageableAzurePool("Mac Fleet".to_owned()),
                "the token cannot manage the agent pool 'Mac Fleet': it needs the Agent Pools (Read & manage) scope \
                 and the Administrator role on the pool",
            ),
        ] {
            assert_eq!(error.to_string(), message);
            assert_eq!(error.category(), ErrorCategory::Auth, "{message}");
        }
    }

    // BitbucketError, and ErrorCategoryTests for it
    #[test]
    fn the_messages_only_bitbucket_has_match_swift() {
        for (error, message) in [
            (
                Error::InvalidBitbucketScope("a/b/c".to_owned()),
                "invalid Bitbucket scope 'a/b/c': use '<workspace>' or '<workspace>/<repo-slug>'",
            ),
            (
                Error::UnknownBitbucketScope("workspace acme".to_owned()),
                "no Bitbucket workspace or repository 'workspace acme': check the slugs and that the token can see them",
            ),
            (
                Error::MissingBitbucketSecret("kinhin-1".to_owned()),
                "Bitbucket created runner 'kinhin-1' but did not return its OAuth client secret: the secret is shown \
                 only once, so kinhin deleted the runner again and will create a new one on the next attempt",
            ),
        ] {
            assert_eq!(error.to_string(), message);
            assert_eq!(error.category(), ErrorCategory::Auth, "{message}");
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
