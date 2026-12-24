//! How requests look, what is kept of the answers, and what each refusal means.

use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

use kinhin_domain::{CategorizedError as _, ErrorCategory, Forge as _, ForgeRunner, Redactor as _};
use kinhin_forges::Error;
use wiremock::matchers::any;
use wiremock::{Mock, MockServer, Request, ResponseTemplate};

use crate::support::{Rig, assert_masked, owned, requests, server};
use crate::{Connected, TOKEN, run_list, runs, web};

const REGISTRATION: &str = "POST /api/v3/repos/acme/web/actions/runners/registration-token";
/// From the REST documentation, with a date like GitHub's.
const NEW_TOKEN: &str = r#"{"token":"LLBF3JGZDX3P5PMEXLND6TS6FCWO6","expires_at":"2026-12-24T05:30:45.000-08:00"}"#;

/// A server that answers its n-th request with the n-th of `answers`, and the last one from then on.
async fn sequence(answers: Vec<ResponseTemplate>) -> MockServer {
    let server = MockServer::start().await;
    let count = AtomicUsize::new(0);
    Mock::given(any())
        .respond_with(move |_: &Request| {
            let index = count.fetch_add(1, Ordering::Relaxed).min(answers.len() - 1);
            answers[index].clone()
        })
        .mount(&server)
        .await;
    server
}

fn runner_list(total: usize, ids: std::ops::Range<usize>) -> String {
    let runners: Vec<_> = ids
        .map(|id| {
            format!(
                r#"{{"id":{id},"name":"kinhin-{id}","os":"macos","status":"online","busy":{},"ephemeral":true,
                    "labels":[{{"id":5,"name":"self-hosted","type":"read-only"}}]}}"#,
                id == 1
            )
        })
        .collect();
    format!(r#"{{"total_count":{total},"runners":[{}]}}"#, runners.join(","))
}

// GitHubClientTests, the request headers and the registration token
#[tokio::test]
async fn a_request_carries_the_token_and_the_api_version() {
    let server = server(|_| (201, NEW_TOKEN.to_owned())).await;
    let rig = Rig::new();
    let client = rig.client("acme/web", &server.uri());
    let token = client.fetch_registration_token().await.unwrap();
    assert_eq!(token.token.expose(), "LLBF3JGZDX3P5PMEXLND6TS6FCWO6");
    assert_eq!(token.expires_at.unwrap().to_iso8601(), "2026-12-24T13:30:45Z");
    let masked = rig.services.redactor.redact("got LLBF3JGZDX3P5PMEXLND6TS6FCWO6");
    assert!(!masked.contains("LLBF3"), "{masked}");

    assert_eq!(requests(&server).await, [REGISTRATION]);
    let received = server.received_requests().await.unwrap();
    for (name, value) in [
        ("authorization", format!("Bearer {TOKEN}").as_str()),
        ("accept", "application/vnd.github+json"),
        ("x-github-api-version", "2022-11-28"),
        ("user-agent", "Kinhin/1.0"),
        ("content-length", "0"),
    ] {
        let sent: Vec<_> = received[0].headers.get_all(name).iter().collect();
        assert_eq!(sent, [value], "{name}");
    }
}

