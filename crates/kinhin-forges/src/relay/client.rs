//! Asks Relay over HTTP. `RelayClient.swift`.

use kinhin_domain::{RedactedText, Secret};
use reqwest::header::ACCEPT;
use reqwest::{Method, StatusCode, Url};
use serde_json::Value;

use super::error::RelayError;
use super::server::RelayServer;
use super::version::needed;
use crate::error::causes;
use crate::http::{ForgeHttp, answer};

/// The most bytes of an answer.
const MAX_BYTES: usize = 1 << 20;

/// Asks one server.
pub(super) struct Client {
    pub(super) http: ForgeHttp,
    pub(super) server: RelayServer,
}

/// An answer of any status. Its body is null when it was no JSON.
pub(super) struct Reply {
    pub(super) status: StatusCode,
    pub(super) body: Value,
}

impl Client {
    pub(super) async fn get(&self, path: &str) -> Result<Reply, RelayError> {
        self.exchange(Method::GET, self.server.at(path), None, None).await
    }

    /// Sends `body`, with `token` if there is one.
    pub(super) async fn post(
        &self,
        path: &str,
        body: &Value,
        token: Option<&Secret<String>>,
    ) -> Result<Reply, RelayError> {
        self.exchange(Method::POST, self.server.at(path), Some(body), token)
            .await
    }

    pub(super) async fn exchange(
        &self,
        method: Method,
        url: Url,
        body: Option<&Value>,
        token: Option<&Secret<String>>,
    ) -> Result<Reply, RelayError> {
        let mut request = self.http.request(method, url);
        request = request.header(ACCEPT, "application/json");
        if let Some(body) = body {
            request = request
                .header("Content-Type", "application/json")
                .body(body.to_string());
        }
        if let Some(token) = token {
            request = request.bearer_auth(token.expose());
        }
        let answer = answer(request, MAX_BYTES).await;
        let answer = answer.map_err(|error| RelayError::Unreachable(self.masked(&causes(&error.without_url()))))?;
        let answer = answer.ok_or(RelayError::UnexpectedResponse("too large"))?;
        Ok(Reply {
            status: answer.status,
            body: serde_json::from_slice(&answer.body).unwrap_or_default(),
        })
    }

    /// Why a request was refused: what the server says, or else the status.
    pub(super) fn reason(&self, reply: &Reply) -> RedactedText {
        let text = |path: &str| reply.body.pointer(path).and_then(Value::as_str);
        let reason = match (text("/error/message"), text("/error/code")) {
            (Some(message), Some(code)) => format!("{} ({code})", message.trim_matches('.')),
            (Some(message), None) => message.trim_matches('.').to_owned(),
            (None, _) => {
                text("/error_description").map_or_else(|| format!("HTTP {}", reply.status.as_u16()), ToOwned::to_owned)
            }
        };
        self.masked(&reason)
    }

    /// Fails when the server accepts no kinhin as old as `version`. A server that does not say, or does not answer, is no
    /// reason to stop: what comes next tells.
    pub(super) async fn check_version(&self, version: &str) -> Result<(), RelayError> {
        let document = self.get("/api/openapi.json").await.ok();
        let document = document.filter(|reply| reply.status.is_success());
        match document.and_then(|reply| needed(&reply.body, version)) {
            Some(minimum) => Err(RelayError::UpdateRequired {
                minimum,
                current: version.to_owned(),
            }),
            None => Ok(()),
        }
    }

    pub(super) fn masked(&self, text: &str) -> RedactedText {
        RedactedText::new(text, &*self.http.services().redactor)
    }
}
