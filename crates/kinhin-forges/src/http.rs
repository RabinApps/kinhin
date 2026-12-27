//! The HTTP layer every forge client shares. Nothing here knows a particular forge.

pub(crate) mod address;
mod body;
pub(crate) mod encoding;
mod pacer;
pub(crate) mod pagination;
mod rate_limit;
mod redirect;
mod retry;
mod style;
mod transport;

use std::sync::Arc;
use std::time::Duration;

use kinhin_core::clock::Clock;
use kinhin_core::log::Log;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::Timestamp;
use reqwest::redirect::Policy;
use reqwest::{Client, Method, RequestBuilder, Url};

use crate::Error;

pub use pacer::{Pacer, SystemPacer};
pub(crate) use style::Style;
pub(crate) use transport::{Answer, Call, MAX_RESPONSE_BYTES, Transport, answer};

/// How long a server may stay silent.
const IDLE_TIMEOUT: Duration = Duration::from_secs(30);
/// How long one request may take in all.
const TOTAL_TIMEOUT: Duration = Duration::from_mins(1);

/// The same for a request that the server holds open until it has news, as long as GitHub's own client waits.
const PATIENT_TIMEOUT: Duration = Duration::from_mins(2);

/// What the forge clients need from the process they run in.
#[derive(Clone)]
pub struct Services {
    /// Masks credentials in every error text.
    pub redactor: Arc<LogRedactor>,
    /// Says how old an answer is, and how long until a rate limit ends.
    pub clock: Arc<dyn Clock>,
    /// Waits between attempts.
    pub pacer: Arc<dyn Pacer>,
    /// The log of the process.
    pub log: Log,
}

impl Services {
    /// The date; `None` when the clock is set to one that a [`Timestamp`] cannot hold.
    pub(crate) fn now(&self) -> Option<Timestamp> {
        let since_1970 = self.clock.wall().duration_since(std::time::UNIX_EPOCH);
        Timestamp::from_unix_seconds(since_1970.unwrap_or_default().as_secs_f64()).ok()
    }
}

/// The HTTP client that all accounts share, so that they share its connections. Cheap to clone.
///
/// A server that stays silent for 30 seconds, or needs more than 60 for an answer, has failed. A redirect to another host,
/// to another port or from https to http is not followed.
#[derive(Clone)]
pub struct ForgeHttp {
    client: Client,
    /// The same, for a caller that looks at redirects itself.
    unredirected: Client,
    /// The same, for a server that takes its time.
    patient: Client,
    services: Services,
}

impl ForgeHttp {
    /// Sets up the client.
    ///
    /// # Errors
    /// [`Error::Setup`] when the system's certificates or proxy settings cannot be read.
    pub fn new(services: Services) -> Result<Self, Error> {
        let client = |redirects, idle, total| {
            Client::builder()
                .user_agent("Kinhin/1.0")
                // Another crate turns HTTP/2 on, for telemetry.
                .http1_only()
                .read_timeout(idle)
                .timeout(total)
                .referer(false)
                .redirect(redirects)
                .build()
        };
        let followed = || redirect::policy(services.log.clone());
        let usual = client(followed(), IDLE_TIMEOUT, TOTAL_TIMEOUT);
        let unredirected = client(Policy::none(), IDLE_TIMEOUT, TOTAL_TIMEOUT);
        let patient = client(followed(), PATIENT_TIMEOUT, PATIENT_TIMEOUT);
        usual
            .and_then(|usual| unredirected.map(|unredirected| (usual, unredirected)))
            .and_then(|(usual, unredirected)| patient.map(|patient| (usual, unredirected, patient)))
            .map_err(Error::Setup)
            .map(|(client, unredirected, patient)| Self {
                client,
                unredirected,
                patient,
                services,
            })
    }

    /// A request for a client that reads the statuses itself.
    pub(crate) fn request(&self, method: Method, url: Url) -> RequestBuilder {
        self.client.request(method, url)
    }

    pub(crate) const fn services(&self) -> &Services {
        &self.services
    }
}
