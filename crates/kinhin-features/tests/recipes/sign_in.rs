//! Signing in with the browser, against a Relay that gives its answers in order.

use std::io::{Read, Write};
use std::net::TcpListener;
use std::thread;

use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_features::recipes::{ProServer, RecipeError, SignIn, SignInRequest};
use serde_json::{Value, json};
use wiremock::matchers::{body_partial_json, header, path};
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::redactor;

struct Relay {
    server: MockServer,
    sign_in: SignIn,
}

impl Relay {
    async fn new() -> Self {
        let server = MockServer::start().await;
        let sign_in = SignIn::new(ProServer::new(&server.uri()).unwrap(), redactor()).unwrap();
        Self { server, sign_in }
    }

    /// A Relay whose answer to the first question is `code`.
    async fn with_code(status: u16, code: &Value) -> Self {
        let relay = Self::new().await;
        relay.answer("device/code", status, code.to_string()).await;
        relay
    }

    /// The next answer for `route`; the ones before it come first.
    async fn answer(&self, route: &str, status: u16, body: String) {
        Mock::given(path(format!("/api/auth/{route}")))
            .and(body_partial_json(if route.starts_with("device") {
                json!({ "client_id": "kinhin-pro" })
            } else {
                json!({})
            }))
            .respond_with(ResponseTemplate::new(status).set_body_string(body))
            .up_to_n_times(1)
            .mount(&self.server)
            .await;
    }

    async fn started(answers: &[(u16, &str)], lasts: u64) -> (Self, SignInRequest) {
        let relay = Self::new().await;
        let mut code = code(&relay.server.uri());
        code["expires_in"] = json!(lasts);
        relay.answer("device/code", 200, code.to_string()).await;
        for (status, body) in answers {
            relay.answer("device/token", *status, (*body).to_owned()).await;
        }
        let request = relay.sign_in.start().await.unwrap();
        (relay, request)
    }
}

fn code(site: &str) -> Value {
    json!({
        "device_code": "device-secret-1234",
        "user_code": "ABCD-1234",
        "verification_uri_complete": format!("{site}/device?user_code=ABCD-1234"),
        "expires_in": 600,
        "interval": 1,
    })
}

