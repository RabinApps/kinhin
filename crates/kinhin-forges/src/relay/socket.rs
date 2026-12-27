//! The WebSocket. `RelaySocket.swift`.
//!
//! It opens over the HTTP client of the forges, so it uses their proxy, their certificates and their redirect rules, and
//! the token goes to no other server.

use std::time::Duration;

use base64::Engine as _;
use base64::engine::general_purpose::STANDARD;
use futures_util::{SinkExt as _, StreamExt as _};
use reqwest::header::{CONNECTION, SEC_WEBSOCKET_ACCEPT, SEC_WEBSOCKET_KEY, SEC_WEBSOCKET_VERSION, UPGRADE};
use reqwest::{Method, StatusCode, Upgraded};
use tokio::time::timeout;
use tokio_tungstenite::WebSocketStream;
use tokio_tungstenite::tungstenite::handshake::derive_accept_key;
use tokio_tungstenite::tungstenite::protocol::{CloseFrame, Role, WebSocketConfig};
use tokio_tungstenite::tungstenite::{self, Message};

use super::server::RelayCredentials;
use crate::ForgeHttp;
use crate::error::causes;

/// The most bytes of one message. A run has a JIT config of some KB.
const MAX_MESSAGE: usize = 4 << 20;

/// How a connection ended, or why there is none.
#[derive(Debug, thiserror::Error)]
pub(super) enum Ending {
    /// The server does not know the token.
    #[error("the token was refused")]
    Unauthorized,
    /// The server closed it, with its code.
    #[error("closed with {0} {1}")]
    Closed(u16, String),
    /// It broke, or never opened.
    #[error("{0}")]
    Dropped(String),
}

pub(super) struct Socket(WebSocketStream<Upgraded>);

impl Socket {
    /// Connects as the machine of `credentials`.
    pub(super) async fn open(http: &ForgeHttp, credentials: &RelayCredentials) -> Result<Self, Ending> {
        // The key only shows that the server speaks WebSocket. Without randomness it is one of zeros.
        let mut key = [0; 16];
        let _ = getrandom::fill(&mut key);
        let key = STANDARD.encode(key);
        let request = http
            .request(Method::GET, credentials.server.at("/api/machines/connect"))
            .bearer_auth(credentials.token.expose())
            .header(CONNECTION, "Upgrade")
            .header(UPGRADE, "websocket")
            .header(SEC_WEBSOCKET_VERSION, "13")
            .header(SEC_WEBSOCKET_KEY, &key);
        let response = request.send().await;
        let response = response.map_err(|error| Ending::Dropped(causes(&error.without_url())))?;
        let status = response.status();
        let accepted = response.headers().get(SEC_WEBSOCKET_ACCEPT);
        let is_accepted = accepted.is_some_and(|accepted| accepted == derive_accept_key(key.as_bytes()).as_str());
        // Without an upgrade this fails at once.
        let stream = response.upgrade().await.ok().filter(|_| is_accepted);
        match (status, stream) {
            (StatusCode::SWITCHING_PROTOCOLS, Some(stream)) => {
                let config = WebSocketConfig::default()
                    .max_message_size(Some(MAX_MESSAGE))
                    .max_frame_size(Some(MAX_MESSAGE));
                Ok(Self(
                    WebSocketStream::from_raw_socket(stream, Role::Client, Some(config)).await,
                ))
            }
            (StatusCode::SWITCHING_PROTOCOLS, None) => {
                Err(Ending::Dropped("the server did not open a WebSocket".to_owned()))
            }
            (StatusCode::UNAUTHORIZED, _) => Err(Ending::Unauthorized),
            (status, _) => Err(Ending::Dropped(format!("HTTP {}", status.as_u16()))),
        }
    }

    /// Sends `text`, for which the server may take `limit`.
    pub(super) async fn send(&mut self, text: String, limit: Duration) -> Result<(), Ending> {
        match timeout(limit, self.0.send(Message::text(text))).await {
            Ok(sent) => sent.map_err(broken),
            Err(_) => Err(Ending::Dropped("the server stopped reading".to_owned())),
        }
    }

    /// The next message, or `None` for one without a text. Nothing is lost when the future is dropped.
    pub(super) async fn receive(&mut self) -> Result<Option<String>, Ending> {
        match self.0.next().await {
            Some(Ok(Message::Text(text))) => Ok(Some(text.as_str().to_owned())),
            Some(Ok(Message::Binary(bytes))) => Ok(Some(String::from_utf8_lossy(&bytes).into_owned())),
            Some(Ok(Message::Close(Some(CloseFrame { code, reason })))) => {
                // Sends the answer that the server waits for.
                let _ = self.0.flush().await;
                Err(Ending::Closed(code.into(), reason.as_str().to_owned()))
            }
            Some(Ok(Message::Close(None))) | None => Err(Ending::Dropped("closed without a reason".to_owned())),
            Some(Ok(_)) => Ok(None),
            Some(Err(error)) => Err(broken(error)),
        }
    }

    /// Says goodbye. The server notices also when that fails.
    pub(super) async fn close(mut self, limit: Duration) {
        let goodbye = CloseFrame {
            code: 1000.into(),
            reason: "machine going offline".into(),
        };
        let _ = timeout(limit, self.0.close(Some(goodbye))).await;
    }
}

#[allow(clippy::needless_pass_by_value, reason = "it is passed to map_err")]
fn broken(error: tungstenite::Error) -> Ending {
    Ending::Dropped(error.to_string())
}
