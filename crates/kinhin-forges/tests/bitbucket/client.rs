//! What a client sends, and the lists of repositories.

use kinhin_domain::{Forge as _, Secret};
use kinhin_forges::bitbucket::{BitbucketClient, BitbucketCredentials};
use kinhin_forges::{Error, ForgeHttp, RepoRef};

use wiremock::matchers::any;
use wiremock::{Mock, MockServer, Request, ResponseTemplate};

use crate::support::{Rig, assert_masked, requests, routes};
use crate::{Connected, SHARED_RUNNERS, TOKEN};

// BitbucketClientTests.testSendsTheTokenAsABearerHeader
#[tokio::test]
async fn the_token_is_a_bearer_header() {
    let server = routes(&[("GET /2.0/repositories/acme", 401, "no bb0123456789abcdef")]).await;
    let rig = Rig::new();
    let error = rig.client("acme", &server.uri()).list_scopes().await.unwrap_err();
    assert!(matches!(error, Error::Unauthorized { .. }));
    assert_masked(&error);
    let received = server.received_requests().await.unwrap();
    assert_eq!(received[0].headers["authorization"], format!("Bearer {TOKEN}"));
    let bad = BitbucketCredentials::new(Secret::new("a\nb".to_owned()), "acme", None).unwrap();
    let http = ForgeHttp::new(rig.services.clone()).unwrap();
    assert!(matches!(
        BitbucketClient::new(http, bad),
        Err(Error::Unauthorized { .. })
    ));
}

#[tokio::test]
async fn the_repositories_of_a_token_are_listed() {
    let server = routes(&[(
        "GET /2.0/repositories/acme?role=contributor&pagelen=100",
        200,
        r#"{"values":[{"full_name":"acme/web"},{"full_name":"acme/api"}]}"#,
    )])
    .await;
    let names = |found: Vec<RepoRef>| found.into_iter().map(|found| found.full_name).collect::<Vec<_>>();
    let rig = Rig::new();
    let found = rig.client("acme", &server.uri()).list_scopes().await.unwrap();
    assert_eq!(names(found), ["acme/api", "acme/web"]);
    let found = rig.client("acme/one", &server.uri()).list_scopes().await.unwrap();
    assert_eq!(names(found), ["acme/one"]);
    assert_eq!(requests(&server).await.len(), 1);
}

// BitbucketClientTests.testPaginationFollowsNextLinks
#[tokio::test]
async fn pages_are_followed_until_one_is_empty() {
    let server = MockServer::start().await;
    let address = server.uri();
    let answer = move |request: &Request| {
        let page = request.url.query_pairs().find(|(name, _)| name == "page");
        let page: usize = page.map_or(1, |(_, page)| page.parse().unwrap());
        let values = ["", r#"{"full_name":"acme/a"}"#, r#"{"full_name":"acme/b"}"#].get(page);
        let next = format!("{address}/2.0/repositories/acme?page={}", page + 1);
        let body = format!(r#"{{"values":[{}],"next":"{next}"}}"#, values.unwrap_or(&""));
        ResponseTemplate::new(200).set_body_string(body)
    };
    Mock::given(any()).respond_with(answer).mount(&server).await;
    let found = Rig::new().client("acme", &server.uri()).list_scopes().await.unwrap();
    assert_eq!(found.len(), 2);
    assert_eq!(
        requests(&server).await,
        [
            "GET /2.0/repositories/acme?role=contributor&pagelen=100",
            "GET /2.0/repositories/acme?page=2",
            "GET /2.0/repositories/acme?page=3",
        ]
    );
}

#[tokio::test]
async fn the_token_goes_to_no_other_server() {
    let connected = Connected::new(
        "acme",
        &[(
            "GET /2.0/workspaces/acme/pipelines-config/runners",
            200,
            r#"{"values":[{"uuid":"{r}","name":"n","state":{}}],"next":"https://evil.example/2.0/x"}"#,
        )],
    )
    .await;
    let error = connected.forge.runners().await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "Bitbucket returned a pagination link outside its API (https://evil.example/2.0/x); refusing to send the token \
         there"
    );
    assert_eq!(
        connected.requests().await,
        [format!("GET {SHARED_RUNNERS}?pagelen=100")]
    );
}
