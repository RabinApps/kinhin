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
use reqwest::Client;
use reqwest::redirect::Policy;

use crate::Error;

pub use pacer::{Pacer, SystemPacer};
pub(crate) use style::Style;
pub(crate) use transport::{Answer, Call, MAX_RESPONSE_BYTES, Transport};

/// How long a server may stay silent.
const IDLE_TIMEOUT: Duration = Duration::from_secs(30);
/// How long one request may take in all.
const TOTAL_TIMEOUT: Duration = Duration::from_mins(1);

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
    services: Services,
}

impl ForgeHttp {
    /// Sets up the client.
    ///
    /// # Errors
    /// [`Error::Setup`] when the system's certificates or proxy settings cannot be read.
    pub fn new(services: Services) -> Result<Self, Error> {
        let client = |redirects| {
            Client::builder()
                .user_agent("Kinhin/1.0")
                .read_timeout(IDLE_TIMEOUT)
                .timeout(TOTAL_TIMEOUT)
                .referer(false)
                .redirect(redirects)
                .build()
        };
        client(redirect::policy(services.log.clone()))
            .and_then(|followed| client(Policy::none()).map(|unredirected| (followed, unredirected)))
            .map_err(Error::Setup)
            .map(|(client, unredirected)| Self {
                client,
                unredirected,
                services,
            })
    }

    pub(crate) const fn services(&self) -> &Services {
        &self.services
    }
}
