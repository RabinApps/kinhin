//! What a token has to be allowed to do, for whoever makes one. `TokenRequirements.swift`.

use kinhin_domain::ForgeId;

/// One way to make a token.
struct Way {
    kind: String,
    /// Where to make it.
    url: String,
    permissions: Vec<String>,
}

const METADATA: &str = "Repository permissions → Metadata: Read-only (added automatically)";
/// GitHub documents no such endpoint, so kinhin asks each repository.
const RUNS_NOTE: &str = "Fine-grained and classic tokens cannot read organization-wide runs at once (GitHub documents no \
                         org-level runs endpoint) — kinhin reads each repository's runs separately.";

/// The permissions that a token of `forge` needs for `scope`, and where to make one. An empty scope is one that nobody
/// knows yet. `instance` is the address of the server, if it is not the hosted one.
pub(crate) fn requirements(forge: ForgeId, scope: &str, instance: Option<&str>) -> String {
    let scope = scope.trim();
    let base = instance.unwrap_or_default().trim().trim_end_matches('/');
    let (title, ways, note) = match forge {
        ForgeId::GitHub => github(scope, or(base, "https://github.com")),
        ForgeId::Gitea | ForgeId::Forgejo => gitea(scope, or(base, &format!("<your-{}>", forge.as_str()))),
        ForgeId::GitLab => gitlab(scope, or(base, "https://gitlab.com")),
        ForgeId::Buildkite => buildkite(scope),
        ForgeId::AzureDevOps => azure_devops(scope, or(base, "https://dev.azure.com/<org>")),
        ForgeId::Bitbucket => bitbucket(scope),
        ForgeId::KinhinRelay => kinhin_relay(or(base, "https://relay.kinhin.dev")),
    };
    let mut lines = vec![format!("{} token permissions{title}:", forge.display_name())];
    for way in ways {
        lines.push(format!("  {}  ({})", way.kind, way.url));
        lines.extend(way.permissions.iter().map(|permission| format!("    • {permission}")));
    }
    if !note.is_empty() {
        lines.push(format!("  {note}"));
    }
    lines.join("\n")
}

/// What follows the name of the forge in the title, the ways to make a token, and what a permission cannot say.
type Needs = (String, Vec<Way>, String);

fn or<'a>(text: &'a str, usual: &'a str) -> &'a str {
    if text.is_empty() { usual } else { text }
}

fn texts(texts: &[&str]) -> Vec<String> {
    texts.iter().map(|text| (*text).to_owned()).collect()
}

/// ` for repository 'a/b'`, or nothing while the scope is not known.
fn for_scope(scope: &str) -> String {
    match (scope.is_empty(), scope.contains('/')) {
        (true, _) => String::new(),
        (false, true) => format!(" for repository '{scope}'"),
        (false, false) => format!(" for organization '{scope}'"),
    }
}

/// Nobody makes this token by hand.
fn kinhin_relay(web: &str) -> Needs {
    let way = Way {
        kind: "Machine token (from signing in)".to_owned(),
        url: web.to_owned(),
        permissions: texts(&["Run: kinhin auth relay  (signs this machine in and saves its machine token)"]),
    };
    let note = "Kinhin Relay issues the token when this machine is approved, and replaces it now and then.";
    (String::new(), vec![way], note.to_owned())
}

fn github(scope: &str, web: &str) -> Needs {
    let ways = |is_repository: bool, suffix: &str| {
        let (fine_grained, classic) = if is_repository {
            let only = format!("Repository access: only '{}'", or(scope, "owner/name"));
            let permissions = [
                &only,
                "Repository permissions → Administration: Read and write (register and remove runners)",
                "Repository permissions → Actions: Read-only (see queued and running jobs)",
                METADATA,
            ];
            (texts(&permissions), "Scope: repo")
        } else {
            let owner = format!("Resource owner: the organization '{}'", or(scope, "your-org"));
            let permissions = [
                &owner,
                "Repository access: All repositories",
                "Organization permissions → Self-hosted runners: Read and write (register and remove runners; the only \
                 fine-grained permission org endpoints accept)",
                "Repository permissions → Actions: Read-only (see queued and running jobs — the only fine-grained runs \
                 access; GitHub has no organization-level runs permission for tokens)",
                METADATA,
            ];
            let classic = "Scopes: admin:org, repo — repo covers runners and jobs for every repository; admin:org manages runners";
            (texts(&permissions), classic)
        };
        [
            Way {
                kind: format!("Fine-grained token{suffix}"),
                url: format!("{web}/settings/personal-access-tokens/new"),
                permissions: fine_grained,
            },
            Way {
                kind: format!("Classic token{suffix}"),
                url: format!("{web}/settings/tokens/new"),
                permissions: texts(&[classic]),
            },
        ]
    };
    let is_repository = scope.contains('/');
    let ways = if scope.is_empty() {
        let organization = ways(false, ", whole organization");
        ways(true, ", one repository").into_iter().chain(organization).collect()
    } else {
        ways(is_repository, "").into()
    };
    let note = if is_repository { "" } else { RUNS_NOTE };
    (for_scope(scope), ways, note.to_owned())
}

