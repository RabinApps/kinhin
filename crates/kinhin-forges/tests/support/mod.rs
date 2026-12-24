//! What the tests of every forge need: a scripted server, and the services of a client with a clock that they move.

use std::io;
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use async_trait::async_trait;
use kinhin_core::clock::Clock;
use kinhin_core::log::{Level, Log, LogOptions};
use kinhin_core::redact::LogRedactor;
use kinhin_forges::{Error, Pacer, Services};
use wiremock::matchers::any;
use wiremock::{Mock, MockServer, Request, ResponseTemplate};

/// A clock that moves only when a test, or a pause, moves it. It starts at 2026-12-24 12:30:45 UTC.
#[derive(Default)]
pub(crate) struct FakeClock(Mutex<Duration>);

impl FakeClock {
    pub(crate) fn advance(&self, duration: Duration) {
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
pub(crate) struct FakePacer {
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
pub(crate) struct Rig {
    pub(crate) clock: Arc<FakeClock>,
    pub(crate) pacer: Arc<FakePacer>,
    pub(crate) services: Services,
}

impl Rig {
    pub(crate) fn new() -> Self {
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

    pub(crate) fn pauses(&self) -> Vec<Duration> {
        self.pacer.pauses.lock().unwrap().clone()
    }

    /// The log, as `component: message`.
    pub(crate) fn log(&self) -> Vec<String> {
        let entries = self.services.log.recent(100);
        entries
            .iter()
            .map(|entry| format!("{} {}: {}", entry.level.as_str(), entry.component, entry.message))
            .collect()
    }
}

/// `GET /path?query`
pub(crate) fn line(request: &Request) -> String {
    let query = request.url.query().map(|query| format!("?{query}")).unwrap_or_default();
    format!("{} {}{query}", request.method, request.url.path())
}

/// A server that answers as `answer` says.
pub(crate) async fn server(answer: impl Fn(&str) -> (u16, String) + Send + Sync + 'static) -> MockServer {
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

pub(crate) type Route = (&'static str, u16, &'static str);

/// The answer to `request`: that of the first route which is the whole request or, when it has no query, its path. 404
/// when there is none.
pub(crate) fn route(routes: &[Route], request: &str) -> (u16, String) {
    let path = request.split('?').next().unwrap();
    let found = routes.iter().find(|(route, ..)| *route == request || *route == path);
    found.map_or_else(
        || (404, "404 page not found".to_owned()),
        |(_, status, body)| (*status, (*body).to_owned()),
    )
}

pub(crate) async fn routes(routes: &'static [Route]) -> MockServer {
    server(move |request| route(routes, request)).await
}

/// The requests `server` got, in their order.
pub(crate) async fn requests(server: &MockServer) -> Vec<String> {
    server.received_requests().await.unwrap().iter().map(line).collect()
}

pub(crate) fn owned(texts: &[&str]) -> Vec<String> {
    texts.iter().map(|text| (*text).to_owned()).collect()
}

/// Nothing a person or a file can get to see holds the token.
pub(crate) fn assert_masked(error: &Error) {
    for text in [error.to_string(), format!("{error:?}")] {
        assert!(!text.contains("0123456789abcdef"), "{text}");
    }
}
