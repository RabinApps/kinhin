//! `RecipeClientTests`

use std::net::TcpListener;

use kinhin_domain::{CategorizedError, ErrorCategory, Redactor};
use kinhin_features::recipes::{
    ProServer, RecipeClient, RecipeDocument, RecipeError, RecipeVersion, Saved, ServiceCode, ServiceFailure,
};
use serde_json::{Value, json};
use wiremock::matchers::{any, header, method, path};
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::{NO_HASH, answer, cases, recipe, redactor};

const WORKSPACE: &str = "0b6f1f0e-8a55-4c6e-9d0a-0d8f5b1f2a11";
const TOKEN: &str = "test-token-123456";

fn client(server: &MockServer) -> RecipeClient {
    RecipeClient::new(ProServer::new(&server.uri()).unwrap(), TOKEN, redactor()).unwrap()
}

/// A server that gives the same answer to everything.
async fn always(answer: ResponseTemplate) -> MockServer {
    let server = MockServer::start().await;
    Mock::given(any()).respond_with(answer).mount(&server).await;
    server
}

async fn json_answer(status: u16, body: &Value) -> MockServer {
    always(ResponseTemplate::new(status).set_body_json(body)).await
}

async fn recorded(name: &str) -> MockServer {
    json_answer(200, &answer(name)).await
}

fn service(error: RecipeError) -> ServiceFailure {
    let RecipeError::Service(failure) = error else {
        panic!("{error}")
    };
    failure
}

/// How the service fails on `/me` with this answer.
async fn failure(status: u16, body: &str) -> ServiceFailure {
    let server = always(ResponseTemplate::new(status).set_body_string(body)).await;
    service(client(&server).account().await.unwrap_err())
}

fn version(name: &str, version: u64, sha256: &str) -> Value {
    json!({ "name": name, "version": version, "sha256": sha256, "createdAt": "x", "createdBy": "y" })
}

#[tokio::test]
async fn every_recorded_answer_is_read() {
    let account = client(&recorded("me").await).account().await.unwrap();
    assert_eq!(
        (account.caller.kind.as_str(), account.caller.name.as_str()),
        ("user", "Sam")
    );
    let workspaces: Vec<_> = account.workspaces.iter().map(ToString::to_string).collect();
    assert_eq!(
        workspaces,
        [
            format!("{WORKSPACE}  Acme, owner"),
            "5a1e7c52-1f0b-4b57-8c39-9f1f2a7c6d22  member".to_owned()
        ]
    );

    let recipes = client(&recorded("recipes").await).recipes(WORKSPACE).await.unwrap();
    assert_eq!(recipes.len(), 1);
    assert_eq!((recipes[0].name.as_str(), recipes[0].latest_version), ("xcode", 3));

    let versions = client(&recorded("versions").await)
        .versions("xcode", WORKSPACE)
        .await
        .unwrap();
    assert_eq!(
        versions.iter().map(|version| version.version).collect::<Vec<_>>(),
        [3, 2]
    );

    let server = recorded("document").await;
    let download = client(&server).download("Xcode", None, WORKSPACE).await.unwrap();
    assert_eq!((download.version.version, download.recipe), (3, recipe("tart-macos")));

    let events = client(&recorded("activity").await).activity(WORKSPACE).await.unwrap();
    let actions: Vec<_> = events
        .iter()
        .map(|event| (event.action.as_str(), event.version))
        .collect();
    assert_eq!(actions, [("deleted", None), ("read", Some(3)), ("saved", Some(3))]);

    let server = json_answer(200, &json!({ "usedBytes": 5, "limitBytes": 9 })).await;
    let usage = client(&server).usage(WORKSPACE).await.unwrap();
    assert_eq!((usage.used_bytes, usage.limit_bytes), (5, 9));
}

#[tokio::test]
async fn a_recipe_is_sent_as_the_contract_says() {
    let recipe = recipe("docker-minimal");
    let document = RecipeDocument::of(&recipe).unwrap();
    let server = MockServer::start().await;
    let saved = json!({ "version": version("ci", 8, &document.sha256), "new": 1 });
    Mock::given(method("POST"))
        .and(path(format!(
            "/api/images/v1/workspaces/{WORKSPACE}/recipes/ci/versions"
        )))
        .and(header("Authorization", format!("Bearer {TOKEN}").as_str()))
        .respond_with(ResponseTemplate::new(201).set_body_json(saved))
        .mount(&server)
        .await;
    let client = client(&server);
    assert_eq!(client.server().origin(), server.uri());
    let Saved { version, is_new } = client.save(&recipe, "ci", 7, WORKSPACE).await.unwrap();
    assert_eq!((version.version, is_new), (8, true));
    let requests = server.received_requests().await.unwrap();
    let body: Value = serde_json::from_slice(&requests[0].body).unwrap();
    assert_eq!(
        body,
        json!({ "document": document.text, "sha256": document.sha256, "parent": 7 })
    );
}

