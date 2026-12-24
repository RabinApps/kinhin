//! Whether a token does what kinhin needs, and what to change when it does not. Ported from `OrgPermissions.swift` and
//! the part of `TokenRequirements.swift` for GitHub.

use kinhin_domain::AccountName;

use super::GitHubCredentials;
use crate::Error;
use crate::error::moment;

/// What to say about a token that did not get a registration token.
pub(super) fn cannot_register(credentials: &GitHubCredentials, account: &AccountName, error: &Error) -> String {
    let scope = credentials.scope();
    let lacks_permission = || {
        let needed = requirements(credentials);
        format!("PAT lacks runner-management permission for '{scope}'.\n{needed}")
    };
    match error {
        Error::Forbidden { .. } => lacks_permission(),
        Error::Unauthorized { .. } => {
            format!("PAT was rejected (401) — expired or revoked. Fix: kinhin auth set --account {account}")
        }
        // For an organization GitHub hides what a token may not do.
        Error::NotFound { .. } if credentials.repository().is_none() => lacks_permission(),
        Error::NotFound { .. } => format!(
            "PAT can't reach '{scope}' — check the repo name and that the token has access to it \
             ({}/settings/tokens)",
            credentials.web()
        ),
        Error::RateLimited { reset_at, .. } => {
            let reset_at = moment(*reset_at);
            format!("GitHub rate limit exhausted; verify later (resets at {reset_at})")
        }
        _ => format!("could not verify permission: {error}"),
    }
}

/// What to say about a token that can register runners but did not get the jobs.
pub(super) fn cannot_see_jobs(credentials: &GitHubCredentials, error: &Error) -> String {
    let scope = credentials.scope();
    let kind = kind(credentials);
    let managed = format!("PAT can manage runners for {kind} '{scope}'");
    if let Error::NotFound { what, .. } = error {
        let needed = requirements(credentials);
        format!("{managed}, but the token cannot see queued/running jobs (404 on {what}).\n{needed}")
    } else {
        format!("{managed}, but queue visibility could not be verified: {error}")
    }
}

fn kind(credentials: &GitHubCredentials) -> &'static str {
    if credentials.repository().is_some() {
        "repository"
    } else {
        "organization"
    }
}

/// The permissions kinhin needs, for each kind of token.
fn requirements(credentials: &GitHubCredentials) -> String {
    let (scope, kind, web) = (credentials.scope(), kind(credentials), credentials.web());
    let (fine_grained, classic, note) = if credentials.repository().is_some() {
        (
            format!(
                "    • Repository access: only '{scope}'\n    \
                 • Repository permissions → Administration: Read and write (register and remove runners)\n    \
                 • Repository permissions → Actions: Read-only (see queued and running jobs)"
            ),
            "Scope: repo",
            "",
        )
    } else {
        (
            format!(
                "    • Resource owner: the organization '{scope}'\n    \
                 • Repository access: All repositories\n    \
                 • Organization permissions → Self-hosted runners: Read and write (register and remove runners; the \
                 only fine-grained permission org endpoints accept)\n    \
                 • Repository permissions → Actions: Read-only (see queued and running jobs — the only fine-grained \
                 runs access; GitHub has no organization-level runs permission for tokens)"
            ),
            "Scopes: admin:org, repo — repo covers runners and jobs for every repository; admin:org manages runners",
            "\n  Fine-grained and classic tokens cannot read organization-wide runs at once (GitHub documents no \
             org-level runs endpoint) — kinhin reads each repository's runs separately.",
        )
    };
    format!(
        "GitHub token permissions for {kind} '{scope}':\n  \
         Fine-grained token  ({web}/settings/personal-access-tokens/new)\n{fine_grained}\n    \
         • Repository permissions → Metadata: Read-only (added automatically)\n  \
         Classic token  ({web}/settings/tokens/new)\n    • {classic}{note}"
    )
}
