//! What the user can do about an error, for each forge.

use kinhin_domain::{ForgeId, Timestamp};

/// The whole message for a refused token.
pub(super) fn unauthorized(forge: ForgeId) -> String {
    let problem = match forge {
        // Nobody can type its token.
        ForgeId::KinhinRelay => {
            return "Kinhin Relay rejected the machine's token (401): the machine was removed or its token revoked. \
                    Sign this machine in again: kinhin auth relay"
                .to_owned();
        }
        ForgeId::GitHub => {
            "the token (401). Check it with `kinhin auth status` — it may be expired or lack the required scopes"
        }
        ForgeId::GitLab | ForgeId::Gitea | ForgeId::Forgejo => {
            "the access token (401): expired, revoked, or wrong instance"
        }
        ForgeId::Buildkite => "the API access token (401): expired, revoked, or mistyped",
        ForgeId::AzureDevOps => "the personal access token (401): expired, revoked, or for another organization",
        ForgeId::Bitbucket => "the access token (401): expired, revoked, or mistyped",
    };
    // Only GitHub has a primary token that needs no account name.
    let account = if forge == ForgeId::GitHub {
        ""
    } else {
        " --account NAME"
    };
    let name = forge.display_name();
    format!("{name} rejected {problem}. Fix: kinhin auth set{account} with a new token")
}

/// Which queues a cluster has.
pub(super) fn queues(available: &[String]) -> String {
    if available.is_empty() {
        "it has none".to_owned()
    } else {
        format!("it has: {}", available.join(", "))
    }
}

/// What follows the reason for a refusal.
pub(super) const fn forbidden(forge: ForgeId) -> &'static str {
    match forge {
        ForgeId::GitLab => ". Creating runners needs Maintainer on a project or Owner on a group",
        ForgeId::Buildkite => ". The token must belong to a member of the organization",
        ForgeId::AzureDevOps => ". The token needs the Agent Pools (Read & manage) scope",
        ForgeId::Bitbucket => ". The token must belong to the workspace the scope names",
        ForgeId::KinhinRelay => ". Only the machine's owner can change it",
        ForgeId::GitHub | ForgeId::Gitea | ForgeId::Forgejo => "",
    }
}

/// What follows `path`, which was not found.
pub(super) fn not_found(forge: ForgeId, path: &str) -> &'static str {
    match forge {
        // The client makes this path up when no repository of an organization shows its runs.
        ForgeId::GitHub if path.ends_with("/*/actions/runs") => {
            ": the token cannot read workflow runs in any repository of the scope. Fine-grained tokens need Repository \
             permissions → Actions: Read-only; a classic token with the repo scope always works."
        }
        ForgeId::GitHub => ". Does the repo exist and does the token have access to it?",
        ForgeId::GitLab => ": check the scope path and that the token can see it",
        ForgeId::Gitea | ForgeId::Forgejo => " — check the scope and that Actions are enabled on the instance",
        ForgeId::Buildkite => ": check the organization slug and that the token can see it",
        ForgeId::AzureDevOps => ": check the organization URL",
        ForgeId::Bitbucket => ": check the workspace and repository slugs",
        ForgeId::KinhinRelay => ": the server may be older than this kinhin",
    }
}

/// A date as Swift prints it, `2026-12-24 12:30:45 +0000`.
pub(crate) fn moment(date: Timestamp) -> String {
    date.to_iso8601().replace('T', " ").replace('Z', " +0000")
}

/// `bytes` in the largest unit that has at least one.
pub(super) fn size(bytes: usize) -> String {
    match (bytes >> 20, bytes >> 10) {
        (0, 0) => format!("{bytes} bytes"),
        (0, kilobytes) => format!("{kilobytes} KB"),
        (megabytes, _) => format!("{megabytes} MB"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // ForgeAPIError.unauthorizedMessage, forbiddenMessage and notFoundMessage
    #[test]
    fn every_forge_has_its_advice() {
        let token = " with a new token";
        for (forge, refused, hint, missing) in [
            (
                ForgeId::GitHub,
                "GitHub rejected the token (401). Check it with `kinhin auth status` — it may be expired or lack the \
                 required scopes. Fix: kinhin auth set",
                "",
                ". Does the repo exist and does the token have access to it?",
            ),
            (
                ForgeId::GitLab,
                "GitLab rejected the access token (401): expired, revoked, or wrong instance. Fix: kinhin auth set \
                 --account NAME",
                ". Creating runners needs Maintainer on a project or Owner on a group",
                ": check the scope path and that the token can see it",
            ),
            (
                ForgeId::Gitea,
                "Gitea rejected the access token (401): expired, revoked, or wrong instance. Fix: kinhin auth set \
                 --account NAME",
                "",
                " — check the scope and that Actions are enabled on the instance",
            ),
            (
                ForgeId::Forgejo,
                "Forgejo rejected the access token (401): expired, revoked, or wrong instance. Fix: kinhin auth set \
                 --account NAME",
                "",
                " — check the scope and that Actions are enabled on the instance",
            ),
            (
                ForgeId::Buildkite,
                "Buildkite rejected the API access token (401): expired, revoked, or mistyped. Fix: kinhin auth set \
                 --account NAME",
                ". The token must belong to a member of the organization",
                ": check the organization slug and that the token can see it",
            ),
            (
                ForgeId::AzureDevOps,
                "Azure DevOps rejected the personal access token (401): expired, revoked, or for another \
                 organization. Fix: kinhin auth set --account NAME",
                ". The token needs the Agent Pools (Read & manage) scope",
                ": check the organization URL",
            ),
            (
                ForgeId::Bitbucket,
                "Bitbucket rejected the access token (401): expired, revoked, or mistyped. Fix: kinhin auth set \
                 --account NAME",
                ". The token must belong to the workspace the scope names",
                ": check the workspace and repository slugs",
            ),
        ] {
            assert_eq!(unauthorized(forge), format!("{refused}{token}"));
            assert_eq!(forbidden(forge), hint, "{forge:?}");
            assert_eq!(not_found(forge, "/x"), missing, "{forge:?}");
        }
        // Nobody can type a token of Relay.
        let relay = ForgeId::KinhinRelay;
        assert!(unauthorized(relay).ends_with("Sign this machine in again: kinhin auth relay"));
        assert_eq!(forbidden(relay), ". Only the machine's owner can change it");
        assert_eq!(not_found(relay, "/x"), ": the server may be older than this kinhin");
        // GitHubClientTests.testOrgRunsFallbackFailsWhenNoRepositoryIsReadable, the message
        let runs = not_found(ForgeId::GitHub, "/repos/acme/*/actions/runs");
        assert!(runs.contains("Actions: Read-only"), "{runs}");
    }

    #[test]
    fn a_size_is_shown_in_its_largest_unit() {
        for (bytes, shown) in [(1_023, "1023 bytes"), (17 * 1024, "17 KB"), (32 * 1024 * 1024, "32 MB")] {
            assert_eq!(size(bytes), shown);
        }
    }
}
