//! Requests to a [`ProServer`]. A token goes only there: a redirect is reported and never followed.

use std::error::Error as StdError;
use std::iter::successors;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::redact::LogRedactor;
use kinhin_domain::Secret;
use reqwest::header::{ACCEPT, CONTENT_TYPE};
use reqwest::redirect::Policy;
use reqwest::{Client, Method};
use tokio::time::sleep;

use super::{ProServer, RecipeError};

const USER_AGENT: &str = "Kinhin/1.0";
/// The longest token that is sent.
const MAX_TOKEN: usize = 4096;

/// How long a request may take.
#[derive(Clone, Copy)]
pub(super) struct Patience {
    /// Without a byte.
    pub(super) idle: Duration,
    /// In all.
    pub(super) total: Duration,
}

/// For everything but parts of images.
pub(super) const SHORT: Patience = Patience {
    idle: Duration::from_secs(30),
    total: Duration::from_mins(1),
};

/// For parts of images: 32 MB each, also over a slow line.
pub(super) const LONG: Patience = Patience {
    idle: Duration::from_mins(5),
    total: Duration::from_hours(1),
};

/// What is sent.
pub(super) struct Ask {
    pub(super) method: Method,
    /// Behind the origin of the server.
    pub(super) path: String,
    /// With its type.
    pub(super) body: Option<(&'static str, Vec<u8>)>,
    /// The most bytes that the answer may have.
    pub(super) limit: usize,
    /// How often it is sent again when no answer arrives.
    pub(super) retries: u32,
    /// Whether it is also sent again when the service says that it has a bad moment. An image has many parts, and starting
    /// over is expensive.
    pub(super) waits_out: bool,
}

/// An answer with any status but a redirect.
#[derive(Debug)]
pub(super) struct Reply {
    pub(super) status: u16,
    pub(super) body: Vec<u8>,
}

/// Sends requests to one server.
#[derive(Clone)]
pub(super) struct Transport {
    pub(super) server: ProServer,
    pub(super) redactor: Arc<LogRedactor>,
    client: Client,
    /// How long it waits before it sends a request again.
    pub(super) pause: Duration,
}

/// Why there is no reply.
enum Lost {
    /// Nothing arrived, so asking again can help.
    Network(String),
    TooLarge,
}

impl From<reqwest::Error> for Lost {
    /// With all its causes: `reqwest` itself says only that sending failed. Without the address.
    fn from(error: reqwest::Error) -> Self {
        let error = error.without_url();
        let first: &(dyn StdError + 'static) = &error;
        let chain = successors(Some(first), |error| (*error).source());
        Self::Network(chain.map(ToString::to_string).collect::<Vec<_>>().join(": "))
    }
}

impl Transport {
    pub(super) fn new(server: ProServer, redactor: Arc<LogRedactor>, patience: Patience) -> Result<Self, RecipeError> {
        let client = Client::builder()
            .user_agent(USER_AGENT)
            // Another crate turns HTTP/2 on, for telemetry.
            .http1_only()
            .referer(false)
            .redirect(Policy::none())
            .read_timeout(patience.idle)
            .timeout(patience.total);
        // A proxy does not reach this machine.
        let client = if server.is_here() { client.no_proxy() } else { client };
        let client = or_unreachable(&server, client.build().map_err(Lost::from));
        client.map(|client| Self {
            server,
            redactor,
            client,
            pause: Duration::from_secs(1),
        })
    }

    pub(super) async fn send(&self, ask: &Ask, token: Option<&Secret<String>>) -> Result<Reply, RecipeError> {
        let mut pause = self.pause;
        let mut left = ask.retries;
        loop {
            let lost = match self.once(ask, token).await {
                Ok(reply) if (300..400).contains(&reply.status) => {
                    return Err(RecipeError::Redirected(self.server.origin().to_owned()));
                }
                Ok(reply) if left > 0 && ask.waits_out && matches!(reply.status, 429 | 500..=599) => None,
                Ok(reply) => return Ok(reply),
                Err(lost) => Some(lost),
            };
            if let Some(lost) = lost.filter(|lost| left == 0 || matches!(lost, Lost::TooLarge)) {
                return or_unreachable(&self.server, Err(lost));
            }
            left -= 1;
            sleep(pause).await;
            pause *= 2;
        }
    }

    async fn once(&self, ask: &Ask, token: Option<&Secret<String>>) -> Result<Reply, Lost> {
        let mut request = self.client.request(ask.method.clone(), self.server.at(&ask.path));
        if let Some(token) = token {
            request = request.bearer_auth(token.expose());
        }
        if let Some((kind, body)) = &ask.body {
            request = request.header(CONTENT_TYPE, *kind).body(body.clone());
        }
        let mut response = request
            .header(ACCEPT, "application/json, application/octet-stream")
            .send()
            .await?;
        let status = response.status().as_u16();
        let mut body = Vec::new();
        while let Some(chunk) = response.chunk().await? {
            body.extend_from_slice(&chunk);
            if body.len() > ask.limit {
                return Err(Lost::TooLarge);
            }
        }
        Ok(Reply { status, body })
    }
}

fn or_unreachable<T>(server: &ProServer, result: Result<T, Lost>) -> Result<T, RecipeError> {
    result.map_err(|lost| match lost {
        Lost::Network(reason) => RecipeError::Unreachable {
            server: server.origin().to_owned(),
            reason,
        },
        Lost::TooLarge => RecipeError::UnexpectedAnswer("it is larger than any the service sends".to_owned()),
    })
}

/// Checks a token, which goes into a header as it is: it must be one line of visible ASCII. The redactor learns it.
pub(super) fn checked(token: &str, redactor: &LogRedactor) -> Result<Secret<String>, RecipeError> {
    let refused = |why: &str| Err(RecipeError::InvalidToken(why.to_owned()));
    if token.is_empty() {
        return refused("it is empty");
    }
    if token.len() > MAX_TOKEN || !token.bytes().all(|byte| byte.is_ascii_graphic()) {
        return refused("it has spaces, line breaks or other characters no token has");
    }
    redactor.register_secret(token);
    Ok(Secret::new(token.to_owned()))
}

#[cfg(test)]
mod tests {
    use std::io::{Read, Write};
    use std::net::TcpListener;
    use std::thread;

    use super::*;

    #[tokio::test]
    async fn an_answer_that_breaks_off_is_none() {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let server = ProServer::new(&format!("http://{}", listener.local_addr().unwrap())).unwrap();
        let serving = thread::spawn(move || {
            let (mut stream, _) = listener.accept().unwrap();
            // An answer without this would be cut off before it starts.
            let _ = stream.read(&mut [0; 4096]).unwrap();
            stream
                .write_all(b"HTTP/1.1 200 OK\r\nContent-Length: 100\r\n\r\nhello")
                .unwrap();
        });
        let transport = Transport::new(server, Arc::new(LogRedactor::new().unwrap()), SHORT).unwrap();
        let ask = Ask {
            method: Method::GET,
            path: "/".to_owned(),
            body: None,
            limit: 1000,
            retries: 0,
            waits_out: false,
        };
        let error = transport.send(&ask, None).await.unwrap_err();
        assert!(error.to_string().contains("error"), "{error}");
        serving.join().unwrap();
    }
}