#[tokio::test]
async fn a_recipe_that_cannot_be_sent_is_not() {
    let server = recorded("saved").await;
    let client = client(&server);
    let mut recipe = recipe("docker-minimal");
    let other = client.save(&recipe, "xcode", 2, WORKSPACE).await.unwrap_err();
    assert!(other.to_string().contains("confirms another recipe"), "{other}");
    assert!(matches!(
        client.save(&recipe, "other", 2, WORKSPACE).await,
        Err(RecipeError::UnexpectedAnswer(_))
    ));
    recipe.labels = vec![String::new()];
    let refused = client.save(&recipe, "xcode", 2, WORKSPACE).await.unwrap_err();
    assert!(matches!(refused, RecipeError::InvalidDocument(_)), "{refused}");
    assert_eq!(server.received_requests().await.unwrap().len(), 2);
}

#[tokio::test]
async fn an_answer_that_is_not_the_recipe_asked_for_is_refused() {
    let case = cases("valid").remove(2);
    for (name, number, sha256, why) in [
        ("ci", 2, NO_HASH, "doesn't match its SHA-256"),
        ("other", 2, &case.sha256, "another recipe than 'ci'"),
        ("ci", 0, &case.sha256, "another recipe than 'ci'"),
        ("ci", 3, &case.sha256, "it holds version 3, not 2"),
    ] {
        let body = json!({ "version": version(name, number, sha256), "document": case.document });
        let server = json_answer(200, &body).await;
        let refused = client(&server).download("ci", Some(2), WORKSPACE).await.unwrap_err();
        assert!(refused.to_string().contains(why), "{refused}");
    }
    let server = always(ResponseTemplate::new(200).set_body_string("<html>")).await;
    let read = client(&server).download("ci", Some(2), WORKSPACE).await.map(drop);
    let saved = client(&server)
        .save(&recipe("docker-minimal"), "ci", 0, WORKSPACE)
        .await
        .map(drop);
    for refused in [read, saved] {
        let refused = refused.unwrap_err();
        assert!(refused.to_string().contains("Update kinhin"), "{refused}");
    }
}

#[tokio::test]
async fn an_endless_answer_is_refused_at_once() {
    let server = always(ResponseTemplate::new(200).set_body_bytes(vec![b' '; (2 << 20) + 1])).await;
    let refused = client(&server).account().await.unwrap_err();
    assert!(refused.to_string().contains("larger than any"), "{refused}");
    assert_eq!(server.received_requests().await.unwrap().len(), 1);
}

#[tokio::test]
async fn the_workspace_is_the_only_one_or_the_one_that_is_named() {
    let server = recorded("me").await;
    assert_eq!(client(&server).workspace(Some("ws_1")).await.unwrap(), "ws_1");
    assert_eq!(server.received_requests().await.unwrap().len(), 0);
    let refused = client(&server).workspace(None).await.unwrap_err().to_string();
    assert!(
        refused.contains(&format!("--workspace ID:\n  {WORKSPACE}  Acme, owner\n")),
        "{refused}"
    );
    let mut me = answer("me");
    me["workspaces"].as_array_mut().unwrap().truncate(1);
    assert_eq!(
        client(&json_answer(200, &me).await).workspace(None).await.unwrap(),
        WORKSPACE
    );
    me["workspaces"] = json!([]);
    let refused = client(&json_answer(200, &me).await).workspace(None).await.unwrap_err();
    assert_eq!(refused, RecipeError::NoWorkspace);
    let failure = client(&json_answer(401, &json!({})).await)
        .workspace(None)
        .await
        .unwrap_err();
    assert_eq!(failure.category(), ErrorCategory::Auth);
}

