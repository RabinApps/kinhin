//! The requests of [`GiteaClient`] outside of what the engine asks.

use kinhin_domain::{CategorizedError as _, ErrorCategory};
use kinhin_forges::Error;
use kinhin_forges::gitea::{GiteaCredentials, GiteaServer};

use crate::{Rig, Route, TOKEN_PATH, requests, routes};

const POST_TOKEN: &str = "POST /api/v1/repos/acme/web/actions/runners/registration-token";

// ForgeTests.testGiteaRegistrationTokenUsesOnlyGetWhenGetWorks,
// testGiteaRegistrationTokenFallsBackToPostWhenGetIsGone,
// testGiteaRegistrationTokenReportsARealNotFoundAfterBothMethodsFail
#[tokio::test]
async fn a_registration_token_is_asked_for_with_get_and_then_with_post() {
    const MINTED: &str = r#"{"token":"minted-by-the-server"}"#;
    let get_works = routes(&[(TOKEN_PATH, 200, MINTED)]).await;
    let get_is_gone = routes(&[(TOKEN_PATH, 404, ""), (POST_TOKEN, 200, MINTED)]).await;
    let get_is_refused = routes(&[(TOKEN_PATH, 405, ""), (POST_TOKEN, 200, MINTED)]).await;
    for (server, expected) in [
        (get_works, &[TOKEN_PATH][..]),
        (get_is_gone, &[TOKEN_PATH, POST_TOKEN]),
        (get_is_refused, &[TOKEN_PATH, POST_TOKEN]),
    ] {
        let rig = Rig::new();
        let token = rig.client(&server.uri()).fetch_registration_token().await.unwrap();
        assert_eq!(token.expose(), "minted-by-the-server");
        assert_eq!(requests(&server).await, expected);
        let masked = kinhin_domain::Redactor::redact(&*rig.services.redactor, "got minted-by-the-server");
        assert!(!masked.contains("minted"), "{masked}");
    }
}

#[tokio::test]
async fn a_scope_that_is_wrong_fails_with_both_methods() {
    let server = routes(&[]).await;
    let error = Rig::new()
        .client(&server.uri())
        .fetch_registration_token()
        .await
        .unwrap_err();
    assert_eq!(
        error.to_string(),
        "Gitea returned 404 for /api/v1/repos/acme/web/actions/runners/registration-token — check the scope and that \
         Actions are enabled on the instance"
    );
    assert_eq!(requests(&server).await, [TOKEN_PATH, POST_TOKEN]);
}

#[tokio::test]
async fn another_failure_is_not_tried_with_post() {
    let cases: &[(&'static [Route], &str)] = &[
        (&[(TOKEN_PATH, 401, "")], "401"),
        (&[(TOKEN_PATH, 403, "no scope")], "403"),
        (&[(TOKEN_PATH, 422, "no")], "422"),
    ];
    for &(table, status) in cases {
        let server = routes(table).await;
        let error = Rig::new()
            .client(&server.uri())
            .fetch_registration_token()
            .await
            .unwrap_err();
        assert!(error.to_string().contains(status), "{error}");
        assert_eq!(requests(&server).await, [TOKEN_PATH]);
    }
    let server = routes(&[(TOKEN_PATH, 200, r#"{"token":7}"#)]).await;
    let error = Rig::new()
        .client(&server.uri())
        .fetch_registration_token()
        .await
        .unwrap_err();
    assert!(error.to_string().contains("registration-token"), "{error}");
}

// ForgeTests.testGiteaOrgScopeRoutesToOrgEndpoints, testGiteaRepoScopeRoutesToRepoEndpoints
#[tokio::test]
async fn the_scope_says_where_requests_go() {
    for (scope, path) in [
        (
            "acme/web",
            "GET /api/v1/repos/acme/web/actions/runners/registration-token",
        ),
        ("acme", "GET /api/v1/orgs/acme/actions/runners/registration-token"),
        // Nothing in a scope ends the path early.
        ("a?b#c", "GET /api/v1/orgs/a%3Fb%23c/actions/runners/registration-token"),
        (
            "a b/ü",
            "GET /api/v1/repos/a%20b/%C3%BC/actions/runners/registration-token",
        ),
        ("a%2Fb", "GET /api/v1/orgs/a%252Fb/actions/runners/registration-token"),
    ] {
        let server = crate::server(|_| (200, r#"{"token":"t"}"#.to_owned())).await;
        let rig = Rig::new();
        let client = rig.client_with(rig.credentials(GiteaServer::Gitea, scope, &server.uri()));
        client.fetch_registration_token().await.unwrap();
        assert_eq!(requests(&server).await, [path]);
    }
}

// ForgeTests.testGiteaCredentialsValidateInstance; HostileForgeInputTests.testInstanceURLsWithUserinfoQueryOrFragment…
#[test]
fn an_instance_that_is_no_address_is_refused() {
    let rig = Rig::new();
    let new = |instance: &str, allow_insecure_http| {
        let token = kinhin_domain::Secret::new("t".to_owned());
        let redactor = &*rig.services.redactor;
        GiteaCredentials::new(
            GiteaServer::Gitea,
            token,
            "a/b",
            instance,
            allow_insecure_http,
            redactor,
        )
    };
    let error = new("http://gitea.lan:3000", false).unwrap_err();
    assert!(matches!(error, Error::InvalidGiteaInstance(_)), "{error}");
    assert_eq!(error.category(), ErrorCategory::Auth);
    assert!(new("http://gitea.lan:3000", true).is_ok());
}
