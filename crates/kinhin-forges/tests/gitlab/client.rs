//! How requests look and what each refusal means.

use kinhin_domain::{CategorizedError as _, ErrorCategory, Forge as _, Secret};
use kinhin_forges::gitlab::{GitLabClient, GitLabCredentials};
use kinhin_forges::{Error, ForgeHttp};
use wiremock::matchers::any;
use wiremock::{Mock, MockServer, Request, ResponseTemplate};

use crate::support::{Rig, assert_masked, requests, server};
use crate::{Connected, TOKEN};

/// A server whose page `n` of any list holds the group `g<n>`, and names the page after it as `next` says.
async fn pages(next: NextPage) -> MockServer {
    let server = MockServer::start().await;
    Mock::given(any())
        .respond_with(move |request: &Request| {
            let page = request.url.query_pairs().find(|(name, _)| name == "page").unwrap().1;
            let page: u32 = page.parse().unwrap();
            let body = if request.url.path().ends_with("/groups") {
                format!(r#"[{{"id":{page},"full_path":"g{page:02}"}}]"#)
            } else {
                "[]".to_owned()
            };
            ResponseTemplate::new(200)
                .insert_header("X-Next-Page", next(page))
                .set_body_raw(body, "application/json")
        })
        .mount(&server)
        .await;
    server
}

// GitLabClientTests.testSendsPrivateTokenHeader
#[tokio::test]
async fn a_request_carries_the_token_in_a_header_of_gitlabs() {
    let server = server(|_| (200, "[]".to_owned())).await;
    Rig::new().client("", &server.uri()).list_repositories().await.unwrap();
    let received = server.received_requests().await.unwrap();
    for (name, value) in [("private-token", TOKEN), ("accept", "application/json")] {
        let sent: Vec<_> = received[0].headers.get_all(name).iter().collect();
        assert_eq!(sent, [value], "{name}");
    }
    assert!(received[0].headers.get("authorization").is_none());
}

#[tokio::test]
async fn a_token_that_no_header_can_hold_is_refused() {
    let rig = Rig::new();
    let token = Secret::new("glpat\n0123456789abcdef".to_owned());
    let credentials = GitLabCredentials::new(token, "acme/api", None, false, &*rig.services.redactor).unwrap();
    let client = GitLabClient::new(ForgeHttp::new(rig.services.clone()).unwrap(), credentials);
    let error = client.err().unwrap();
    assert!(matches!(error, Error::Unauthorized { .. }));
    assert_masked(&error);
}

// GitLabClientTests.testErrorMapping
#[tokio::test]
async fn every_refusal_has_its_error() {
    for (status, category, text) in [
        (401, ErrorCategory::Auth, "GitLab"),
        (403, ErrorCategory::Auth, "insufficient_scope"),
        (422, ErrorCategory::Runtime, "GitLab HTTP 422: "),
    ] {
        let server = server(move |_| (status, format!(r#"{{"error":"insufficient_scope","token":"{TOKEN}"}}"#))).await;
        let error = Rig::new()
            .client("", &server.uri())
            .list_repositories()
            .await
            .unwrap_err();
        assert_masked(&error);
        assert_eq!(error.category(), category, "{error}");
        assert!(error.to_string().contains(text), "{error}");
    }
}

#[tokio::test]
async fn an_outage_is_waited_out_twice() {
    let server = server(|_| (503, String::new())).await;
    let rig = Rig::new();
    assert!(rig.client("", &server.uri()).list_repositories().await.is_err());
    assert_eq!(requests(&server).await.len(), 3);
    assert_eq!(rig.pauses().len(), 2);
}

/// What a page says comes after it.
type NextPage = fn(u32) -> String;

fn until_the_third(page: u32) -> String {
    if page < 3 {
        (page + 1).to_string()
    } else {
        String::new()
    }
}

// HostileForgeInputTests.testGitLabWalksARealPageChain and testGitLabNextPageThatRepeatsOrGoesBackwardsTerminates
#[tokio::test]
async fn only_a_page_further_on_is_followed() {
    let cases: [(NextPage, usize); 5] = [
        (until_the_third, 3),
        (|_| "1".to_owned(), 1),
        (|page| if page == 1 { "2".to_owned() } else { "1".to_owned() }, 2),
        (|_| "2&scope=all".to_owned(), 1),
        // The most pages there are.
        (|page| (page + 1).to_string(), 50),
    ];
    for (next, expected) in cases {
        let server = pages(next).await;
        let found = Rig::new().client("", &server.uri()).list_repositories().await.unwrap();
        assert_eq!(found.len(), expected);
        let requests = requests(&server).await;
        // An empty page ends the projects, whatever page it says is next.
        assert_eq!(
            requests[0],
            "GET /api/v4/projects?membership=true&min_access_level=40&simple=true&order_by=last_activity_at\
             &per_page=100&page=1"
        );
        assert_eq!(
            requests[1],
            "GET /api/v4/groups?min_access_level=50&per_page=100&page=1"
        );
        assert_eq!(requests.len(), expected + 1);
    }
}

// GitLabClientTests.testRateLimitHeadersAreRecorded
#[tokio::test]
async fn the_budget_of_the_last_answer_is_known() {
    let connected = Connected::project(&[]).await;
    assert_eq!(connected.forge.rate_limit(), None);
    connected.server.reset().await;
    let answer = ResponseTemplate::new(200)
        .insert_header("RateLimit-Limit", "2000")
        .insert_header("RateLimit-Remaining", "1999")
        .insert_header("RateLimit-Reset", "1798115500")
        .set_body_raw("[]", "application/json");
    Mock::given(any()).respond_with(answer).mount(&connected.server).await;
    connected.forge.runners().await.unwrap();
    let budget = connected.forge.rate_limit().unwrap();
    assert_eq!((budget.limit, budget.remaining), (2000, 1999));
}
