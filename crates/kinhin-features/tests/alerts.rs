//! Webhooks, against a server and with one that only remembers. `WebhookSinkTests` and what `FleetEngine+Alerting.swift`
//! does with them.
#![cfg(test)]

use std::io;
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime};

use async_trait::async_trait;
use kinhin_config::{AlertSeverity, Alerts, Webhook, WebhookFormat};
use kinhin_core::clock::Clock;
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{RedactedText, Redactor, Secret};
use kinhin_features::alerts::{Delivery, Error, Event, HttpDelivery, Situation, State, Watch, send_test};
use kinhin_fleet::Alert;
use tokio::task::JoinHandle;
use tokio::time::{Instant, sleep};
use wiremock::matchers::{body_string_contains, header, method};
use wiremock::{Mock, MockServer, ResponseTemplate};

struct Plain;

impl Redactor for Plain {
    fn redact(&self, text: &str) -> String {
        text.to_owned()
    }
}

fn event() -> Event {
    Event {
        source: "disk".to_owned(),
        severity: AlertSeverity::Critical,
        state: State::Firing,
        message: RedactedText::new("the disk is full", &Plain),
        host: "mini".to_owned(),
        at: SystemTime::UNIX_EPOCH,
    }
}

fn webhook(url: &str) -> Webhook {
    Webhook {
        name: "ops".to_owned(),
        url: url.to_owned(),
        format: WebhookFormat::Generic,
        headers_keychain: None,
        min_severity: None,
        events: None,
        notify_on_resolve: None,
    }
}

/// `good` has a token, that of `locked` cannot be read, and `broken` breaks the store.
fn delivery() -> HttpDelivery {
    let read = |name: &str| match name {
        "good" => Ok(Some(Secret::new("a-token".to_owned()))),
        "locked" => Err("the store is locked".to_owned()),
        "broken" => panic!("the store breaks"),
        _ => Ok(None),
    };
    HttpDelivery::new(Arc::new(read), "file entry", Duration::ZERO).unwrap()
}

/// `testGenericBodyAndBearerHeader`
#[tokio::test]
async fn a_message_is_posted_with_its_token() {
    let server = MockServer::start().await;
    let posted = Mock::given(method("POST"))
        .and(header("Authorization", "Bearer a-token"))
        .and(header("Content-Type", "application/json"))
        .and(body_string_contains("the disk is full"));
    posted
        .respond_with(ResponseTemplate::new(204))
        .expect(1)
        .mount(&server)
        .await;
    let ntfy = Mock::given(header("Title", "kinhin")).and(header("Content-Type", "text/plain; charset=utf-8"));
    ntfy.respond_with(ResponseTemplate::new(200))
        .expect(1)
        .mount(&server)
        .await;

    let with_token = Webhook {
        headers_keychain: Some("good".to_owned()),
        ..webhook(&server.uri())
    };
    delivery().deliver(&with_token, &event()).await.unwrap();
    let ntfy = Webhook {
        format: WebhookFormat::Ntfy,
        ..webhook(&server.uri())
    };
    delivery().deliver(&ntfy, &event()).await.unwrap();
    let requests = server.received_requests().await.unwrap();
    assert!(!requests[1].headers.contains_key("Authorization"));
}

/// `testTransientFailuresAreRetried`
#[tokio::test]
async fn what_may_pass_is_tried_again() {
    for (status, tries) in [(500, 3), (429, 3), (408, 3), (404, 1), (302, 1)] {
        let server = MockServer::start().await;
        let answer = ResponseTemplate::new(status).insert_header("Location", "https://evil.example");
        Mock::given(method("POST"))
            .respond_with(answer)
            .expect(tries)
            .mount(&server)
            .await;
        let error = delivery().deliver(&webhook(&server.uri()), &event()).await.unwrap_err();
        assert_eq!(error.to_string(), format!("the alert endpoint answered HTTP {status}"));
    }
    let server = MockServer::start().await;
    let busy = Mock::given(method("POST")).respond_with(ResponseTemplate::new(503));
    busy.up_to_n_times(2).mount(&server).await;
    Mock::given(method("POST"))
        .respond_with(ResponseTemplate::new(200))
        .mount(&server)
        .await;
    delivery().deliver(&webhook(&server.uri()), &event()).await.unwrap();
}

