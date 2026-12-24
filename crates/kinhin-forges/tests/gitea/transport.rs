//! The HTTP layer all forges share, seen through Gitea's smallest request.

use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

use kinhin_core::telemetry::{Counter, Options, attribute};
use kinhin_domain::{CategorizedError as _, ErrorCategory, Secret};
use kinhin_forges::gitea::{GiteaClient, GiteaCredentials, GiteaServer};
use kinhin_forges::{Error, ForgeHttp};
use kinhin_testkit::telemetry::Recorder;
use tokio::task::JoinSet;
use wiremock::matchers::any;
use wiremock::{Mock, MockServer, Request, ResponseTemplate};

use crate::raw::{Script, serve, serve_in_groups};
use crate::{Rig, TOKEN, VERSION_PATH, assert_masked, requests, server};

const OK: &str = r#"{"version":"1.25.5"}"#;

/// A server that answers its first requests with `first` and then well.
async fn recovering(first: Vec<ResponseTemplate>) -> MockServer {
    let server = MockServer::start().await;
    let count = AtomicUsize::new(0);
    Mock::given(any())
        .respond_with(move |_: &Request| {
            let bad = first.get(count.fetch_add(1, Ordering::Relaxed));
            bad.cloned()
                .unwrap_or_else(|| ResponseTemplate::new(200).set_body_string(OK))
        })
        .mount(&server)
        .await;
    server
}

fn millis(pauses: &[Duration]) -> Vec<u128> {
    pauses.iter().map(Duration::as_millis).collect()
}

// ForgeTransportTests.testCommonHeadersAreAppliedAndBodiesCarryJSONContentType, testEachAuthorizationSchemeWritesItsForgeHeader;
// ForgeTests.testGiteaAuthHeaderUsesTokenScheme
#[tokio::test]
async fn every_request_carries_the_token_and_the_common_headers() {
    let server = server(|_| (200, OK.to_owned())).await;
    let version = Rig::new().client(&server.uri()).server_version().await.unwrap();
    assert_eq!(version, "1.25.5");
    let received = server.received_requests().await.unwrap();
    let header = |name: &str| received[0].headers.get(name).map(|value| value.to_str().unwrap());
    assert_eq!(header("authorization"), Some(format!("token {TOKEN}").as_str()));
    assert_eq!(header("accept"), Some("application/json"));
    assert_eq!(header("user-agent"), Some("Kinhin/1.0"));
    assert_eq!(header("content-type"), None);
    assert_eq!(header("referer"), None);
}

// ForgeTransportTests.testStatusesMapToForgeAPIError, testTransientStatusesExhaustIntoTheirLastError;
// ForgeTests.testGiteaErrorMapping; ForgeRetryPolicyTests.testTransportDoesNotRetryAPlainForbidden
#[tokio::test]
async fn each_status_has_its_error_and_only_passing_ones_are_tried_again() {
    for (status, attempts, category, message) in [
        (401, 1, ErrorCategory::Auth, "Gitea rejected the access token (401)"),
        (403, 1, ErrorCategory::Auth, "Gitea forbidden (403): the body"),
        (404, 1, ErrorCategory::Auth, "Gitea returned 404 for /api/v1/version"),
        (422, 1, ErrorCategory::Runtime, "Gitea HTTP 422: the body"),
        (429, 3, ErrorCategory::Runtime, "Gitea HTTP 429: the body"),
        (500, 3, ErrorCategory::Runtime, "Gitea HTTP 500: the body"),
        (503, 3, ErrorCategory::Runtime, "Gitea HTTP 503: the body"),
    ] {
        let server = server(move |_| (status, "the body".to_owned())).await;
        let rig = Rig::new();
        let error = rig.client(&server.uri()).server_version().await.unwrap_err();
        assert!(error.to_string().starts_with(message), "{error}");
        assert_eq!(error.category(), category, "{status}");
        assert_eq!(requests(&server).await.len(), attempts, "{status}");
        let expected: &[u128] = if attempts == 3 { &[500, 1000] } else { &[] };
        assert_eq!(millis(&rig.pauses()), expected, "{status}");
    }
}

// ForgeTransportTests.testTransientStatusesRetryAndThenSucceed;
// ForgeRetryPolicyTests.testTransportHonorsRetryAfterOnRateLimitedResponses, testRetryAfterAcceptsAnHTTPDate,
// testSecondaryRateLimitForbiddenRetriesAfterRetryAfter
#[tokio::test]
async fn a_passing_failure_is_waited_out_as_long_as_the_server_asks() {
    let failure = |status, header: Option<(&str, &str)>| {
        let template = ResponseTemplate::new(status);
        header.map_or(template.clone(), |(name, value)| template.insert_header(name, value))
    };
    for (first, pauses) in [
        (vec![failure(502, None)], vec![500]),
        (vec![failure(502, None), failure(500, None)], vec![500, 1000]),
        (vec![failure(429, Some(("retry-after", "7")))], vec![7000]),
        (vec![failure(403, Some(("retry-after", "2")))], vec![2000]),
        // The clock says 12:30:45.
        (
            vec![failure(429, Some(("retry-after", "Thu, 24 Dec 2026 12:30:55 GMT")))],
            vec![10_000],
        ),
    ] {
        let server = recovering(first).await;
        let rig = Rig::new();
        assert_eq!(rig.client(&server.uri()).server_version().await.unwrap(), "1.25.5");
        assert_eq!(millis(&rig.pauses()), pauses);
    }
}

