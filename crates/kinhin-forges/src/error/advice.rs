//! What the user can do about an error, for each forge.

use kinhin_domain::ForgeId;

/// The whole message for a refused token.
pub(super) fn unauthorized(forge: ForgeId) -> String {
    let problem = match forge {
        ForgeId::GitHub => {
            "the token (401): expired, revoked, or missing the required scopes. Check it with `kinhin auth status`"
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

/// What follows the reason for a refusal.
pub(super) const fn forbidden(forge: ForgeId) -> &'static str {
    match forge {
        ForgeId::GitLab => ". Creating runners needs Maintainer on a project or Owner on a group",
        ForgeId::Buildkite => ". The token must belong to a member of the organization",
        ForgeId::AzureDevOps => ". The token needs the Agent Pools (Read & manage) scope",
        ForgeId::Bitbucket => ". The token must belong to the workspace the scope names",
        ForgeId::GitHub | ForgeId::Gitea | ForgeId::Forgejo => "",
    }
}

/// What follows the path that was not found.
pub(super) const fn not_found(forge: ForgeId) -> &'static str {
    match forge {
        ForgeId::GitHub => "",
        ForgeId::GitLab => ": check the scope path and that the token can see it",
        ForgeId::Gitea | ForgeId::Forgejo => " — check the scope and that Actions are enabled on the instance",
        ForgeId::Buildkite => ": check the organization slug and that the token can see it",
        ForgeId::AzureDevOps => ": check the organization URL",
        ForgeId::Bitbucket => ": check the workspace and repository slugs",
    }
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
                "GitHub rejected the token (401): expired, revoked, or missing the required scopes. Check it with \
                 `kinhin auth status`. Fix: kinhin auth set",
                "",
                "",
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
            assert_eq!(not_found(forge), missing, "{forge:?}");
        }
    }

    #[test]
    fn a_size_is_shown_in_its_largest_unit() {
        for (bytes, shown) in [(1_023, "1023 bytes"), (17 * 1024, "17 KB"), (32 * 1024 * 1024, "32 MB")] {
            assert_eq!(size(bytes), shown);
        }
    }
}
