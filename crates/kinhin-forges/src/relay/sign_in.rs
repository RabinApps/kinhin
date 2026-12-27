//! Enrols this machine. `RelayDeviceSignIn` in `RelayAccountService.swift`.
//!
//! The server gives a code, a person approves it in the browser, and the server gives this machine an id and a token.

use std::time::Duration;

use kinhin_domain::{HostFacts, Secret};
use reqwest::{StatusCode, Url};
use serde_json::{Value, json};

use super::client::{Client, Reply};
use super::error::RelayError;
use super::pools::{arch, os};
use super::server::{RelayCredentials, RelayServer};
use crate::ForgeHttp;

/// The name of kinhin at the server.
const CLIENT_ID: &str = "kinhin";
/// How often to ask when the server does not say.
const USUAL_INTERVAL: Duration = Duration::from_secs(5);
/// How much slower to ask when the server wants that.
const SLOWER: Duration = Duration::from_secs(5);

/// Signs machines in to one server.
pub struct DeviceSignIn {
    client: Client,
    host: HostFacts,
}

/// A sign-in that waits for a person.
pub struct PendingSignIn {
    sign_in: DeviceSignIn,
    device_code: Secret<String>,
    user_code: String,
    link: Url,
    interval: Duration,
    /// When the code expires, on the clock that counts sleep.
    expires: Duration,
}

/// The machine that a sign-in enrolled.
#[derive(Debug)]
pub struct SignedIn {
    /// The machine, for a listener. The account keeps its server as `instance` and its id as `scope`.
    pub credentials: RelayCredentials,
    /// Its name there.
    pub machine_name: String,
    /// The workspaces it takes jobs from.
    pub workspaces: Vec<String>,
}

impl DeviceSignIn {
    /// Signs in the machine `host` to `server`.
    #[must_use]
    pub const fn new(http: ForgeHttp, server: RelayServer, host: HostFacts) -> Self {
        Self {
            client: Client { http, server },
            host,
        }
    }

    /// Gets a code. `machine_name` is what the page suggests to call the machine, and `version` is that of this kinhin.
    ///
    /// # Errors
    /// When the server needs a newer kinhin, refuses, or gives no usable answer.
    pub async fn start(self, machine_name: &str, version: &str) -> Result<PendingSignIn, RelayError> {
        self.client.check_version(version).await?;
        let body = json!({"client_id": CLIENT_ID});
        let reply = self.client.post("/api/auth/device/code", &body, None).await?;
        if !reply.status.is_success() {
            return Err(RelayError::SignInRefused(self.client.reason(&reply)));
        }
        let offer = Offer::read(&reply.body, machine_name).ok_or(RelayError::UnexpectedResponse("sign-in code"))?;
        let services = self.client.http.services();
        services.redactor.register_secret(offer.device_code.expose());
        let expires = services.clock.elapsed().saturating_add(offer.lifetime);
        Ok(PendingSignIn {
            device_code: offer.device_code,
            user_code: offer.user_code,
            link: offer.link,
            interval: offer.interval,
            expires,
            sign_in: self,
        })
    }
}

/// The code that the server offers, and where to approve it.
struct Offer {
    device_code: Secret<String>,
    user_code: String,
    link: Url,
    lifetime: Duration,
    interval: Duration,
}

impl Offer {
    fn read(body: &Value, machine_name: &str) -> Option<Self> {
        let user_code = text(body, "user_code")?;
        let link = text(body, "verification_uri_complete").or_else(|| text(body, "verification_uri"))?;
        let mut link = Url::parse(link)
            .ok()
            .filter(|link| ["https", "http"].contains(&link.scheme()))?;
        let has_code = link.query_pairs().any(|(name, _)| name == "user_code");
        if !has_code {
            link.query_pairs_mut().append_pair("user_code", user_code);
        }
        link.query_pairs_mut().append_pair("name", machine_name);
        Some(Self {
            device_code: Secret::new(text(body, "device_code")?.to_owned()),
            user_code: user_code.to_owned(),
            link,
            lifetime: seconds(body, "expires_in")?,
            interval: seconds(body, "interval").unwrap_or(USUAL_INTERVAL),
        })
    }
}

/// What the server says while it waits for the person.
enum Poll {
    Approved(Secret<String>),
    Pending,
    SlowDown,
}

