//! Signing a machine in, against a scripted server.

use std::collections::VecDeque;
use std::sync::Mutex;
use std::time::Duration;

use kinhin_domain::CategorizedError as _;
use kinhin_forges::ForgeHttp;
use kinhin_forges::relay::{DeviceSignIn, PendingSignIn, RelayError, RelayServer, SignedIn};
use serde_json::{Value, json};
use wiremock::MockServer;

use crate::contract::Contract;
use crate::relay::host;
use crate::support::{Rig, requests, server};

const CODE: &str = r#"{"device_code":"dev-0123456789abcdef","user_code":"ABCD-1234","expires_in":600,"interval":5,
    "verification_uri":"https://relay.example.com/device"}"#;
const APPROVED: &str = r#"{"access_token":"session-0123456789abcdef"}"#;
const CLAIMED: &str = r#"{"machine":{"id":"m-1","name":"Mini"},"token":"tok-0123456789abcdef",
    "workspaces":[{"name":"Acme"},{"id":"nameless"}]}"#;

/// A server that gives `code`, then one of `polls` after another, and `claim`.
async fn relay(code: (u16, &str), polls: &[(u16, &str)], claim: (u16, &str)) -> MockServer {
    let owned = |(status, body): (u16, &str)| (status, body.to_owned());
    let (code, claim) = (owned(code), owned(claim));
    let polls: Mutex<VecDeque<_>> = Mutex::new(polls.iter().copied().map(owned).collect());
    server(move |request| match request {
        "POST /api/auth/device/code" => code.clone(),
        "POST /api/auth/device/token" => polls.lock().unwrap().pop_front().unwrap(),
        "POST /api/machines/claim" => claim.clone(),
        _ => (404, "<html>".to_owned()),
    })
    .await
}

async fn start(rig: &Rig, address: &str) -> Result<PendingSignIn, RelayError> {
    let http = ForgeHttp::new(rig.services.clone()).unwrap();
    let server = RelayServer::new(Some(address), false, &*rig.services.redactor).unwrap();
    DeviceSignIn::new(http, server, host()).start("My Mac", "0.2.0").await
}

async fn sign_in(rig: &Rig, server: &MockServer) -> Result<SignedIn, RelayError> {
    start(rig, &server.uri()).await?.finish().await
}

fn failure(result: Result<SignedIn, RelayError>) -> String {
    let error = result.unwrap_err();
    assert!(!format!("{error} {error:?}").contains("0123456789abcdef"), "{error:?}");
    format!("{:?}: {error}", error.category())
}

