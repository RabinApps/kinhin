//! Gitea and Forgejo against scripted servers: the paths, queries, headers and pages of every request, and what comes of
//! every answer. `live.rs` runs against a real server when asked to.
#![cfg(test)]

mod busy;
mod client;
mod forge;
mod live;
mod outcomes;
mod raw;
mod repositories;
mod transport;

use std::io;
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use async_trait::async_trait;
use kinhin_core::clock::Clock;
use kinhin_core::log::{Level, Log, LogOptions};
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{AccountName, Secret};
use kinhin_forges::gitea::{GiteaClient, GiteaCredentials, GiteaForge, GiteaServer, GiteaSettings};
use kinhin_forges::{Error, ForgeHttp, Pacer, Services};
use wiremock::matchers::any;
use wiremock::{Mock, MockServer, Request, ResponseTemplate};

const TOKEN: &str = "gta_0123456789abcdef0123456789abcdef";
const TOKEN_PATH: &str = "GET /api/v1/repos/acme/web/actions/runners/registration-token";
const VERSION_PATH: &str = "GET /api/v1/version";

/// A clock that moves only when a test, or a pause, moves it. It starts at 2026-12-24 12:30:45 UTC.
#[derive(Default)]
struct FakeClock(Mutex<Duration>);

impl FakeClock {
    fn advance(&self, duration: Duration) {
        *self.0.lock().unwrap() += duration;
    }
}

impl Clock for FakeClock {
    fn wall(&self) -> SystemTime {
        UNIX_EPOCH + Duration::from_secs(1_798_115_445) + self.elapsed()
    }

    fn awake(&self) -> Duration {
        self.elapsed()
    }

    fn elapsed(&self) -> Duration {
        *self.0.lock().unwrap()
    }
}

/// Records each pause and moves the clock by it. Its jitter is always the least.
struct FakePacer {
    clock: Arc<FakeClock>,
    pauses: Mutex<Vec<Duration>>,
}

#[async_trait]
impl Pacer for FakePacer {
    async fn pause(&self, duration: Duration) {
        self.clock.advance(duration);
        self.pauses.lock().unwrap().push(duration);
    }

    fn jitter(&self) -> f64 {
        0.0
    }
}

/// What a client needs, with everything in it for the test to look at.
struct Rig {
    clock: Arc<FakeClock>,
    pacer: Arc<FakePacer>,
    services: Services,
}

impl Rig {
    fn new() -> Self {
        let clock = Arc::new(FakeClock::default());
        let pacer = Arc::new(FakePacer {
            clock: Arc::clone(&clock),
            pauses: Mutex::default(),
        });
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let options = LogOptions {
            minimum: Level::Debug,
            ..LogOptions::default()
        };
        let (log, _) = Log::new(options, Arc::clone(&redactor), clock.clone(), Box::new(io::sink()));
        let services = Services {
            redactor,
            clock: clock.clone(),
            pacer: pacer.clone(),
            log,
        };
        Self { clock, pacer, services }
    }

    fn credentials(&self, server: GiteaServer, scope: &str, instance: &str) -> GiteaCredentials {
        let token = Secret::new(TOKEN.to_owned());
        GiteaCredentials::new(server, token, scope, instance, false, &*self.services.redactor).unwrap()
    }

    /// A client of `acme/web` on a Gitea at `instance`.
    fn client(&self, instance: &str) -> GiteaClient {
        self.client_with(self.credentials(GiteaServer::Gitea, "acme/web", instance))
    }

    fn client_with(&self, credentials: GiteaCredentials) -> GiteaClient {
        GiteaClient::new(ForgeHttp::new(self.services.clone()).unwrap(), credentials).unwrap()
    }

    fn pauses(&self) -> Vec<Duration> {
        self.pacer.pauses.lock().unwrap().clone()
    }

    /// The log, as `component: message`.
    fn log(&self) -> Vec<String> {
        let entries = self.services.log.recent(100);
        entries
            .iter()
            .map(|entry| format!("{} {}: {}", entry.level.as_str(), entry.component, entry.message))
            .collect()
    }
}