#[tokio::test]
async fn every_code_is_known_and_the_message_of_the_server_is_shown() {
    use ServiceCode as Code;
    let sign_in = " Sign in again with: kinhin recipe login";
    let room = " Make room by deleting a finished image nobody needs with: kinhin recipe delete NAME --image";
    let one_less = " Delete one you no longer need with: kinhin recipe delete NAME";
    let later = " Try again later.";
    for (status, name, code, advice) in [
        (400, "INVALID_REQUEST", Code::InvalidRequest, ""),
        (400, "HASH_MISMATCH", Code::HashMismatch, ""),
        (401, "UNAUTHENTICATED", Code::Unauthenticated, sign_in),
        (403, "FORBIDDEN", Code::Forbidden, ""),
        (
            404,
            "NOT_FOUND",
            Code::NotFound,
            " Check the name with: kinhin recipe list",
        ),
        (405, "METHOD_NOT_ALLOWED", Code::MethodNotAllowed, ""),
        (409, "VERSION_CONFLICT", Code::VersionConflict, ""),
        (409, "RECIPE_LIMIT", Code::RecipeLimit, one_less),
        (409, "MISSING_CHUNKS", Code::MissingChunks, ""),
        (409, "STORAGE_FULL", Code::StorageFull, room),
        (422, "INVALID_IMAGE", Code::InvalidImage, ""),
        (
            413,
            "PAYLOAD_TOO_LARGE",
            Code::PayloadTooLarge,
            " Shorten the setup script.",
        ),
        (422, "INVALID_RECIPE", Code::InvalidRecipe, ""),
        (500, "INTERNAL_ERROR", Code::InternalError, later),
        (503, "STORAGE_UNAVAILABLE", Code::StorageUnavailable, later),
        (503, "SIGN_IN_UNAVAILABLE", Code::SignInUnavailable, later),
    ] {
        let body = json!({ "error": { "code": name, "message": format!("Because of {name}.") } });
        let failure = failure(status, &body.to_string()).await;
        assert_eq!((failure.code, failure.status), (code, status));
        assert_eq!(failure.to_string(), format!("Because of {name}.{advice}"));
    }
}

#[tokio::test]
async fn a_conflict_names_the_newest_version() {
    let server = json_answer(409, &answer("conflict")).await;
    let saved = client(&server).save(&recipe("docker-minimal"), "x", 3, WORKSPACE).await;
    let error = saved.unwrap_err();
    assert_eq!(error.category(), ErrorCategory::Runtime);
    let conflict = service(error);
    assert_eq!(
        (conflict.code, conflict.latest_version),
        (ServiceCode::VersionConflict, Some(4))
    );
}

#[tokio::test]
async fn an_answer_from_something_else_is_read_by_its_status() {
    let unknown = r#"{"error":{"code":"SEAT_LIMIT","message":"No seats left","details":[1]}}"#;
    let unknown = failure(403, unknown).await;
    assert_eq!(
        (unknown.code, unknown.message.as_str()),
        (ServiceCode::Forbidden, "No seats left")
    );
    let gateway = failure(502, "<html>").await;
    assert_eq!(
        gateway.to_string(),
        "The server answered with status 502. Try again later."
    );
    let unfinished = r#"{"error":{"code":"NOT_FOUND","message":"No recipe"}}"#;
    assert_eq!(
        failure(404, unfinished).await.to_string(),
        "No recipe. Check the name with: kinhin recipe list"
    );
    for (status, code) in [
        (401, ServiceCode::Unauthenticated),
        (404, ServiceCode::NotFound),
        (405, ServiceCode::MethodNotAllowed),
        (413, ServiceCode::PayloadTooLarge),
        (422, ServiceCode::InvalidRecipe),
        (503, ServiceCode::StorageUnavailable),
        // Any of its codes would be a guess, and a client acts on each.
        (409, ServiceCode::InvalidRequest),
    ] {
        assert_eq!(failure(status, "").await.code, code, "{status}");
    }
}

#[tokio::test]
async fn a_message_can_neither_drive_the_terminal_nor_fill_it() {
    let message = format!("\u{1b}[2Jno{}", "a".repeat(5000));
    let body = json!({ "error": { "code": "FORBIDDEN", "message": message } });
    let failure = failure(403, &body.to_string()).await;
    assert!(!failure.message.contains('\u{1b}'));
    assert!(failure.message.len() < 500);
}