#[tokio::test]
async fn a_person_approves_the_code_and_the_machine_gets_its_token() {
    let pending = (400, r#"{"error":"authorization_pending"}"#);
    let slow_down = (400, r#"{"error":"slow_down"}"#);
    let polls = [pending, slow_down, (502, "<html>"), (200, APPROVED)];
    let server = relay((200, CODE), &polls, (200, CLAIMED)).await;
    let rig = Rig::new();
    let waiting = start(&rig, &server.uri()).await.unwrap();
    assert_eq!(waiting.user_code(), "ABCD-1234");
    assert_eq!(
        waiting.link(),
        "https://relay.example.com/device?user_code=ABCD-1234&name=My+Mac"
    );
    let signed_in = waiting.finish().await.unwrap();
    assert_eq!(
        (signed_in.machine_name.as_str(), signed_in.workspaces),
        ("Mini", vec!["Acme".to_owned()])
    );
    assert_eq!(rig.pauses(), [5, 5, 10, 10].map(Duration::from_secs));
    assert!(rig.services.redactor.finds_known("tok-0123456789abcdef"));

    // What the server got is what its contract asks for.
    let contract = Contract::load();
    let received = server.received_requests().await.unwrap();
    for (request, schema) in [(1, "DeviceCodeBody"), (2, "DeviceTokenBody"), (6, "ClaimBody")] {
        let body: Value = serde_json::from_slice(&received[request].body).unwrap();
        assert_eq!(contract.problems(&body, schema), Vec::<String>::new(), "{body}");
    }
    let claim: Value = serde_json::from_slice(&received[6].body).unwrap();
    assert_eq!(
        claim,
        json!({"deviceCode": "dev-0123456789abcdef", "os": "macos", "arch": "arm64"})
    );
    assert_eq!(received[6].headers["authorization"], "Bearer session-0123456789abcdef");
    assert!(received[2].headers.get("authorization").is_none());
}

#[tokio::test]
async fn an_older_server_is_understood() {
    let code = r#"{"device_code":"dev-0123456789abcdef","user_code":"A","expires_in":600,
        "verification_uri_complete":"https://r.example.com/?user_code=A"}"#;
    let claimed = r#"{"machine":{"id":"m-1","name":"Mini"},"token":"t","workspace":{"name":"Solo"}}"#;
    let server = relay((200, code), &[(200, APPROVED)], (200, claimed)).await;
    let rig = Rig::new();
    let waiting = start(&rig, &server.uri()).await.unwrap();
    assert_eq!(waiting.link(), "https://r.example.com/?user_code=A&name=My+Mac");
    assert_eq!(waiting.finish().await.unwrap().workspaces, ["Solo"]);
    assert_eq!(rig.pauses(), [Duration::from_secs(5)]);
}

#[tokio::test]
async fn a_server_that_gives_no_code_says_why() {
    let message = r#"{"error":{"code":"closed","message":"No sign-ups."}}"#;
    for (answer, expected) in [
        (
            (403, message),
            "Auth: Kinhin Relay would not start a sign-in: No sign-ups (closed)",
        ),
        (
            (403, r#"{"error":{"message":"No."}}"#),
            "Auth: Kinhin Relay would not start a sign-in: No",
        ),
        (
            (400, r#"{"error":"x","error_description":"Not now"}"#),
            "Auth: Kinhin Relay would not start a sign-in: Not now",
        ),
        (
            (500, "<html>"),
            "Auth: Kinhin Relay would not start a sign-in: HTTP 500",
        ),
        (
            (200, "{}"),
            "Runtime: Kinhin Relay sent an unexpected response (sign-in code)",
        ),
    ] {
        let server = relay(answer, &[], (200, CLAIMED)).await;
        assert_eq!(failure(sign_in(&Rig::new(), &server).await), expected);
    }
}

#[tokio::test]
async fn a_code_that_cannot_be_used_is_refused() {
    let good: Value = serde_json::from_str(CODE).unwrap();
    for (key, value) in [
        ("device_code", json!("")),
        ("user_code", json!(null)),
        ("verification_uri", json!("javascript:alert(1)")),
        ("verification_uri", json!("device")),
        ("verification_uri", json!(null)),
        ("expires_in", json!(0)),
        ("expires_in", json!(-5)),
        ("expires_in", json!("soon")),
    ] {
        let mut code = good.clone();
        code[key] = value;
        let server = relay((200, &code.to_string()), &[], (200, CLAIMED)).await;
        let expected = "Runtime: Kinhin Relay sent an unexpected response (sign-in code)";
        assert_eq!(failure(sign_in(&Rig::new(), &server).await), expected, "{code}");
    }
}

#[tokio::test]
async fn a_sign_in_ends_when_nobody_approves_it() {
    for (poll, expected) in [
        (
            (400, r#"{"error":"access_denied"}"#),
            "Auth: The sign-in was denied in the browser.",
        ),
        (
            (400, r#"{"error":"expired_token"}"#),
            "Auth: The sign-in code expired before it was approved. Run kinhin auth relay again.",
        ),
        (
            (400, r#"{"error":"invalid_client","error_description":"Who?"}"#),
            "Auth: Kinhin Relay would not start a sign-in: Who?",
        ),
        (
            (200, "{}"),
            "Runtime: Kinhin Relay sent an unexpected response (no access token)",
        ),
    ] {
        let server = relay((200, CODE), &[poll], (200, CLAIMED)).await;
        assert_eq!(failure(sign_in(&Rig::new(), &server).await), expected);
    }
}

#[tokio::test]
async fn a_server_that_is_gone_for_a_while_is_asked_until_the_code_expires() {
    let server = relay((200, CODE), &[], (200, CLAIMED)).await;
    let rig = Rig::new();
    let waiting = start(&rig, &server.uri()).await.unwrap();
    drop(server);
    let error = waiting.finish().await.unwrap_err();
    assert_eq!(error, RelayError::SignInExpired);
    assert_eq!(rig.pauses().len(), 120);
}

#[tokio::test]
async fn a_machine_that_is_not_taken_has_no_token() {
    let unusable = r#"{"machine":{"id":"a/b","name":"Mini"},"token":"t"}"#;
    for (claim, expected) in [
        (
            (409, r#"{"error":{"message":"Too many machines.","code":"full"}}"#),
            "Auth: Kinhin Relay approved the sign-in but would not enroll this machine: Too many machines (full)",
        ),
        (
            (200, r#"{"token":"t"}"#),
            "Auth: Kinhin Relay approved the sign-in but would not enroll this machine: it sent an unexpected response",
        ),
        (
            (200, unusable),
            "Config: 'a/b' is not a Kinhin Relay machine id. Sign this machine in again: kinhin auth relay",
        ),
    ] {
        let server = relay((200, CODE), &[(200, APPROVED)], claim).await;
        assert_eq!(failure(sign_in(&Rig::new(), &server).await), expected);
    }
}

#[tokio::test]
async fn a_server_that_needs_a_newer_kinhin_gives_no_code() {
    let document = r#"{"info":{"x-clients":{"kinhin":{"min":"0.3.0"}}}}"#;
    let server = server(|_| (200, document.to_owned())).await;
    let expected = "Runtime: Kinhin Relay needs kinhin 0.3.0 or later; this is 0.2.0. Update kinhin (kinhin update) to \
        take Relay jobs again.";
    assert_eq!(failure(sign_in(&Rig::new(), &server).await), expected);
    assert_eq!(requests(&server).await, ["GET /api/openapi.json"]);
}

#[tokio::test]
async fn an_answer_that_never_ends_is_not_read() {
    let endless = " ".repeat((1 << 20) + 1);
    let endless = (200, endless.as_str());
    for (code, poll, claim) in [
        (endless, (200, APPROVED), (200, CLAIMED)),
        ((200, CODE), endless, (200, CLAIMED)),
        ((200, CODE), (200, APPROVED), endless),
    ] {
        let server = relay(code, &[poll], claim).await;
        let expected = "Runtime: Kinhin Relay sent an unexpected response (too large)";
        assert_eq!(failure(sign_in(&Rig::new(), &server).await), expected);
    }
}

#[tokio::test]
async fn without_a_server_there_is_no_code() {
    let error = start(&Rig::new(), "http://127.0.0.1:1")
        .await
        .err()
        .unwrap()
        .to_string();
    assert!(error.starts_with("Kinhin Relay did not answer: "), "{error}");
}
