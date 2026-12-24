//! What every request of a client has in common, and the list a user picks a cluster from.

use std::time::Duration;

use kinhin_domain::Secret;
use kinhin_forges::buildkite::{BuildkiteClient, BuildkiteCredentials, BuildkiteForge};
use kinhin_forges::{Error, ForgeHttp};
use wiremock::matchers::{path, query_param};
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::support::{Rig, assert_masked, requests, routes};
use crate::{ACCOUNT, TOKEN, settings};

const ORGANIZATIONS: &str = "/v2/organizations";

fn list(body: &str) -> ResponseTemplate {
    ResponseTemplate::new(200).set_body_string(body)
}

// BuildkiteClientTests.testListScopesPairsEveryOrgWithItsClusters
#[tokio::test]
async fn a_user_picks_from_the_clusters_of_every_organization() {
    let server = routes(&[
        ("GET /v2/organizations", 200, r#"[{"slug":"labs"},{"slug":"acme"}]"#),
        (
            "GET /v2/organizations/acme/clusters",
            200,
            r#"[{"id":"c-1","name":"Mac Fleet"},{"id":"c-3","name":"linux"}]"#,
        ),
        (
            "GET /v2/organizations/labs/clusters",
            200,
            r#"[{"id":"c-2","name":"default"}]"#,
        ),
    ])
    .await;
    let found = Rig::new().client("", &server.uri()).list_scopes().await.unwrap();
    let names: Vec<_> = found.iter().map(|scope| scope.full_name.as_str()).collect();
    assert_eq!(names, ["acme/linux", "acme/Mac Fleet", "labs/default"]);
    let received = server.received_requests().await.unwrap();
    assert_eq!(received[0].headers["authorization"], format!("Bearer {TOKEN}"));
    assert_eq!(received[0].url.query(), Some("per_page=100"));
}

// ForgePathIDTests, an organization whose name would reshape the request
#[tokio::test]
async fn a_user_is_told_when_the_clusters_cannot_be_listed() {
    for (organizations, failure) in [
        (r#"[{"slug":".."}]"#, "a name in the answer is not usable in an address"),
        (
            r#"[{"slug":"acme"}]"#,
            "Buildkite returned 404 for /v2/organizations/acme/clusters",
        ),
        ("{", "Could not decode Buildkite response: organizations: "),
    ] {
        let server = MockServer::start().await;
        Mock::given(path(ORGANIZATIONS))
            .respond_with(list(organizations))
            .mount(&server)
            .await;
        let error = Rig::new().client("", &server.uri()).list_scopes().await.unwrap_err();
        assert!(error.to_string().contains(failure), "{error}");
    }
}

// BuildkiteClientTests.testListsAgentsAcrossPages
#[tokio::test]
async fn a_list_is_read_to_its_last_page() {
    let server = MockServer::start().await;
    let page = |number: u32| format!("{}{ORGANIZATIONS}?page={number}&per_page=100", server.uri());
    let linked = |body: &str, number: u32| {
        let last = "<https://elsewhere.example>; rel=\"last\"";
        let link = format!("<{}>; rel=\"next\", {last}", page(number));
        list(body).insert_header("Link", link)
    };
    for (number, answer) in [
        ("2", linked(r#"[{"slug":"b"}]"#, 3)),
        // It says that there is more, but there was nothing on this one.
        ("3", linked("[]", 4)),
    ] {
        let mock = Mock::given(path(ORGANIZATIONS)).and(query_param("page", number));
        mock.respond_with(answer).mount(&server).await;
    }
    let first = Mock::given(path(ORGANIZATIONS)).respond_with(linked(r#"[{"slug":"a"}]"#, 2));
    first.with_priority(9).mount(&server).await;
    let clusters = Mock::given(path("/v2/organizations/a/clusters")).respond_with(list("[]"));
    clusters.mount(&server).await;
    let clusters = Mock::given(path("/v2/organizations/b/clusters")).respond_with(list("[]"));
    clusters.mount(&server).await;
    let found = Rig::new().client("", &server.uri()).list_scopes().await.unwrap();
    assert!(found.is_empty());
    let asked = requests(&server).await;
    assert_eq!(
        asked,
        [
            "GET /v2/organizations?per_page=100",
            "GET /v2/organizations?page=2&per_page=100",
            "GET /v2/organizations?page=3&per_page=100",
            "GET /v2/organizations/a/clusters?per_page=100",
            "GET /v2/organizations/b/clusters?per_page=100",
        ]
    );
}

#[tokio::test]
async fn a_list_without_an_end_is_left_after_twenty_pages() {
    let server = MockServer::start().await;
    let link = format!("<{}{ORGANIZATIONS}?page=2>; rel=\"next\"", server.uri());
    let endless = list(r#"[{"slug":"a"}]"#).insert_header("Link", link);
    Mock::given(path(ORGANIZATIONS))
        .respond_with(endless)
        .expect(20)
        .mount(&server)
        .await;
    Mock::given(path("/v2/organizations/a/clusters"))
        .respond_with(list("[]"))
        .mount(&server)
        .await;
    Rig::new().client("", &server.uri()).list_scopes().await.unwrap();
}

// HostileForgeTests, the pagination links of Buildkite
#[tokio::test]
async fn the_token_does_not_follow_a_link_elsewhere() {
    let server = MockServer::start().await;
    let own = server.uri();
    let with_user = own.replace("http://", "http://me@");
    let with_password = own.replace("http://", "http://:pw@");
    for link in [
        "https://elsewhere.example/v2/organizations?page=2",
        "http://127.0.0.1:1/v2/organizations?page=2",
        "/v2/organizations?page=2",
        &with_user,
        &with_password,
        &format!("https://elsewhere.example/{TOKEN}"),
    ] {
        server.reset().await;
        let answer = list(r#"[{"slug":"a"}]"#).insert_header("Link", format!("<{link}>; rel=\"next\""));
        Mock::given(path(ORGANIZATIONS))
            .respond_with(answer)
            .expect(1)
            .mount(&server)
            .await;
        let error = Rig::new().client("", &own).list_scopes().await.unwrap_err();
        assert!(matches!(error, Error::UntrustedBuildkiteLink(_)), "{error}");
        assert_masked(&error);
    }
}

// BuildkiteClientTests.testStatusCodesMapToErrors and testTransienceAndCategory
#[tokio::test]
async fn a_refusal_says_what_to_do_and_a_passing_failure_is_tried_again() {
    for (status, attempts, text) in [
        (401, 1, "Buildkite rejected the API access token (401)"),
        (403, 1, "The token must belong to a member of the organization"),
        (404, 1, "Buildkite returned 404 for /v2/access-token"),
        (400, 1, "Buildkite HTTP 400"),
        (429, 3, "Buildkite HTTP 429"),
        (503, 3, "Buildkite HTTP 503"),
    ] {
        let server = MockServer::start().await;
        let answer = ResponseTemplate::new(status).set_body_string(format!("no {TOKEN}"));
        Mock::given(path("/v2/access-token"))
            .respond_with(answer)
            .expect(attempts)
            .mount(&server)
            .await;
        let rig = Rig::new();
        let client = rig.client("acme/Mac Fleet", &server.uri());
        let error = BuildkiteForge::connect(client, settings(&[])).await.err().unwrap();
        assert!(error.to_string().contains(text), "{error}");
        assert_masked(&error);
        assert_eq!(rig.pauses().len() + 1, usize::try_from(attempts).unwrap());
        assert!(rig.pauses().iter().all(|pause| *pause > Duration::ZERO));
    }
}

#[tokio::test]
async fn a_token_that_no_header_can_hold_is_refused() {
    let rig = Rig::new();
    let token = Secret::new("two\nlines".to_owned());
    let credentials = BuildkiteCredentials::new(token, "acme/a", None).unwrap();
    let client = BuildkiteClient::new(ForgeHttp::new(rig.services.clone()).unwrap(), credentials);
    assert!(matches!(client.err(), Some(Error::Unauthorized { .. })));
}

// Whichever request fails, connecting does.
#[tokio::test]
async fn an_account_needs_every_answer() {
    for known in 0..ACCOUNT.len() {
        let server = routes(ACCOUNT.get(..known).unwrap()).await;
        let client = Rig::new().client("acme/Mac Fleet", &server.uri());
        let error = BuildkiteForge::connect(client, settings(&[])).await.err().unwrap();
        assert!(matches!(error, Error::NotFound { .. }), "{error}");
        assert_eq!(requests(&server).await.len(), known + 1);
    }
}