/// The address can be a secret, so no error has it.
#[tokio::test]
async fn a_message_that_cannot_be_sent_says_why() {
    let send = async |url: &str, token: Option<&str>| {
        let webhook = Webhook {
            headers_keychain: token.map(str::to_owned),
            ..webhook(url)
        };
        delivery().deliver(&webhook, &event()).await.unwrap_err().to_string()
    };
    // `testRejectsPlainHTTPExceptLoopback`
    for url in ["http://hooks.example.com/secret", "ftp://localhost/secret", "secret"] {
        let why = send(url, Some("good")).await;
        assert!(why.starts_with("the alert webhook url must be an https URL"), "{why}");
        assert!(!why.contains("secret"), "{why}");
    }
    // Nothing listens there: a port is needed that is taken and does not answer.
    let taken = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
    let url = format!("http://{}/secret", taken.local_addr().unwrap());
    drop(taken);
    let why = send(&url, None).await;
    assert!(why.starts_with("the alert endpoint cannot be reached: "), "{why}");
    assert!(!why.contains("secret"), "{why}");

    let here = "http://127.0.0.1:1/";
    let expected = "no file entry holds the alert endpoint's token; store it with `kinhin alerts set-token new`";
    assert_eq!(send(here, Some("new")).await, expected);
    let expected = "the alert endpoint's token cannot be read: the store is locked";
    assert_eq!(send(here, Some("locked")).await, expected);
    assert!(
        send(here, Some("broken"))
            .await
            .starts_with("the alert endpoint's token cannot be read: ")
    );

    let mut undated = event();
    undated.at += Duration::from_secs(300_000_000_001);
    let error = delivery().deliver(&webhook(here), &undated).await.unwrap_err();
    assert!(error.to_string().starts_with("the message has no date: "), "{error}");
}

/// Remembers what it is told. A webhook at `down` takes nothing, and one at `slow` never answers.
#[derive(Default)]
struct Remembers(Mutex<Vec<String>>);

#[async_trait]
impl Delivery for Remembers {
    async fn deliver(&self, webhook: &Webhook, event: &Event) -> Result<(), Error> {
        let line = format!("{}: {} {:?} on {}", webhook.name, event.source, event.state, event.host);
        self.0.lock().unwrap().push(line);
        match webhook.url.as_str() {
            "down" => Err(Error::Status(500)),
            "slow" => std::future::pending().await,
            _ => Ok(()),
        }
    }
}

#[tokio::test]
async fn a_test_tries_every_webhook_and_shows_no_path() {
    let list = alerts(&[("ops", "https://hooks.example.com/secret"), ("old", "down")]);
    let told = Remembers::default();
    let trial = send_test(
        list.webhooks.iter(),
        &told,
        &Plain,
        "mac".to_owned(),
        SystemTime::UNIX_EPOCH,
    )
    .await;
    assert!(!trial.arrived);
    assert_eq!(trial.lines[0], "test alert sent to ops (https://hooks.example.com)");
    assert!(trial.lines[1].starts_with("old: "), "{trial:?}");
    assert_eq!(told.0.lock().unwrap().len(), 2);
}

/// The time of the runtime, which a test lets pass.
struct TokioClock(Instant);

impl Clock for TokioClock {
    fn wall(&self) -> SystemTime {
        SystemTime::UNIX_EPOCH
    }

    fn awake(&self) -> Duration {
        self.elapsed()
    }

    fn elapsed(&self) -> Duration {
        self.0.elapsed()
    }
}

struct World {
    fleet: Arc<Mutex<Option<Situation>>>,
    told: Arc<Remembers>,
    log: Log,
    watching: JoinHandle<()>,
}

const INTERVAL: Duration = Duration::from_secs(15);

fn alerts(webhooks: &[(&str, &str)]) -> Alerts {
    let webhooks = webhooks.iter().map(|(name, url)| Webhook {
        name: (*name).to_owned(),
        ..webhook(url)
    });
    Alerts {
        enabled: true,
        webhooks: webhooks.collect(),
        ..Alerts::default()
    }
}