// GitHubClientTests, the status table; ErrorCategoryTests
#[tokio::test]
async fn each_refusal_has_its_error() {
    let plain = ResponseTemplate::new;
    let reset = |at: &str| {
        plain(403)
            .insert_header("x-ratelimit-remaining", "0")
            .insert_header("x-ratelimit-reset", at)
    };
    for (answer, attempts, category, message) in [
        (plain(401), 1, ErrorCategory::Auth, "GitHub rejected the token (401)."),
        (
            plain(403).set_body_string(r#"{"message":"Resource not accessible by personal access token"}"#),
            1,
            ErrorCategory::Auth,
            r#"GitHub forbidden (403): {"message":"Resource not accessible by personal access token"}"#,
        ),
        (
            reset("1798119045"),
            1,
            ErrorCategory::Runtime,
            "GitHub rate limit exhausted; resets at 2026-12-24 13:30:45 +0000",
        ),
        (
            plain(403).insert_header("retry-after", "60"),
            1,
            ErrorCategory::Runtime,
            "GitHub rate limit exhausted; resets at 2026-12-24 12:31:45 +0000",
        ),
        // 12:30:50, and the clock moved by the three waits.
        (
            reset("1798115450"),
            4,
            ErrorCategory::Runtime,
            "GitHub rate limit exhausted; resets at 2026-12-24 12:30:50 +0000",
        ),
        (
            plain(404),
            1,
            ErrorCategory::Auth,
            "GitHub returned 404 for /api/v3/repos/acme/web/actions/runners/registration-token. Does the repo exist",
        ),
        (plain(422), 1, ErrorCategory::Runtime, "GitHub HTTP 422: "),
        (plain(429), 4, ErrorCategory::Runtime, "GitHub HTTP 429: "),
        (plain(502), 4, ErrorCategory::Runtime, "GitHub HTTP 502: "),
        (
            plain(200).set_body_string("[]"),
            1,
            ErrorCategory::Runtime,
            "Could not decode GitHub response: registration-token: ",
        ),
    ] {
        let server = sequence(vec![answer]).await;
        let client = Rig::new().client("acme/web", &server.uri());
        let error = client.fetch_registration_token().await.unwrap_err();
        assert!(error.to_string().starts_with(message), "{error}");
        assert_eq!(error.category(), category, "{message}");
        assert_eq!(requests(&server).await.len(), attempts, "{message}");
    }
}

// HostileForgeAnswerTests, a token that the answer quotes
#[tokio::test]
async fn an_echoed_token_is_masked() {
    for padding in [0, 470, 490] {
        for status in [403, 422] {
            let body = format!("{}{TOKEN}", "x".repeat(padding));
            let server = server(move |_| (status, body.clone())).await;
            let client = Rig::new().client("acme/web", &server.uri());
            let error = client.fetch_registration_token().await.unwrap_err();
            assert_masked(&error);
            assert!(!error.to_string().contains("ghp_01"), "{error}");
        }
    }
}

// HostileForgeInputTests.testATokenWithLineBreaksCannotAddAHeader
#[test]
fn a_token_with_a_line_break_is_refused_before_any_request() {
    let token = format!("{TOKEN}\r\nX-Evil: 1");
    let client = Rig::new().client_with(&token, "acme/web", "https://g.test");
    let error = client.err().unwrap();
    assert!(matches!(error, Error::Unauthorized { .. }), "{error}");
    assert_masked(&error);
}

// GitHubClientTests, conditional requests and the rate limit
#[tokio::test]
async fn an_unchanged_answer_is_read_from_memory() {
    let list = |body: String, etag: &str, remaining: &str| {
        ResponseTemplate::new(200)
            .insert_header("etag", etag)
            .insert_header("x-ratelimit-limit", "5000")
            .insert_header("x-ratelimit-remaining", remaining)
            .insert_header("x-ratelimit-reset", "1798119045")
            .set_body_string(body)
    };
    let server = sequence(vec![
        list(runner_list(1, 0..1), r#"W/"1""#, "4999"),
        ResponseTemplate::new(304),
        list(runner_list(1, 1..2), r#"W/"2""#, "4998"),
        // Nothing asked for it, so there is nothing to read it from.
        ResponseTemplate::new(304),
    ])
    .await;
    let rig = Rig::new();
    let forge = kinhin_forges::github::GitHubForge::new(rig.client("acme/web", &server.uri()), crate::settings());
    assert_eq!(forge.rate_limit(), None);
    let mut names = Vec::new();
    for _ in 0..3 {
        names.extend(
            forge
                .fresh_runners()
                .await
                .unwrap()
                .into_iter()
                .map(|runner| runner.name),
        );
    }
    assert_eq!(names, ["kinhin-0", "kinhin-0", "kinhin-1"]);
    let budget = forge.rate_limit().unwrap();
    assert_eq!((budget.remaining, budget.limit), (4998, 5000));
    let received = server.received_requests().await.unwrap();
    let asked: Vec<_> = received
        .iter()
        .map(|request| {
            request
                .headers
                .get("if-none-match")
                .map(|value| value.to_str().unwrap())
        })
        .collect();
    assert_eq!(asked, [None, Some(r#"W/"1""#), Some(r#"W/"1""#)]);

    let error = forge.running_jobs().await.unwrap_err();
    assert_eq!(error.to_string(), "GitHub HTTP 304: ");
}

// GitHubClientTests, the runner list: pages, the three seconds and the removal
#[tokio::test]
async fn the_runner_list_is_read_whole_and_shared_for_three_seconds() {
    let connected = Connected::new("acme/web", |request| match request {
        _ if request.starts_with("DELETE") => (204, String::new()),
        _ if request.ends_with("&page=1") => (200, runner_list(101, 0..100)),
        _ => (200, runner_list(101, 100..101)),
    })
    .await;
    let forge = &connected.forge;
    let runners = forge.runners().await.unwrap();
    assert_eq!(runners.len(), 101);
    assert_eq!(runners[1], ForgeRunner::online("1", "kinhin-1", true));
    assert!(!runners[100].busy);
    let pages = [1, 2].map(|page| web(&format!("/actions/runners?per_page=100&page={page}")));
    assert_eq!(connected.requests().await, pages);

    connected.rig.clock.advance(Duration::from_secs(2));
    forge.runners().await.unwrap();
    assert_eq!(connected.requests().await.len(), 2);
    forge.delete_runner("7").await.unwrap();
    forge.runners().await.unwrap();
    forge.fresh_runners().await.unwrap();
    connected.rig.clock.advance(Duration::from_secs(3));
    forge.runners().await.unwrap();
    let requests = connected.requests().await;
    assert_eq!(requests.len(), 9);
    assert_eq!(requests[2], "DELETE /api/v3/repos/acme/web/actions/runners/7");
    let error = forge.delete_runner("seven").await.unwrap_err();
    assert_eq!(error.to_string(), "'seven' is not a GitHub runner id");
}

// HostileForgeTests, a total that is not true
#[tokio::test]
async fn a_list_that_is_shorter_than_it_says_ends() {
    let connected = Connected::new("acme", |request| {
        let ids = if request.ends_with("&page=1") { 0..2 } else { 0..0 };
        (200, runner_list(1_000_000, ids))
    })
    .await;
    assert_eq!(connected.forge.runners().await.unwrap().len(), 2);
    let path = "GET /api/v3/orgs/acme/actions/runners?per_page=100";
    assert_eq!(
        connected.requests().await,
        [format!("{path}&page=1"), format!("{path}&page=2")]
    );
    let endless = Connected::new("acme", |_| (200, runner_list(1_000_000, 0..1))).await;
    assert_eq!(endless.forge.runners().await.unwrap().len(), 20);
}

// RegistrationTokenCacheTests, through the forge
#[tokio::test]
async fn runners_share_a_registration_token_while_it_is_good() {
    let connected = Connected::new("acme/web", |_| (201, NEW_TOKEN.to_owned())).await;
    let forge = &connected.forge;
    for (minutes, requests) in [(0, 1), (54, 1), (1, 2)] {
        connected.rig.clock.advance(Duration::from_mins(minutes));
        let tokens = forge.registration_tokens(&owned(&["a", "b"]), &[]).await.unwrap();
        assert_eq!(tokens["a"], tokens["b"]);
        assert_eq!(connected.requests().await.len(), requests, "{minutes}");
    }
    let token = forge.mint_registration_token_expiring().await.unwrap();
    assert!(token.expires_at.is_some());
    assert_eq!(connected.requests().await.len(), 3);
}

#[tokio::test]
async fn an_empty_queue_costs_two_requests() {
    let connected = Connected::new("acme/web", |_| (200, run_list(&[]))).await;
    assert_eq!(connected.forge.queued_jobs().await.unwrap(), []);
    let mut requests = connected.requests().await;
    requests.sort();
    assert_eq!(requests, [runs("in_progress"), runs("queued")]);
}