impl PendingSignIn {
    /// The code to compare with the one on the page.
    #[must_use]
    pub fn user_code(&self) -> &str {
        &self.user_code
    }

    /// The page to approve it on, with the code filled in.
    #[must_use]
    pub fn link(&self) -> &str {
        self.link.as_str()
    }

    /// Waits until a person approves the code, and enrols the machine. To give up, drop the future.
    ///
    /// # Errors
    /// When the person denies it or does nothing, or the server does not take the machine.
    pub async fn finish(mut self) -> Result<SignedIn, RelayError> {
        let services = self.sign_in.client.http.services().clone();
        while services.clock.elapsed() < self.expires {
            services.pacer.pause(self.interval).await;
            match self.poll().await? {
                Poll::Approved(session) => return self.claim(&session).await,
                Poll::Pending => {}
                Poll::SlowDown => self.interval += SLOWER,
            }
        }
        Err(RelayError::SignInExpired)
    }

    async fn poll(&self) -> Result<Poll, RelayError> {
        let client = &self.sign_in.client;
        let body = json!({
            "grant_type": "urn:ietf:params:oauth:grant-type:device_code",
            "device_code": self.device_code.expose(),
            "client_id": CLIENT_ID,
        });
        let reply = match client.post("/api/auth/device/token", &body, None).await {
            // The network can be gone for a moment while the person is in the browser.
            Err(RelayError::Unreachable(_)) => return Ok(Poll::Pending),
            reply => reply?,
        };
        if reply.status.is_success() {
            let session = text(&reply.body, "access_token").ok_or(RelayError::UnexpectedResponse("no access token"))?;
            client.http.services().redactor.register_secret(session);
            return Ok(Poll::Approved(Secret::new(session.to_owned())));
        }
        refused(client, &reply)
    }

    async fn claim(self, session: &Secret<String>) -> Result<SignedIn, RelayError> {
        let DeviceSignIn { client, host } = self.sign_in;
        let body = json!({"deviceCode": self.device_code.expose(), "os": os(host.os), "arch": arch(host.arch)});
        let reply = client.post("/api/machines/claim", &body, Some(session)).await?;
        if !reply.status.is_success() {
            return Err(RelayError::ClaimFailed(client.reason(&reply)));
        }
        let body = &reply.body;
        let machine = body.get("machine").unwrap_or(&Value::Null);
        let claimed = (text(machine, "id"), text(machine, "name"), text(body, "token"));
        let (Some(id), Some(name), Some(token)) = claimed else {
            return Err(RelayError::ClaimFailed(client.masked("it sent an unexpected response")));
        };
        client.http.services().redactor.register_secret(token);
        Ok(SignedIn {
            machine_name: name.to_owned(),
            workspaces: workspaces(body),
            credentials: RelayCredentials::new(client.server, id, Secret::new(token.to_owned()))?,
        })
    }
}

/// What a refused poll means.
fn refused(client: &Client, reply: &Reply) -> Result<Poll, RelayError> {
    match reply.body.get("error").and_then(Value::as_str) {
        Some("authorization_pending") => Ok(Poll::Pending),
        Some("slow_down") => Ok(Poll::SlowDown),
        Some("access_denied") => Err(RelayError::SignInDenied),
        Some("expired_token") => Err(RelayError::SignInExpired),
        _ if reply.status >= StatusCode::INTERNAL_SERVER_ERROR => Ok(Poll::Pending),
        _ => Err(RelayError::SignInRefused(client.reason(reply))),
    }
}

/// The names of the workspaces: a list, or the only one that an older server sends.
fn workspaces(body: &Value) -> Vec<String> {
    let list = body.get("workspaces").and_then(Value::as_array);
    let list = list.map_or_else(
        || body.get("workspace").into_iter().collect(),
        |list| list.iter().collect(),
    );
    let names = |list: Vec<&Value>| {
        list.into_iter()
            .filter_map(|one| text(one, "name"))
            .map(ToOwned::to_owned)
            .collect()
    };
    names(list)
}

fn text<'a>(body: &'a Value, key: &str) -> Option<&'a str> {
    body.get(key)?.as_str().filter(|text| !text.is_empty())
}

/// A time that is more than none.
fn seconds(body: &Value, key: &str) -> Option<Duration> {
    let seconds = body.get(key)?.as_f64()?;
    Duration::try_from_secs_f64(seconds).ok().filter(|time| !time.is_zero())
}