impl World {
    fn new() -> Self {
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let clock = Arc::new(TokioClock(Instant::now()));
        let (log, _writer) = Log::new(LogOptions::default(), redactor, clock.clone(), Box::new(io::sink()));
        let (fleet, told) = (Arc::new(Mutex::new(None::<Situation>)), Arc::new(Remembers::default()));
        let seen = fleet.clone();
        let watch = Watch {
            look: Box::new(move || {
                let fleet = seen.lock().unwrap();
                fleet.as_ref().map(|fleet| Situation {
                    alerts: fleet.alerts.clone(),
                    is_running: fleet.is_running,
                    problems: fleet.problems.clone(),
                })
            }),
            delivery: told.clone(),
            clock,
            log: log.clone(),
            host: "mini".to_owned(),
            interval: INTERVAL,
        };
        let watching = tokio::spawn(watch.run());
        Self {
            fleet,
            told,
            log,
            watching,
        }
    }

    /// What is told while the fleet is like this for some looks.
    async fn with(&self, alerts: &Alerts, is_running: bool, sources: &[&str]) -> Vec<String> {
        let problem = |source: &&str| Alert {
            source: (*source).to_owned(),
            message: RedactedText::new("boom", &Plain),
        };
        *self.fleet.lock().unwrap() = Some(Situation {
            alerts: alerts.clone(),
            is_running,
            problems: sources.iter().map(problem).collect(),
        });
        sleep(INTERVAL * 3).await;
        let mut told = std::mem::take(&mut *self.told.0.lock().unwrap());
        told.sort();
        told
    }
}

const NOTHING: [&str; 0] = [];

#[tokio::test(start_paused = true)]
async fn the_webhooks_hear_about_the_fleet() {
    let world = World::new();
    let one = alerts(&[("ops", "up")]);
    assert_eq!(world.with(&Alerts::default(), true, &["disk"]).await, NOTHING);
    assert_eq!(world.with(&one, true, &["disk"]).await, ["ops: disk Firing on mini"]);
    assert_eq!(world.with(&one, true, &["disk"]).await, NOTHING);
    assert_eq!(world.with(&one, true, &[]).await, ["ops: disk Resolved on mini"]);
    // A changed config starts anew.
    let two = alerts(&[("ops", "up"), ("chat", "up")]);
    let expected = ["chat: disk Firing on mini", "ops: disk Firing on mini"];
    assert_eq!(world.with(&two, true, &["disk"]).await, expected);
    let off = Alerts { enabled: false, ..two };
    assert_eq!(world.with(&off, true, &["queue:main"]).await, NOTHING);
    world.watching.abort();
}

/// `alertStartupFailure`
#[tokio::test(start_paused = true)]
async fn a_fleet_that_is_stopped_only_says_why_it_did_not_start() {
    let world = World::new();
    let one = alerts(&[("ops", "up")]);
    assert_eq!(world.with(&one, true, &["disk"]).await, ["ops: disk Firing on mini"]);
    // The user stopped it: that solves nothing, and is no news either.
    assert_eq!(world.with(&one, false, &["disk"]).await, NOTHING);
    assert_eq!(world.with(&one, true, &["disk"]).await, ["ops: disk Firing on mini"]);
    let expected = ["ops: startup Firing on mini"];
    assert_eq!(world.with(&one, false, &["startup", "disk"]).await, expected);
    assert_eq!(world.with(&one, true, &[]).await, ["ops: startup Resolved on mini"]);
    world.watching.abort();
}

#[tokio::test(start_paused = true)]
async fn a_webhook_that_does_not_work_holds_up_no_other() {
    let world = World::new();
    let all = alerts(&[("down", "down"), ("slow", "slow"), ("up", "up")]);
    let told = world.with(&all, true, &["disk"]).await;
    let expected = [
        "down: disk Firing on mini",
        "slow: disk Firing on mini",
        "up: disk Firing on mini",
    ];
    assert_eq!(told, expected);
    assert_eq!(world.with(&all, true, &[]).await, ["up: disk Resolved on mini"]);
    let told = world.with(&all, true, &["disk"]).await;
    assert_eq!(told, ["down: disk Firing on mini", "up: disk Firing on mini"]);
    // It is tried again and again, and logged once.
    sleep(INTERVAL * 20).await;
    let logged = world.log.recent(100);
    let logged: Vec<_> = logged.iter().map(|entry| entry.message.as_str()).collect();
    assert_eq!(
        logged,
        ["alert webhook 'down' was not told about 'disk': the alert endpoint answered HTTP 500"]
    );
    world.watching.abort();
}
