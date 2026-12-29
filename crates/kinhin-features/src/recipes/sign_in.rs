//! Signing in with the browser. `ProSignIn.swift`.
//!
//! The Relay holds the accounts: the person approves a code in a browser, on this machine or on another one, and the Relay
//! hands out a token (the device grant, RFC 8628). It says who they are to Kinhin Pro and opens nothing else on the Relay.

use std::sync::Arc;
use std::time::Duration;

use kinhin_core::redact::LogRedactor;
use kinhin_domain::Secret;
use reqwest::{Method, Url};
use serde::Deserialize;
use serde_json::{Value, json};
use tokio::time::sleep;

use super::transport::{Ask, Reply, SHORT, Transport, checked};
use super::{ProServer, RecipeError};

const CLIENT: &str = "kinhin-pro";
const GRANT: &str = "urn:ietf:params:oauth:grant-type:device_code";
const MAX_ANSWER: usize = 64 * 1024;
/// How many seconds to wait between questions when the Relay does not say.
const USUAL_INTERVAL: u64 = 5;
/// How many seconds longer to wait when it says that it is asked too often.
const SLOWER: Duration = Duration::from_secs(5);

/// Signs people in at one Relay.
pub struct SignIn {
    transport: Transport,
}

/// What the person needs to approve a sign-in.
#[derive(Clone, Debug)]
pub struct SignInRequest {
    /// Shown here and on the page, so that the person can tell that they belong together.
    pub user_code: String,
    /// Where to approve it.
    pub page: Url,
    device_code: Secret<String>,
    /// How long the code can be approved.
    pub lasts: Duration,
    interval: Duration,
}

#[derive(Deserialize)]
struct Started {
    device_code: String,
    user_code: String,
    verification_uri_complete: String,
    expires_in: u64,
    interval: Option<u64>,
}

#[derive(Deserialize)]
struct SignedIn {
    access_token: String,
}

impl SignIn {
    /// Signs in at the Relay with the address `relay`. The codes and the token go to `redactor`.
    ///
    /// # Errors
    /// When that is no address of a server, or this machine cannot send requests.
    pub fn new(relay: &str, redactor: Arc<LogRedactor>) -> Result<Self, RecipeError> {
        let transport = ProServer::new(relay).and_then(|relay| Transport::new(relay, redactor, SHORT));
        transport.map(|transport| Self { transport })
    }

    /// The Relay that it asks.
    #[must_use]
    pub const fn relay(&self) -> &ProServer {
        &self.transport.server
    }

    /// Asks for a code to approve.
    ///
    /// # Errors
    /// When the Relay does not offer that.
    pub async fn start(&self) -> Result<SignInRequest, RecipeError> {
        let reply = self.post("device/code", &json!({ "client_id": CLIENT }), None).await?;
        let relay = self.transport.server.origin();
        if reply.status != 200 {
            return Err(RecipeError::SignInFailed(if failure(&reply) == "invalid_client" {
                format!("{relay} doesn't offer sign-in to Kinhin Pro")
            } else {
                format!("{relay} answered with status {}. Try again later", reply.status)
            }));
        }
        let started = serde_json::from_slice(&reply.body)
            .ok()
            .filter(is_usable)
            .ok_or_else(|| {
                let why = "it isn't a sign-in this version of kinhin knows. Update kinhin";
                RecipeError::UnexpectedAnswer(why.to_owned())
            })?;
        // It is opened in a browser, so it has to be the Relay's own.
        let page = Url::parse(&started.verification_uri_complete).ok();
        let page = page
            .filter(|page| self.transport.server.has(page))
            .ok_or_else(|| RecipeError::UnexpectedAnswer("its sign-in page is on another site".to_owned()))?;
        self.transport.redactor.register_secret(&started.device_code);
        Ok(SignInRequest {
            user_code: started.user_code,
            page,
            device_code: Secret::new(started.device_code),
            lasts: Duration::from_secs(started.expires_in),
            interval: Duration::from_secs(started.interval.unwrap_or(USUAL_INTERVAL).max(1)),
        })
    }

    /// Waits until the person approves `request`, and returns the token.
    ///
    /// # Errors
    /// When they refuse, or the code runs out.
    pub async fn token(&self, request: &SignInRequest) -> Result<Secret<String>, RecipeError> {
        let form = json!({
            "grant_type": GRANT,
            "device_code": request.device_code.expose(),
            "client_id": CLIENT,
        });
        let mut interval = request.interval;
        let mut waited = Duration::ZERO;
        while waited < request.lasts {
            sleep(interval).await;
            waited += interval;
            let reply = match self.post("device/token", &form, None).await {
                // The person may be approving it meanwhile, so a lost connection only costs one turn.
                Err(RecipeError::Unreachable { .. }) => continue,
                reply => reply?,
            };
            if reply.status == 200 {
                let signed_in = serde_json::from_slice(&reply.body)
                    .map_err(|_| RecipeError::UnexpectedAnswer("it holds no token".to_owned()));
                let SignedIn { access_token } = signed_in?;
                return checked(&access_token, &self.transport.redactor);
            }
            match failure(&reply).as_str() {
                "authorization_pending" => {}
                "slow_down" => interval += SLOWER,
                "access_denied" => {
                    let why = "the sign-in was refused in the browser";
                    return Err(RecipeError::SignInFailed(why.to_owned()));
                }
                "expired_token" | "invalid_grant" => return Err(expired()),
                _ if reply.status >= 500 || reply.status == 429 => {}
                _ => return Err(self.refused(&reply)),
            }
        }
        Err(expired())
    }

    /// Ends the sign-in that `token` came from. False when the Relay does not count it as one that can be ended here.
    ///
    /// # Errors
    /// When it may still be valid.
    pub async fn sign_out(&self, token: &str) -> Result<bool, RecipeError> {
        let token = checked(token, &self.transport.redactor)?;
        let reply = self.post("site/sign-out", &json!({}), Some(&token)).await?;
        match reply.status {
            200..=299 => Ok(true),
            401 => Ok(false),
            _ => Err(self.refused(&reply)),
        }
    }

    fn refused(&self, reply: &Reply) -> RecipeError {
        let relay = self.transport.server.origin();
        RecipeError::SignInFailed(format!("{relay} answered with status {}", reply.status))
    }

    async fn post(&self, path: &str, body: &Value, token: Option<&Secret<String>>) -> Result<Reply, RecipeError> {
        let ask = Ask {
            method: Method::POST,
            path: format!("api/auth/{path}"),
            body: Some(("application/json", body.to_string().into_bytes())),
            limit: MAX_ANSWER,
            retries: 0,
            waits_out: false,
        };
        self.transport.send(&ask, token).await
    }
}

fn is_usable(started: &Started) -> bool {
    let code = &started.user_code;
    (1..=3600).contains(&started.expires_in)
        && started.interval.unwrap_or_default() <= 60
        && (1..=32).contains(&code.len())
        && code.bytes().all(|byte| byte.is_ascii_graphic())
}

/// The `error` of an OAuth failure. An answer in another shape is a failure of another kind, which its status tells.
fn failure(reply: &Reply) -> String {
    let answer: Value = serde_json::from_slice(&reply.body).unwrap_or_default();
    answer
        .get("error")
        .and_then(Value::as_str)
        .unwrap_or_default()
        .to_owned()
}

fn expired() -> RecipeError {
    RecipeError::SignInFailed("the code ran out before it was approved. Start again".to_owned())
}