fn gitea(scope: &str, base: &str) -> Needs {
    let is_repository = scope.contains('/');
    let repository = "Scope: write:repository (register and remove runners, read queued jobs, list repositories)";
    let organization = [
        "Scope: write:organization (register and remove the organization's runners)",
        "Scope: read:repository (list repositories, read queued jobs)",
    ];
    let permissions = match (scope.is_empty(), is_repository) {
        (true, _) => {
            let organization = organization.map(|scope| format!("Organization scope only — {scope}"));
            [repository.to_owned()].into_iter().chain(organization).collect()
        }
        (false, true) => texts(&[repository]),
        (false, false) => texts(&organization),
    };
    let owned = if is_repository || scope.is_empty() {
        "repository"
    } else {
        "organization"
    };
    let way = Way {
        kind: "Access token".to_owned(),
        url: format!("{base}/user/settings/applications"),
        permissions,
    };
    let note = format!("The token's user must own the {owned} (or be an administrator); scopes alone aren't enough.");
    (for_scope(scope), vec![way], note)
}

/// ` for `, `kind` and `'x'`, or nothing while the scope is not known.
fn for_name(kind: &str, name: &str) -> String {
    if name.is_empty() {
        String::new()
    } else {
        format!(" for {kind}'{name}'")
    }
}

/// The path does not tell whether the scope is a project or a group.
fn gitlab(scope: &str, base: &str) -> Needs {
    let scopes = "Scopes: create_runner, manage_runner, read_api (or api)";
    let ways = vec![
        Way {
            kind: "Personal access token".to_owned(),
            url: format!("{base}/-/user_settings/personal_access_tokens"),
            permissions: texts(&[scopes]),
        },
        Way {
            kind: "Project or group access token".to_owned(),
            url: format!("{base}/{}/-/settings/access_tokens", or(scope, "<group-or-project>")),
            permissions: texts(&[scopes, "Role: Maintainer (project) or Owner (group)"]),
        },
    ];
    let note = "Creating runners needs Maintainer on a project or Owner on a group, and GitLab 16.0 or later.";
    (for_name("", scope), ways, note.to_owned())
}

fn buildkite(scope: &str) -> Needs {
    let organization = scope.split('/').next().unwrap_or_default();
    let access = or(organization, "the organization to serve");
    let way = Way {
        kind: "API access token".to_owned(),
        url: "https://buildkite.com/user/api-access-tokens".to_owned(),
        permissions: vec![
            format!("Organization access: {access}"),
            "REST API scopes: read_agents, write_agents, read_builds, read_clusters, write_clusters".to_owned(),
        ],
    };
    let note =
        "kinhin creates a cluster agent token (\"kinhin: <account>\") for its agents and replaces it on each start.";
    (for_name("", organization), vec![way], note.to_owned())
}

fn azure_devops(pool: &str, base: &str) -> Needs {
    let way = Way {
        kind: "Personal access token".to_owned(),
        url: format!("{base}/_usersSettings/tokens"),
        permissions: texts(&[
            "Scope: Agent Pools (Read & manage) — nothing else",
            "Role: Administrator on the agent pool",
        ]),
    };
    let note = "Agents register with this token, so it is copied into every runner instance: use a dedicated token with \
                only this scope.";
    (for_name("agent pool ", pool), vec![way], note.to_owned())
}

fn bitbucket(scope: &str) -> Needs {
    let is_repository = scope.contains('/');
    let place = or(scope, "<workspace>");
    let way = if is_repository {
        Way {
            kind: "Repository access token".to_owned(),
            url: format!("https://bitbucket.org/{place}/settings/access_tokens"),
            permissions: texts(&["Scopes: runner:write, runner:read, pipeline:read (repository tokens)"]),
        }
    } else {
        Way {
            kind: "Workspace access token".to_owned(),
            url: format!("https://bitbucket.org/{place}/settings/access-tokens"),
            permissions: texts(&["Scopes: runner (or runner:write + runner:read), pipeline (or pipeline:read)"]),
        }
    };
    let note = "App passwords do not cover runners — use a workspace or repository access token. kinhin creates one \
                runner per instance and captures its OAuth secret at creation.";
    (for_name("", scope), vec![way], note.to_owned())
}

#[cfg(test)]
mod tests;