/// `GET /path?query`
fn line(request: &Request) -> String {
    let query = request.url.query().map(|query| format!("?{query}")).unwrap_or_default();
    format!("{} {}{query}", request.method, request.url.path())
}

/// A server that answers as `answer` says.
async fn server(answer: impl Fn(&str) -> (u16, String) + Send + Sync + 'static) -> MockServer {
    let server = MockServer::start().await;
    Mock::given(any())
        .respond_with(move |request: &Request| {
            let (status, body) = answer(&line(request));
            ResponseTemplate::new(status).set_body_raw(body, "application/json")
        })
        .mount(&server)
        .await;
    server
}

type Route = (&'static str, u16, &'static str);

/// The answer to `request`: that of the first route which is the whole request or, when it has no query, its path. 404
/// when there is none.
fn route(routes: &[Route], request: &str) -> (u16, String) {
    let path = request.split('?').next().unwrap();
    let found = routes.iter().find(|(route, ..)| *route == request || *route == path);
    found.map_or_else(
        || (404, "404 page not found".to_owned()),
        |(_, status, body)| (*status, (*body).to_owned()),
    )
}

async fn routes(routes: &'static [Route]) -> MockServer {
    server(move |request| route(routes, request)).await
}

/// The requests `server` got, in their order.
async fn requests(server: &MockServer) -> Vec<String> {
    server.received_requests().await.unwrap().iter().map(line).collect()
}

/// `GET /api/v1/repos/acme/web/actions<rest>`
fn actions(rest: &str) -> String {
    format!("GET /api/v1/repos/acme/web/actions{rest}")
}

/// A forge connected to a server, whose requests for that are already left out of [`Connected::requests`].
struct Connected {
    rig: Rig,
    server: MockServer,
    forge: GiteaForge,
    while_connecting: usize,
}

impl Connected {
    /// Connects to a server with the release `version` that answers everything else as `answer` says.
    async fn new(
        kind: GiteaServer,
        scope: &str,
        version: &'static str,
        answer: impl Fn(&str) -> (u16, String) + Send + Sync + 'static,
    ) -> Self {
        Self::with_floor(kind, scope, version, 0, answer).await
    }

    async fn with_floor(
        kind: GiteaServer,
        scope: &str,
        version: &'static str,
        demand_floor: usize,
        answer: impl Fn(&str) -> (u16, String) + Send + Sync + 'static,
    ) -> Self {
        let server = server(move |request| match request {
            VERSION_PATH => (200, format!(r#"{{"version":"{version}"}}"#)),
            _ if request.ends_with("/registration-token") => (200, r#"{"token":"registration"}"#.to_owned()),
            _ => answer(request),
        })
        .await;
        let rig = Rig::new();
        let client = rig.client_with(rig.credentials(kind, scope, &server.uri()));
        let forge = GiteaForge::connect(client, settings(demand_floor)).await.unwrap();
        let while_connecting = requests(&server).await.len();
        Self {
            rig,
            server,
            forge,
            while_connecting,
        }
    }

    /// The same for `acme/web` on Gitea 1.25, which answers from a table.
    async fn repository(table: &'static [Route]) -> Self {
        Self::new(GiteaServer::Gitea, "acme/web", "1.25.5", move |request| {
            route(table, request)
        })
        .await
    }

    async fn requests(&self) -> Vec<String> {
        requests(&self.server).await.split_off(self.while_connecting)
    }
}

fn settings(demand_floor: usize) -> GiteaSettings {
    GiteaSettings {
        account: AccountName::new("work").unwrap(),
        labels: vec!["macos:host".to_owned()],
        pool_labels: vec!["linux".to_owned(), "macos:host".to_owned()],
        demand_floor,
    }
}

fn owned(texts: &[&str]) -> Vec<String> {
    texts.iter().map(|text| (*text).to_owned()).collect()
}

/// Nothing a person or a file can get to see holds the token.
fn assert_masked(error: &Error) {
    for text in [error.to_string(), format!("{error:?}")] {
        assert!(!text.contains("0123456789abcdef"), "{text}");
    }
}