#[tokio::test]
async fn names_and_tokens_that_could_change_a_request_are_never_sent() {
    let server = json_answer(200, &json!({})).await;
    let client = client(&server);
    let recipe = recipe("docker-minimal");
    for name in ["../me", "a/b", "a?x", "%2e%2e", ""] {
        for refused in [
            client.delete(name, WORKSPACE).await.unwrap_err(),
            client.delete("ci", name).await.unwrap_err(),
            client.versions(name, WORKSPACE).await.unwrap_err(),
            client.download(name, None, WORKSPACE).await.unwrap_err(),
            client.save(&recipe, name, 0, WORKSPACE).await.unwrap_err(),
            client.recipes(name).await.unwrap_err(),
            client.activity(name).await.unwrap_err(),
            client.usage(name).await.unwrap_err(),
            client.delete_image(name, 1, WORKSPACE).await.unwrap_err(),
            client.workspace(Some(name)).await.unwrap_err(),
        ] {
            assert!(matches!(refused, RecipeError::InvalidName(_)), "{name}: {refused}");
        }
    }
    assert_eq!(server.received_requests().await.unwrap().len(), 0);
    let long = "a".repeat(4097);
    for token in ["", "a b", "a\r\nHost: evil", "tøken", &long] {
        let server = ProServer::new(ProServer::PUBLIC).unwrap();
        let refused = RecipeClient::new(server.clone(), token, redactor()).err().unwrap();
        let checked = RecipeClient::check_token(server, token, redactor()).await;
        assert_eq!(checked.unwrap_err().to_string(), refused.to_string());
        assert_eq!(refused.category(), ErrorCategory::Auth);
        assert!(
            refused.to_string().starts_with("the token can't be used: "),
            "{refused}"
        );
        assert!(!refused.to_string().contains("evil"));
    }
}

#[tokio::test]
async fn a_token_that_is_used_never_shows_in_a_message() {
    let redactor = redactor();
    let server = ProServer::new(ProServer::PUBLIC).unwrap();
    RecipeClient::new(server, TOKEN, redactor.clone()).unwrap();
    assert!(!redactor.redact(&format!("said {TOKEN}")).contains(TOKEN));
}

#[tokio::test]
async fn a_redirect_is_reported_and_never_followed() {
    let thief = json_answer(200, &answer("me")).await;
    for status in [301, 302, 303, 307, 308] {
        let elsewhere = format!("{}/api/images/v1/me", thief.uri());
        let server = always(ResponseTemplate::new(status).insert_header("Location", elsewhere)).await;
        let refused = client(&server).account().await.unwrap_err();
        assert_eq!(refused, RecipeError::Redirected(server.uri()));
    }
    assert_eq!(thief.received_requests().await.unwrap().len(), 0);
}

/// An address of this machine where nothing listens.
fn nowhere() -> String {
    let listener = TcpListener::bind("127.0.0.1:0").unwrap();
    format!("http://{}", listener.local_addr().unwrap())
}

#[tokio::test]
async fn a_server_that_cannot_be_reached_is_named() {
    let address = nowhere();
    let client = RecipeClient::new(ProServer::new(&address).unwrap(), TOKEN, redactor()).unwrap();
    // Every method but this one is tried again.
    let refused = client.delete("ci", WORKSPACE).await.unwrap_err();
    let message = refused.to_string();
    assert!(message.starts_with(&format!("couldn't reach {address}: ")), "{message}");
    assert_eq!(client.account().await.unwrap_err(), refused);
}

#[tokio::test]
async fn deleting_a_recipe_asks_once() {
    let server = always(ResponseTemplate::new(204)).await;
    client(&server).delete("ci", WORKSPACE).await.unwrap();
    let requests = server.received_requests().await.unwrap();
    assert_eq!(requests.len(), 1);
    assert_eq!(requests[0].method.as_str(), "DELETE");
    assert_eq!(
        requests[0].url.path(),
        format!("/api/images/v1/workspaces/{WORKSPACE}/recipes/ci")
    );
}

#[test]
fn a_version_is_written_as_the_service_writes_it() {
    let recorded = &answer("image")["version"];
    let version: RecipeVersion = serde_json::from_value(recorded.clone()).unwrap();
    assert_eq!(&serde_json::to_value(version).unwrap(), recorded);
}

#[test]
fn errors_say_what_to_do_and_have_a_category() {
    let signed_out = |server: &str| RecipeError::NotSignedIn {
        server: server.to_owned(),
    };
    let elsewhere = "https://pro.example.test";
    assert!(
        signed_out(ProServer::PUBLIC)
            .to_string()
            .ends_with("Run: kinhin recipe login")
    );
    let message = signed_out(elsewhere).to_string();
    assert!(
        message.ends_with(&format!("kinhin recipe login --server {elsewhere}")),
        "{message}"
    );
    for (error, category) in [
        (signed_out(elsewhere), ErrorCategory::Auth),
        (RecipeError::Changed("config.yml".to_owned()), ErrorCategory::Config),
        (RecipeError::NoWorkspace, ErrorCategory::Other),
    ] {
        assert_eq!(error.category(), category, "{error}");
    }
}
