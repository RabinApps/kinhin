//! `alerts`. `AlertsCommandTests` and `AlertDeliveryTests`.

use std::sync::atomic::Ordering;

use tokio::sync::mpsc;
use wiremock::matchers::{header, method, path};
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::world::World;

const SECRET: &str = "a-secret-token";
const NOTE: &str = "note: alerts.enabled is false, so the daemon sends nothing until you turn it on\n";

fn with_webhooks(is_enabled: bool, webhooks: &str) -> World {
    let world = World::new();
    let config = format!(
        "accounts: []\ndocker: {{image: runner}}\nruntimes: {{default: docker, tart: {{enabled: false}}}}\n\
         alerts: {{enabled: {is_enabled}, webhooks: [{webhooks}]}}\n"
    );
    world.write("config.yaml", &config);
    world
}

#[tokio::test]
async fn every_webhook_gets_a_test_message() {
    let server = MockServer::start().await;
    let takes = Mock::given(method("POST")).and(path("/ops/s3cr3t"));
    let takes = takes.and(header("authorization", format!("Bearer {SECRET}").as_str()));
    takes.respond_with(ResponseTemplate::new(200)).mount(&server).await;
    let uri = server.uri();
    let ops = format!("{{name: ops, url: '{uri}/ops/s3cr3t', headers_keychain: ops, events: [disk]}}");
    let mut world = with_webhooks(false, &ops);
    world.set("KINHIN_TOKEN_ALERTS_OPS", SECRET);
    let sent = world.run(&["alerts", "test"]).await;
    let line = "test alert sent to ops (http://127.0.0.1)\n";
    assert_eq!(
        (sent.code, sent.stdout, sent.stderr.as_str()),
        (0, format!("{line}{NOTE}"), "")
    );
    let requests = server.received_requests().await.unwrap();
    let body = String::from_utf8(requests[0].body.clone()).unwrap();
    assert!(
        body.contains("test alert from kinhin") && body.contains(r#""source":"test""#),
        "{body}"
    );

    // All are tried, and one that fails is a failure.
    let phone = format!("{{name: phone, url: '{uri}/phone'}}");
    let mut world = with_webhooks(true, &format!("{phone}, {ops}"));
    world.set("KINHIN_TOKEN_ALERTS_OPS", SECRET);
    let failed = world.run(&["alerts", "test"]).await;
    let text = format!("kinhin: phone: the alert endpoint answered HTTP 404\n{line}");
    assert_eq!((failed.code, failed.stdout.as_str(), failed.stderr), (4, "", text));
    let only = world.run(&["alerts", "test", "--webhook", "ops"]).await;
    assert_eq!((only.code, only.stdout.as_str()), (0, line));
}

#[tokio::test]
async fn a_test_needs_a_webhook() {
    let missing = World::new().run(&["alerts", "test"]).await;
    assert_eq!(missing.code, 3);
    assert!(missing.stderr.contains("config not found"), "{missing:?}");
    let none = with_webhooks(false, "").run(&["alerts", "test"]).await;
    let text = "kinhin: no alert webhook is configured (alerts.webhooks in the config; see docs/alerts.md)\n";
    assert_eq!((none.code, none.stderr.as_str()), (3, text));
    let two = "{name: a, url: 'https://h.example.com/a'}, {name: b, url: 'https://h.example.com/b'}";
    let unknown = with_webhooks(true, two)
        .run(&["alerts", "test", "--webhook", "c"])
        .await;
    let text = "kinhin: no alert webhook named 'c' (configured: a, b)\n";
    assert_eq!((unknown.code, unknown.stderr.as_str()), (3, text));
}

#[tokio::test]
async fn a_token_is_typed_without_being_shown() {
    let mut world = World::new();
    world.is_interactive = true;
    world.answers = format!("  {SECRET}  \n");
    let stored = world.run(&["alerts", "set-token", "ops"]).await;
    let text = "Paste the token for 'ops' (input hidden), then press Enter:\n\nalert token 'ops' stored in memory, until \
                this process ends; point the webhook's headers_keychain at it\n";
    assert_eq!(
        (stored.code, stored.stdout.as_str(), stored.stderr.as_str()),
        (0, text, "")
    );
    assert!(
        !world.is_hidden.as_ref().unwrap().load(Ordering::SeqCst),
        "it shows what is typed again"
    );
    assert!(!world.log.text().contains(SECRET));

    // A script needs no prompt.
    world.is_interactive = false;
    let stored = world.run(&["alerts", "set-token", "ops", "--token-stdin"]).await;
    assert!(stored.stdout.starts_with("alert token 'ops' stored in "), "{stored:?}");
}

#[tokio::test]
async fn a_token_that_cannot_be_hidden_is_not_asked_for() {
    let mut world = World::new();
    world.is_interactive = true;
    world.is_hidden = None;
    world.answers = SECRET.to_owned();
    let refused = world.run(&["alerts", "set-token", "ops"]).await;
    assert_eq!((refused.code, refused.stdout.as_str()), (2, ""));
    assert!(refused.stderr.contains("--token-stdin"), "{refused:?}");
    // Whoever says so wants it all the same.
    let stored = world.run(&["alerts", "set-token", "ops", "--token-stdin"]).await;
    assert_eq!(stored.code, 0);
}

#[tokio::test]
async fn only_a_token_is_stored() {
    let mut world = World::new();
    for (typed, why) in [
        ("", "kinhin: no token entered\n".to_owned()),
        (" \n", "kinhin: no token entered\n".to_owned()),
        // It never ends.
        (&*"x".repeat(1024 * 1024), "kinhin: no token entered\n".to_owned()),
        (
            "two words",
            "kinhin: the token has a space or a line break in it. Copy it again\n".to_owned(),
        ),
    ] {
        world.answers = typed.to_owned();
        let refused = world.run(&["alerts", "set-token", "ops", "--token-stdin"]).await;
        assert_eq!((refused.code, refused.stdout.as_str(), refused.stderr), (5, "", why));
    }
    let refused = world.run(&["alerts", "set-token", "a b"]).await;
    assert_eq!(refused.code, 2);
    assert!(
        refused.stderr.contains("'a b' cannot be a headers_keychain"),
        "{refused:?}"
    );
    world.is_deaf = true;
    let deaf = world.run(&["alerts", "set-token", "ops"]).await;
    assert!(deaf.stderr.contains("cannot listen for signals"), "{deaf:?}");
}

/// A Ctrl-C at the prompt. The terminal has to show again what is typed.
#[tokio::test]
async fn an_interrupt_stores_nothing() {
    let mut world = World::new();
    world.is_interactive = true;
    world.answers = SECRET.to_owned();
    let (ask, asked) = mpsc::unbounded_channel();
    ask.send(()).unwrap();
    *world.interrupts.lock().unwrap() = Some(asked);
    let ended = world.run(&["alerts", "set-token", "ops"]).await;
    assert_eq!(ended.code, 130);
    assert_eq!(ended.stderr, "cancelled — nothing was stored\n");
    assert!(!world.is_hidden.as_ref().unwrap().load(Ordering::SeqCst));
}