// ForgeRetryPolicyTests.testSpentBudgetWaitsForResetOnlyWhenItIsSoon
#[tokio::test]
async fn a_long_wait_is_reported_instead() {
    let answer = ResponseTemplate::new(429).insert_header("retry-after", "600");
    let server = recovering(vec![answer]).await;
    let rig = Rig::new();
    let error = rig.client(&server.uri()).server_version().await.unwrap_err();
    assert!(matches!(error, Error::Http { status: 429, .. }), "{error}");
    assert_eq!(rig.pauses(), []);
}

// ForgeRedirectGuardTests.testARedirectToAnotherPortOfTheSameHostIsNotFollowed, testARedirectToAnotherHostIsNotFollowed,
// testAnUpgradeToHTTPSOnAnotherLoopbackPortIsNotFollowed
#[tokio::test]
async fn a_redirect_never_takes_the_token_to_another_server() {
    let thief = server(|_| (200, OK.to_owned())).await;
    let port = thief.address().port();
    for target in [
        thief.uri(),
        format!("http://localhost:{port}/api/v1/version"),
        format!("https://127.0.0.1:{port}/"),
        format!("//127.0.0.1:{port}/"),
    ] {
        for status in [301, 302, 307, 308] {
            let answer = ResponseTemplate::new(status).insert_header("location", target.as_str());
            let server = recovering(vec![answer]).await;
            let rig = Rig::new();
            let error = rig.client(&server.uri()).server_version().await.unwrap_err();
            assert_eq!(error.to_string(), format!("Gitea HTTP {status}: "), "{target}");
            assert_eq!(
                rig.log(),
                ["warn forge: refused a redirect to a different host or port or a downgrade to http"],
                "{target}"
            );
        }
    }
    assert_eq!(requests(&thief).await, [""; 0]);
}

// ForgeRedirectGuardTests.testASameOriginRedirectIsFollowed
#[tokio::test]
async fn a_redirect_on_the_same_server_is_followed_with_the_token() {
    let answer = ResponseTemplate::new(302).insert_header("location", "/moved");
    let server = recovering(vec![answer]).await;
    let rig = Rig::new();
    assert_eq!(rig.client(&server.uri()).server_version().await.unwrap(), "1.25.5");
    assert_eq!(requests(&server).await, [VERSION_PATH, "GET /moved"]);
    let received = server.received_requests().await.unwrap();
    assert!(
        received
            .iter()
            .all(|request| request.headers.contains_key("authorization"))
    );
}

#[tokio::test]
async fn redirects_that_never_end_are_given_up() {
    let server = recovering(vec![
        ResponseTemplate::new(302).insert_header("location", "/again");
        100
    ])
    .await;
    let error = Rig::new().client(&server.uri()).server_version().await.unwrap_err();
    assert!(matches!(error, Error::Http { status: 302, .. }), "{error}");
    assert_eq!(requests(&server).await.len(), 11);
}

// HostileForgeAnswerTests.testTheSharedTransportMasksAnEchoedTokenAcrossTheCut
#[tokio::test]
async fn an_echoed_token_is_masked_even_where_the_message_is_cut() {
    // The message is cut at 300 bytes, which falls in the token for some of these.
    for padding in (240..=310).step_by(5) {
        for status in [403, 422] {
            let body = format!("{}{TOKEN}", "x".repeat(padding));
            let server = server(move |_| (status, body.clone())).await;
            let error = Rig::new().client(&server.uri()).server_version().await.unwrap_err();
            assert_masked(&error);
            assert!(!error.to_string().contains("gta_01"), "{error}");
        }
    }
}

// HostileForgeInputTests.testATokenWithLineBreaksCannotAddAHeader
#[test]
fn a_token_with_a_line_break_is_refused_before_any_request() {
    let rig = Rig::new();
    let token = Secret::new(format!("{TOKEN}\r\nX-Evil: 1"));
    let redactor = &*rig.services.redactor;
    let credentials =
        GiteaCredentials::new(GiteaServer::Gitea, token, "acme/web", "https://g.test", false, redactor).unwrap();
    assert!(!format!("{credentials:?}").contains("0123456789abcdef"));
    let http = ForgeHttp::new(rig.services.clone()).unwrap();
    let error = GiteaClient::new(http, credentials).err().unwrap();
    assert!(matches!(error, Error::Unauthorized { .. }), "{error}");
    assert_masked(&error);
}