const PENDING: (u16, &str) = (400, r#"{"error":"authorization_pending"}"#);
const TOKEN: (u16, &str) = (200, r#"{"access_token":"site-token-1234567","token_type":"Bearer"}"#);

#[tokio::test]
async fn the_token_arrives_once_the_person_approves() {
    let slower = (400, r#"{"error":"slow_down"}"#);
    let (relay, request) = Relay::started(&[PENDING, (502, "<html>"), slower, TOKEN], 600).await;
    assert_eq!(request.user_code, "ABCD-1234");
    assert_eq!(
        request.page.as_str(),
        format!("{}/device?user_code=ABCD-1234", relay.server.uri())
    );
    assert!(!format!("{request:?}").contains("device-secret"));
    let token = relay.sign_in.token(&request).await.unwrap();
    assert_eq!(token.expose(), "site-token-1234567");
}

#[tokio::test]
async fn a_sign_in_that_fails_says_why() {
    for (answer, why) in [
        ((400, r#"{"error":"access_denied"}"#), "refused in the browser"),
        ((400, r#"{"error":"expired_token"}"#), "ran out before it was approved"),
        ((400, r#"{"error":"invalid_grant"}"#), "ran out before it was approved"),
        ((418, "teapot"), "answered with status 418"),
    ] {
        let (relay, request) = Relay::started(&[answer], 600).await;
        let refused = relay.sign_in.token(&request).await.unwrap_err();
        assert_eq!(refused.category(), ErrorCategory::Auth);
        assert!(refused.to_string().contains(why), "{refused}");
    }
    for (answer, why) in [
        ((200, "{}"), "it holds no token"),
        ((200, r#"{"access_token":"a b"}"#), "the token can't be used"),
        ((302, ""), "redirected the request"),
    ] {
        let (relay, request) = Relay::started(&[answer], 600).await;
        let refused = relay.sign_in.token(&request).await.unwrap_err();
        assert!(refused.to_string().contains(why), "{refused}");
    }
}

#[tokio::test]
async fn a_code_that_nobody_approves_runs_out() {
    let (relay, request) = Relay::started(&[PENDING], 1).await;
    let refused = relay.sign_in.token(&request).await.unwrap_err();
    assert!(refused.to_string().contains("ran out before"), "{refused}");
}

#[tokio::test]
async fn a_lost_connection_costs_one_turn() {
    let listener = TcpListener::bind("127.0.0.1:0").unwrap();
    let site = format!("http://{}", listener.local_addr().unwrap());
    let mut code = code(&site);
    code["expires_in"] = json!(1);
    let body = code.to_string();
    // It answers once, and then nobody listens any more.
    let relay = thread::spawn(move || {
        let (mut connection, _) = listener.accept().unwrap();
        let _ = connection.read(&mut [0; 4096]).unwrap();
        let length = body.len();
        write!(
            connection,
            "HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Length: {length}\r\n\r\n{body}"
        )
        .unwrap();
    });
    let sign_in = SignIn::new(ProServer::new(&site).unwrap(), redactor()).unwrap();
    let request = sign_in.start().await.unwrap();
    relay.join().unwrap();
    let refused = sign_in.token(&request).await.unwrap_err();
    assert!(refused.to_string().contains("ran out before"), "{refused}");
}

#[tokio::test]
async fn only_a_page_of_the_relay_is_opened() {
    for page in [
        "https://evil.test/device",
        "http://127.0.0.1.evil.test/device",
        "file:///etc/passwd",
        "device",
    ] {
        let mut code = code("");
        code["verification_uri_complete"] = json!(page);
        let refused = Relay::with_code(200, &code).await.sign_in.start().await.unwrap_err();
        assert!(refused.to_string().contains("on another site"), "{refused}");
    }
}

#[tokio::test]
async fn an_answer_that_cannot_be_used_is_refused() {
    for (field, value) in [
        ("expires_in", json!(0)),
        ("expires_in", json!(3601)),
        ("interval", json!(61)),
        ("user_code", json!("")),
        ("user_code", json!("A".repeat(33))),
        ("user_code", json!("\u{1b}[2J")),
        ("device_code", json!(null)),
    ] {
        let mut code = code("");
        code[field] = value;
        let refused = Relay::with_code(200, &code).await.sign_in.start().await.unwrap_err();
        assert!(
            refused.to_string().contains("isn't a sign-in this version"),
            "{refused}"
        );
    }
    let no_offer = json!({ "error": "invalid_client" });
    for (status, body, why) in [
        (400, no_offer, "doesn't offer sign-in to Kinhin Pro"),
        (503, json!({}), "answered with status 503. Try again later"),
    ] {
        let refused = Relay::with_code(status, &body).await.sign_in.start().await.unwrap_err();
        assert!(refused.to_string().contains(why), "{refused}");
    }
    let relay = Relay::with_code(302, &json!({})).await;
    assert!(matches!(relay.sign_in.start().await, Err(RecipeError::Redirected(_))));
}

#[tokio::test]
async fn signing_out_ends_the_sign_in_at_the_relay() {
    let relay = Relay::new().await;
    Mock::given(path("/api/auth/site/sign-out"))
        .and(header("Authorization", "Bearer site-token-1234567"))
        .respond_with(ResponseTemplate::new(200))
        .up_to_n_times(1)
        .mount(&relay.server)
        .await;
    let sign_out = async || relay.sign_in.sign_out("site-token-1234567").await;
    assert_eq!(sign_out().await, Ok(true));
    relay.answer("site/sign-out", 401, String::new()).await;
    assert_eq!(sign_out().await, Ok(false));
    relay.answer("site/sign-out", 500, String::new()).await;
    let refused = sign_out().await.unwrap_err();
    assert!(refused.to_string().contains("answered with status 500"), "{refused}");
    relay.answer("site/sign-out", 302, String::new()).await;
    assert!(matches!(sign_out().await, Err(RecipeError::Redirected(_))));
    relay.sign_in.sign_out("a b").await.unwrap_err();
}
