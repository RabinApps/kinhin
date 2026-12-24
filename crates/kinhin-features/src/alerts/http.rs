//! Posts a message. `WebhookSink.swift` and `AlertDelivery.swift`.

use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_config::Webhook;
use kinhin_domain::Secret;
use reqwest::redirect::Policy;
use reqwest::{Client, Url};
use tokio::task::spawn_blocking;
use tokio::time::sleep;

use super::{Delivery, Error, Event};
use crate::address::is_this_machine;

/// How long one attempt may take.
const LIMIT: Duration = Duration::from_secs(10);
/// How often a message is sent again that failed because of something that passes.
const RETRIES: u32 = 2;

/// Reads the token that is stored under a name. It may block.
pub type ReadToken = dyn Fn(&str) -> Result<Option<Secret<String>>, String> + Send + Sync;

/// Posts messages with the tokens of the store. A token is read for each message, so a new one counts at once.
pub struct HttpDelivery {
    client: Client,
    /// For this machine, which a proxy does not reach.
    local: Client,
    read_token: Arc<ReadToken>,
    /// What an entry of the store is called.
    item: &'static str,
    /// How long to wait before the first retry. It doubles after each.
    delay: Duration,
}

impl HttpDelivery {
    /// `item` is what an entry of the store is called on this machine.
    ///
    /// # Errors
    /// [`Error::Setup`] when the system's certificates or proxy settings cannot be read.
    pub fn new(read_token: Arc<ReadToken>, item: &'static str, delay: Duration) -> Result<Self, Error> {
        let builder = || {
            Client::builder()
                .user_agent("Kinhin/1.0")
                .http1_only()
                .referer(false)
                .timeout(LIMIT)
                // One would take the message and its token to wherever the endpoint points.
                .redirect(Policy::none())
        };
        let clients = builder()
            .build()
            .and_then(|client| builder().no_proxy().build().map(|local| (client, local)));
        clients.map_err(Error::Setup).map(|(client, local)| Self {
            client,
            local,
            read_token,
            item,
            delay,
        })
    }

    async fn token(&self, webhook: &Webhook) -> Result<Option<Secret<String>>, Error> {
        let Some(name) = webhook.headers_keychain.clone() else {
            return Ok(None);
        };
        let (read, stored) = (Arc::clone(&self.read_token), name.clone());
        let found = spawn_blocking(move || read(&stored)).await;
        let found = found.unwrap_or_else(|error| Err(error.to_string()));
        let token = found.map_err(Error::UnreadableToken)?;
        let missing = Error::NoToken { item: self.item, name };
        token.map(Some).ok_or(missing)
    }
}

#[async_trait]
impl Delivery for HttpDelivery {
    async fn deliver(&self, webhook: &Webhook, event: &Event) -> Result<(), Error> {
        // The config was checked when it was read. It is checked again, because a token goes there.
        let url = Url::parse(&webhook.url)
            .ok()
            .filter(may_get_a_token)
            .ok_or(Error::NotHttps)?;
        let message = event.request(webhook.format)?;
        let token = self.token(webhook).await?;
        let client = if is_this_machine(&url) {
            &self.local
        } else {
            &self.client
        };
        let send = || async {
            let mut request = client.post(url.clone()).header("Content-Type", message.content_type);
            if let Some(title) = message.title {
                request = request.header("Title", title);
            }
            if let Some(token) = &token {
                request = request.bearer_auth(token.expose());
            }
            let answer = request.body(message.body.clone()).send().await;
            let status = answer.map_err(|error| Error::Network(error.without_url()))?.status();
            if status.is_success() {
                Ok(())
            } else {
                Err(Error::Status(status.as_u16()))
            }
        };
        let mut delay = self.delay;
        for _ in 0..RETRIES {
            match send().await {
                Err(error) if may_pass(&error) => sleep(delay).await,
                done => return done,
            }
            delay = delay.saturating_mul(2);
        }
        send().await
    }
}

fn may_get_a_token(url: &Url) -> bool {
    url.scheme() == "https" || url.scheme() == "http" && is_this_machine(url)
}

/// Whether the same message may arrive a moment later.
const fn may_pass(error: &Error) -> bool {
    matches!(error, Error::Network(_) | Error::Status(408 | 429 | 500..=599))
}