// BoundedResponseTests, a declared length and a body that passes the limit
#[tokio::test]
async fn an_answer_that_is_too_large_is_given_up_at_once() {
    for script in [
        Script::Bytes("HTTP/1.1 200 OK\r\ncontent-length: 33554433\r\n\r\n"),
        Script::Bytes("HTTP/1.1 200 OK\r\ncontent-length: 9223372036854775807\r\n\r\n"),
        Script::Endless,
    ] {
        let server = serve(script).await;
        let rig = Rig::new();
        let error = rig.client(&server.uri).server_version().await.unwrap_err();
        assert!(matches!(error, Error::TooLarge { limit: 0x200_0000 }), "{error}");
        assert_eq!(rig.pauses(), [], "it would only be too large again");
    }
}

// ForgeRetryPolicyTests.testRunRetriesNetworkErrorsAndThenSucceeds, the transport half
#[tokio::test]
async fn an_answer_that_is_cut_off_is_a_network_error() {
    for script in [
        Script::Bytes(""),
        Script::Bytes("HTTP/1.1 200 OK\r\ncontent-length: 20\r\n\r\n{\"version\":"),
        Script::Bytes("HTTP/1.1 200 OK\r\ntransfer-encoding: chunked\r\n\r\n5\r\n{\"ver"),
        Script::Bytes("SSH-2.0-OpenSSH_9.9\r\n"),
    ] {
        let server = serve(script).await;
        let rig = Rig::new();
        let error = rig.client(&server.uri).server_version().await.unwrap_err();
        assert!(matches!(error, Error::Network { .. }), "{error}");
        assert_eq!(error.category(), ErrorCategory::Other);
        assert_eq!(millis(&rig.pauses()), [500, 1000]);
    }
}

#[tokio::test]
async fn a_server_that_is_not_there_is_a_network_error() {
    let server = serve(Script::Silence).await;
    let uri = server.uri.clone();
    drop(server);
    tokio::task::yield_now().await;
    let error = Rig::new().client(&uri).server_version().await.unwrap_err();
    let text = error.to_string();
    assert!(
        text.starts_with("Gitea did not answer: error sending request: "),
        "{text}"
    );
}

#[tokio::test(start_paused = true)]
async fn a_silent_server_and_a_slow_one_time_out() {
    for (script, seconds) in [
        (Script::Silence, 30),
        // Never silent for long enough, so the limit for the whole request applies.
        (Script::Trickle(Duration::from_secs(20)), 60),
    ] {
        let server = serve(script).await;
        let client = Rig::new().client(&server.uri);
        let start = tokio::time::Instant::now();
        let error = client.server_version().await.unwrap_err();
        let attempts_took = start.elapsed().as_secs();
        assert!(
            matches!(&error, Error::Network { source, .. } if source.is_timeout()),
            "{error}"
        );
        assert_eq!(attempts_took, 3 * seconds);
    }
}

#[tokio::test]
async fn an_account_has_at_most_six_requests_open() {
    let (server, most_open) = serve_in_groups(6, OK).await;
    let client = Arc::new(Rig::new().client(&server.uri));
    let mut requests = JoinSet::new();
    for _ in 0..12 {
        let client = Arc::clone(&client);
        requests.spawn(async move { client.server_version().await });
    }
    let answers = requests.join_all().await;
    assert!(answers.iter().all(Result::is_ok));
    assert_eq!(most_open.load(Ordering::Relaxed), 6);
}

#[tokio::test]
async fn an_answer_that_is_no_json_is_a_decoding_error_that_quotes_nothing() {
    for body in [
        "<html>sign in</html>",
        "",
        r#"{"version":"#,
        r#"{"version":{"secret":1}}"#,
        "[]",
    ] {
        let server = server(move |_| (200, body.to_owned())).await;
        let rig = Rig::new();
        let error = rig.client(&server.uri()).server_version().await.unwrap_err();
        let text = error.to_string();
        assert!(text.starts_with("Could not decode Gitea response: version: "), "{text}");
        assert!(!text.contains("secret") && !text.contains("sign in"), "{text}");
        assert_eq!(rig.pauses(), []);
    }
}

/// `ForgeRequestMetricsTests`: each attempt counts, also one that nothing answered.
#[tokio::test]
async fn each_request_is_counted_by_what_came_back() {
    let rig = Rig::new();
    let recorder = Recorder::of(rig.services.log.telemetry(), Options::default());
    let server = recovering(vec![ResponseTemplate::new(503)]).await;
    rig.client(&server.uri()).server_version().await.unwrap();
    // Nobody listens there.
    rig.client("https://127.0.0.1:1").server_version().await.unwrap_err();
    let counted = recorder.read().counted(Counter::ForgeRequests);
    let classes = counted.iter().map(|request| request[attribute::STATUS_CLASS].as_str());
    assert_eq!(classes.collect::<Vec<_>>(), ["5xx", "2xx", "error", "error", "error"]);
    assert!(counted.iter().all(|request| request[attribute::FORGE] == "gitea"));
}
