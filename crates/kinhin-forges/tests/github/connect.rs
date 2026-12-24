//! Whether a token does what kinhin needs.

use kinhin_domain::{CategorizedError as _, ErrorCategory, Forge as _};
use kinhin_forges::Error;
use kinhin_forges::github::GitHubForge;

use crate::support::{Rig, requests, server};
use crate::{run_list, settings};

const REGISTRATION: &str = r#"{"token":"registration","expires_at":"2026-12-24T13:30:45Z"}"#;

/// Connects to a server that answers the request for a registration token with one status and all others with another.
async fn connect(scope: &str, registration: u16, others: u16) -> Result<(GitHubForge, Vec<String>), Error> {
    let server = server(move |request| {
        if request.starts_with("POST") {
            (registration, REGISTRATION.to_owned())
        } else if request.contains("/repos?") {
            (200, r#"[{"full_name":"acme/web"}]"#.to_owned())
        } else {
            (others, run_list(&[]))
        }
    })
    .await;
    let client = Rig::new().client(scope, &server.uri());
    let forge = GitHubForge::connect(client, settings()).await?;
    forge.mint_registration_token().await.unwrap();
    Ok((forge, requests(&server).await))
}

// OrgPermissionTests, a token with all permissions
#[tokio::test]
async fn a_token_that_does_both_is_good() {
    let (forge, requests) = connect("acme/web", 201, 200).await.unwrap();
    assert_eq!(
        requests.len(),
        3,
        "the token of the check is the one for the first runner"
    );
    assert_eq!(forge.account().as_str(), "work");
}

// OrgPermissionTests; TokenRequirementsTests, GitHub
#[tokio::test]
async fn a_token_that_does_not_is_refused_with_what_it_lacks() {
    let repository = "GitHub token permissions for repository 'acme/web':\n  \
        Fine-grained token  (WEB/settings/personal-access-tokens/new)\n    \
        • Repository access: only 'acme/web'\n    \
        • Repository permissions → Administration: Read and write (register and remove runners)\n    \
        • Repository permissions → Actions: Read-only (see queued and running jobs)\n    \
        • Repository permissions → Metadata: Read-only (added automatically)\n  \
        Classic token  (WEB/settings/tokens/new)\n    \
        • Scope: repo";
    let organization = "GitHub token permissions for organization 'acme':\n  \
        Fine-grained token  (WEB/settings/personal-access-tokens/new)\n    \
        • Resource owner: the organization 'acme'\n    \
        • Repository access: All repositories\n    \
        • Organization permissions → Self-hosted runners: Read and write (register and remove runners; the only \
        fine-grained permission org endpoints accept)\n    \
        • Repository permissions → Actions: Read-only (see queued and running jobs — the only fine-grained runs \
        access; GitHub has no organization-level runs permission for tokens)\n    \
        • Repository permissions → Metadata: Read-only (added automatically)\n  \
        Classic token  (WEB/settings/tokens/new)\n    \
        • Scopes: admin:org, repo — repo covers runners and jobs for every repository; admin:org manages runners\n  \
        Fine-grained and classic tokens cannot read organization-wide runs at once (GitHub documents no org-level \
        runs endpoint) — kinhin reads each repository's runs separately.";
    for (scope, registration, others, category, message) in [
        (
            "acme/web",
            401,
            200,
            ErrorCategory::Auth,
            "PAT was rejected (401) — expired or revoked. Fix: kinhin auth set --account work".to_owned(),
        ),
        (
            "acme/web",
            403,
            200,
            ErrorCategory::Auth,
            format!("PAT lacks runner-management permission for 'acme/web'.\n{repository}"),
        ),
        (
            "acme/web",
            404,
            200,
            ErrorCategory::Auth,
            "PAT can't reach 'acme/web' — check the repo name and that the token has access to it \
             (WEB/settings/tokens)"
                .to_owned(),
        ),
        (
            "acme",
            404,
            200,
            ErrorCategory::Auth,
            format!("PAT lacks runner-management permission for 'acme'.\n{organization}"),
        ),
        (
            "acme/web",
            422,
            200,
            ErrorCategory::Runtime,
            "could not verify permission: GitHub HTTP 422: \
             {\"token\":[REDACTED],\"expires_at\":\"2026-12-24T13:30:45Z\"}"
                .to_owned(),
        ),
        (
            "acme/web",
            201,
            404,
            ErrorCategory::Auth,
            format!(
                "PAT can manage runners for repository 'acme/web', but the token cannot see queued/running jobs (404 \
                 on /api/v3/repos/acme/web/actions/runs).\n{repository}"
            ),
        ),
        (
            "acme",
            201,
            404,
            ErrorCategory::Auth,
            format!(
                "PAT can manage runners for organization 'acme', but the token cannot see queued/running jobs (404 on \
                 /repos/acme/*/actions/runs).\n{organization}"
            ),
        ),
        (
            "acme",
            201,
            422,
            ErrorCategory::Runtime,
            "PAT can manage runners for organization 'acme', but queue visibility could not be verified: GitHub HTTP \
             422: {\"total_count\":0,\"workflow_runs\":[]}"
                .to_owned(),
        ),
    ] {
        let error = connect(scope, registration, others).await.err().unwrap();
        assert_eq!(error.category(), category, "{message}");
        let text = error.to_string();
        let start = text.find("http://127.0.0.1:");
        let web = start.map(|start| text[start..].split("/settings").next().unwrap().to_owned());
        let text = web.map_or(text.clone(), |web| text.replace(&web, "WEB"));
        assert_eq!(text, message);
    }
}

// OrgPermissionTests, the rate limit
#[tokio::test]
async fn a_spent_budget_says_nothing_about_the_token() {
    let server = wiremock::MockServer::start().await;
    let answer = wiremock::ResponseTemplate::new(403).insert_header("retry-after", "3600");
    wiremock::Mock::given(wiremock::matchers::any())
        .respond_with(answer)
        .mount(&server)
        .await;
    let client = Rig::new().client("acme", &server.uri());
    let error = GitHubForge::connect(client, settings()).await.err().unwrap();
    assert_eq!(
        error.to_string(),
        "GitHub rate limit exhausted; verify later (resets at 2026-12-24 13:30:45 +0000)"
    );
}
