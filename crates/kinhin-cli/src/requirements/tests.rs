//! `TokenRequirementsTests`. The whole texts are those of Swift.

use super::*;

const REPOSITORY: &str = "GitHub token permissions for repository 'acme/api':
  Fine-grained token  (https://github.com/settings/personal-access-tokens/new)
    • Repository access: only 'acme/api'
    • Repository permissions → Administration: Read and write (register and remove runners)
    • Repository permissions → Actions: Read-only (see queued and running jobs)
    • Repository permissions → Metadata: Read-only (added automatically)
  Classic token  (https://github.com/settings/tokens/new)
    • Scope: repo";

#[test]
fn a_github_token_is_for_a_repository_or_an_organization() {
    assert_eq!(requirements(ForgeId::GitHub, " acme/api ", None), REPOSITORY);

    let text = requirements(ForgeId::GitHub, "acme", Some("https://ghe.example.com/"));
    for part in [
        "GitHub token permissions for organization 'acme':\n",
        "Fine-grained token  (https://ghe.example.com/settings/personal-access-tokens/new)",
        "Resource owner: the organization 'acme'",
        "Self-hosted runners: Read and write",
        "no organization-level runs permission",
        "Scopes: admin:org, repo",
        "\n  Fine-grained and classic tokens cannot read organization-wide runs at once",
    ] {
        assert!(text.contains(part), "{part}: {text}");
    }
    assert!(!text.contains("Administration"), "{text}");

    // While nobody knows the scope there are both.
    let text = requirements(ForgeId::GitHub, "", None);
    assert!(text.starts_with("GitHub token permissions:\n"), "{text}");
    for part in [
        "Fine-grained token, one repository  (",
        "only 'owner/name'",
        "Classic token, whole organization  (",
        "organization 'your-org'",
    ] {
        assert!(text.contains(part), "{part}: {text}");
    }
}

#[test]
fn a_gitea_token_follows_the_scope() {
    let text = requirements(ForgeId::Gitea, "team/repo", Some("https://git.example.com/"));
    let expected = "Gitea token permissions for repository 'team/repo':
  Access token  (https://git.example.com/user/settings/applications)
    • Scope: write:repository (register and remove runners, read queued jobs, list repositories)
  The token's user must own the repository (or be an administrator); scopes alone aren't enough.";
    assert_eq!(text, expected);
    let text = requirements(ForgeId::Forgejo, "team", None);
    for part in [
        "Forgejo token permissions for organization 'team':",
        "(<your-forgejo>/user/settings/applications)",
        "write:organization",
        "read:repository",
        "must own the organization",
    ] {
        assert!(text.contains(part), "{part}: {text}");
    }
    let text = requirements(ForgeId::Gitea, "", None);
    assert!(
        text.contains("    • Organization scope only — Scope: write:organization"),
        "{text}"
    );
}

#[test]
fn every_other_forge_says_what_it_needs() {
    for (forge, scope, instance, parts) in [
        (
            ForgeId::GitLab,
            "group/project",
            Some("https://gitlab.example.com"),
            [
                "GitLab token permissions for 'group/project':",
                "https://gitlab.example.com/group/project/-/settings/access_tokens",
            ],
        ),
        (
            ForgeId::GitLab,
            "",
            None,
            ["GitLab token permissions:", "https://gitlab.com/<group-or-project>/-/"],
        ),
        (
            ForgeId::Buildkite,
            "acme/default",
            None,
            ["Buildkite token permissions for 'acme':", "Organization access: acme"],
        ),
        (
            ForgeId::Buildkite,
            "",
            None,
            ["Buildkite token permissions:", "the organization to serve"],
        ),
        (
            ForgeId::AzureDevOps,
            "Default",
            Some("https://dev.azure.com/acme"),
            [
                "Azure DevOps token permissions for agent pool 'Default':",
                "(https://dev.azure.com/acme/_usersSettings/tokens)",
            ],
        ),
        (
            ForgeId::AzureDevOps,
            "",
            None,
            [
                "Azure DevOps token permissions:",
                "(https://dev.azure.com/<org>/_usersSettings/tokens)",
            ],
        ),
        (
            ForgeId::KinhinRelay,
            "m-1",
            None,
            [
                "Machine token (from signing in)  (https://relay.kinhin.dev)",
                "Run: kinhin auth relay",
            ],
        ),
        (
            ForgeId::Bitbucket,
            "acme/api",
            None,
            [
                "Repository access token  (https://bitbucket.org/acme/api/settings/access_tokens)",
                "runner:write",
            ],
        ),
        (
            ForgeId::Bitbucket,
            "",
            None,
            [
                "Workspace access token  (https://bitbucket.org/<workspace>/settings/access-tokens)",
                "pipeline",
            ],
        ),
    ] {
        let text = requirements(forge, scope, instance);
        for part in parts {
            assert!(text.contains(part), "{part}: {text}");
        }
    }
}
