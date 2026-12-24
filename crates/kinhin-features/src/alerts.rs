//! Tells a chat or another service about the problems of the fleet: `alerts:` in the config. Ported from
//! `Sources/KinhinKit/Alerting` and `FleetEngine+Alerting.swift`.
//!
//! | Module | What it does |
//! |---|---|
//! | `history` | Which of the problems a webhook has to hear about now |
//! | `watch` | Looks at the problems again and again, with a task for each webhook |
//! | `event` | One message, and what each service wants it to look like |
//! | `http` | Posts it |
//! | `trial` | The message with which a user tries the webhooks |
//!
//! A message that does not arrive is only logged. It never becomes a problem of the fleet, which would then have to be
//! told the same way.

mod event;
mod history;
mod http;
mod trial;
mod watch;

use async_trait::async_trait;
use kinhin_config::Webhook;
use kinhin_domain::DateError;

pub use event::{Event, State};
pub use http::{HttpDelivery, ReadToken};
pub use trial::{Trial, send_test};
pub use watch::{Situation, Watch};

/// Why a message did not arrive. None of them has the address, whose path or query is often the secret of the webhook.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    /// The system's certificates or proxy settings cannot be read.
    #[error("the connection to the alert endpoints could not be set up: {0}")]
    Setup(#[source] reqwest::Error),
    /// The message would cross a network without encryption, or it is no address.
    #[error("the alert webhook url must be an https URL (http is allowed only for localhost, 127.0.0.1 or ::1)")]
    NotHttps,
    /// It cannot be reached, or did not answer in time.
    #[error("the alert endpoint cannot be reached: {0}")]
    Network(#[source] reqwest::Error),
    /// It did not take the message.
    #[error("the alert endpoint answered HTTP {0}")]
    Status(u16),
    /// Its token is not stored.
    #[error("no {item} holds the alert endpoint's token; store it with `kinhin alerts set-token {name}`")]
    NoToken {
        /// What an entry of the store is called here.
        item: &'static str,
        /// `headers_keychain` of the webhook.
        name: String,
    },
    /// The store of the tokens cannot be read, for this reason.
    #[error("the alert endpoint's token cannot be read: {0}")]
    UnreadableToken(String),
    /// The clock of this machine shows an impossible date.
    #[error("the message has no date: {0}")]
    Date(#[from] DateError),
}

/// Sends messages.
#[async_trait]
pub trait Delivery: Send + Sync {
    /// Sends `event` to `webhook`. It may be dropped before it is done; then nobody knows whether the message arrived.
    ///
    /// # Errors
    /// [`Error`] when `webhook` did not take it.
    async fn deliver(&self, webhook: &Webhook, event: &Event) -> Result<(), Error>;
}
