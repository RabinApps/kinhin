//! What an account is refused for before it is used.

use kinhin_domain::{Forge as _, ForgeError, ForgeExitSemantics, ForgeId, ForgeRegistration};
use kinhin_forges::Error;
use kinhin_forges::gitlab::GitLabForge;

use crate::support::{Rig, requests, route, routes, server};
use crate::{Connected, PROJECT, TOKEN, settings};

const PROJECT_PATH: &str = "GET /api/v4/projects/acme%2Fapi";

// GitLabForgeTests.testIdentityAndBehavior, GitLabClientTests.testResolvesAProject and testFallsBackToAGroup
#[tokio::test]
async fn a_scope_is_a_project_or_a_group() {
    let project = Connected::project(&[]).await;
    let group = Connected::new("acme", &[], |request| route(&[], request)).await;
    for (connected, scope, is_group) in [(&project, "acme/api", false), (&group, "acme", true)] {
        let forge = &connected.forge;
        assert_eq!(
            (forge.id(), forge.name(), forge.account().as_str()),
            (ForgeId::GitLab, "gitlab".to_owned(), "work")
        );
        assert_eq!(forge.credentials().token.expose(), TOKEN);
        assert_eq!(forge.credentials().scope, scope);
        assert_eq!(forge.labels(), ["self-hosted", "macos"]);
        assert_eq!(forge.registration(), ForgeRegistration::PerRunner);
        assert_eq!(forge.exit_semantics(), ForgeExitSemantics::Deregisters);
        assert_eq!(forge.attributes_by_repo(), is_group);
        assert_eq!(forge.covers_many_repositories(), is_group);
        assert_eq!(forge.registration_url(), connected.server.uri());
    }
    let mut asked = vec!["GET /api/v4/version", "GET /api/v4/personal_access_tokens/self"];
    asked.extend(["GET /api/v4/projects/acme", "GET /api/v4/groups/acme"]);
    assert_eq!(requests(&group.server).await, asked);
    // The answers to the first two were 404, which is no reason to refuse.
    let log = group.rig.log();
    assert!(
        log[0].starts_with("debug gitlab: could not read the server version: "),
        "{log:?}"
    );
    assert!(
        log[1].starts_with("debug gitlab: could not read the scopes of the token: "),
        "{log:?}"
    );

    let error = project.forge.mint_registration_token().await.unwrap_err();
    assert!(matches!(error, ForgeError::RegistrationFailed { .. }));
    assert!(
        error
            .to_string()
            .contains("GitLab has no shared registration token; runners are created per instance"),
        "{error}"
    );
}

// GitLabClientTests.testNeitherProjectNorGroupIsNotFound
#[tokio::test]
async fn a_scope_that_is_neither_is_named() {
    let server = routes(&[]).await;
    let client = Rig::new().client("grp/sub/no", &server.uri());
    let error = GitLabForge::connect(client, settings(&[])).await.err().unwrap();
    assert!(error.to_string().contains("project or group 'grp/sub/no'"), "{error}");
    let asked = requests(&server).await;
    assert_eq!(
        asked[2..],
        [
            "GET /api/v4/projects/grp%2Fsub%2Fno",
            "GET /api/v4/groups/grp%2Fsub%2Fno"
        ]
    );
}

#[tokio::test]
async fn a_scope_that_cannot_be_read_is_no_missing_one() {
    for refused in ["GET /api/v4/projects/acme", "GET /api/v4/groups/acme"] {
        let server = server(move |request| {
            let status = if request == refused { 401 } else { 404 };
            (status, String::new())
        })
        .await;
        let client = Rig::new().client("acme", &server.uri());
        let error = GitLabForge::connect(client, settings(&[])).await.err().unwrap();
        assert!(matches!(error, Error::Unauthorized { .. }), "{error}");
    }
}

// TokenHealthCheck.gitlab
#[tokio::test]
async fn an_old_server_and_a_weak_token_are_refused() {
    for (version, scopes, refusal) in [
        ("15.11.2-ee", r#""api""#, "GitLab 15.11.2-ee is too old"),
        (
            "17.4.0",
            r#""read_api""#,
            "missing scopes: create_runner, manage_runner. It",
        ),
        ("16.0.0", r#""create_runner","manage_runner","read_api""#, ""),
        ("18.6.0-ee", r#""api""#, ""),
        // Not a version, so nothing is known.
        ("main", r#""api""#, ""),
    ] {
        let server = server(move |request| match request {
            "GET /api/v4/version" => (200, format!(r#"{{"version":"{version}"}}"#)),
            "GET /api/v4/personal_access_tokens/self" => (200, format!(r#"{{"scopes":[{scopes}]}}"#)),
            PROJECT_PATH => (200, PROJECT.to_owned()),
            _ => (404, String::new()),
        })
        .await;
        let client = Rig::new().client("acme/api", &server.uri());
        let error = GitLabForge::connect(client, settings(&[])).await.err();
        let text = error.map(|error| error.to_string()).unwrap_or_default();
        assert!(
            text.contains(refusal) && text.is_empty() == refusal.is_empty(),
            "{text}"
        );
    }
}
