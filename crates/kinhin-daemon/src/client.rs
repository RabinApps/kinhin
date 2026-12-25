//! Calls a daemon, this one or the Swift one. Ported from `RPCClient.swift`.

mod methods;

use std::path::PathBuf;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};
use std::time::Duration;

use kinhin_schema::Base64Json;
use kinhin_schema::rpc::{RpcMethod, RpcRequest, RpcResponse};
use serde::Serialize;
use serde::de::DeserializeOwned;
use tokio::io::AsyncWriteExt;
use tokio::time::timeout;

use crate::wire::{Frame, read_frame, request_line};
use crate::{Connect, DaemonSocket, Error, Stream};

/// A client of the daemon. Each call opens a connection of its own. A clone is another handle to the same client.
#[derive(Clone)]
pub struct Client {
    daemon: Arc<dyn Connect>,
    max_answer_bytes: usize,
    last_id: Arc<AtomicI64>,
}

impl Client {
    /// How long a call may take unless it says otherwise.
    pub const CALL_LIMIT: Duration = Duration::from_mins(1);
    /// How long a ping may take: a daemon that hangs must not hold up a command.
    pub const PING_LIMIT: Duration = Duration::from_secs(2);
    /// How large an answer may be: far more than the largest status or job log.
    pub const MAX_ANSWER_BYTES: usize = 16 * 1024 * 1024;

    /// A client for the daemon whose socket is at `path`.
    pub fn new(path: impl Into<PathBuf>) -> Self {
        Self::over(Arc::new(DaemonSocket::new(path)))
    }

    /// A client that reaches the daemon through `daemon`.
    #[must_use]
    pub fn over(daemon: Arc<dyn Connect>) -> Self {
        Self {
            daemon,
            max_answer_bytes: Self::MAX_ANSWER_BYTES,
            last_id: Arc::new(AtomicI64::new(0)),
        }
    }

    /// The same client with another limit for the size of an answer.
    #[must_use]
    pub fn with_max_answer_bytes(self, max_answer_bytes: usize) -> Self {
        Self {
            max_answer_bytes,
            ..self
        }
    }

    /// Sends one request and returns the answer, also when the daemon refused.
    ///
    /// # Errors
    ///
    /// When no daemon is there, or no answer that can be read comes within `limit`. A change may then still complete.
    pub async fn send(
        &self,
        method: RpcMethod,
        payload: Option<Base64Json>,
        limit: Duration,
    ) -> Result<RpcResponse, Error> {
        let id = self.last_id.fetch_add(1, Ordering::Relaxed).saturating_add(1);
        let line = request_line(RpcRequest {
            id,
            method,
            payload,
            // Whoever uses this has a terminal.
            without_commands: None,
        });
        let call = async {
            let stream = self.daemon.connect().await?;
            exchange(stream, &line, self.max_answer_bytes).await
        };
        timeout(limit, call).await.unwrap_or(Err(Error::Timeout(None)))
    }

    /// Like [`Client::send`] with the usual time limit, but a refusal is an error too.
    ///
    /// # Errors
    ///
    /// As [`Client::send`], and [`Error::Rejected`] with the daemon's reason.
    pub async fn command(&self, method: RpcMethod, payload: Option<Base64Json>) -> Result<RpcResponse, Error> {
        self.send(method, payload, Self::CALL_LIMIT).await.and_then(accepted)
    }

    /// Like [`Client::command`], with `parameters` that are not JSON yet: the request type of the method in
    /// [`kinhin_schema::rpc`].
    ///
    /// # Errors
    ///
    /// As [`Client::command`], and [`Error::UnwritableRequest`] when `parameters` has no JSON form.
    pub async fn command_with(
        &self,
        method: RpcMethod,
        parameters: &(impl Serialize + Sync),
    ) -> Result<RpcResponse, Error> {
        self.command(method, Some(document(parameters)?)).await
    }
}

/// `parameters` as the payload of a request, for [`Client::send`].
///
/// # Errors
///
/// [`Error::UnwritableRequest`] when `parameters` has no JSON form.
pub fn document(parameters: &impl Serialize) -> Result<Base64Json, Error> {
    serde_json::to_vec(parameters)
        .map(Base64Json::from_document)
        .map_err(Error::UnwritableRequest)
}

async fn exchange(mut stream: Box<dyn Stream>, line: &[u8], limit: usize) -> Result<RpcResponse, Error> {
    stream.write_all(line).await.map_err(Error::ConnectionBroke)?;
    match read_frame(stream.as_mut(), limit).await {
        Frame::Line(answer) => serde_json::from_slice(&answer).map_err(Error::UnreadableAnswer),
        Frame::TooLong => Err(Error::ResponseTooLarge),
        // As in Swift, a connection that ends without an answer reads as a daemon that gave none in time.
        Frame::Ended(_) => Err(Error::Timeout(None)),
        Frame::Failed(error) => Err(Error::Timeout(Some(error))),
    }
}

fn accepted(response: RpcResponse) -> Result<RpcResponse, Error> {
    if response.ok {
        Ok(response)
    } else {
        let reason = response.error.unwrap_or_else(|| "unknown error".to_owned());
        Err(Error::Rejected(reason))
    }
}

/// The payload of an answer that may have none.
fn optional<T: DeserializeOwned>(response: &RpcResponse) -> Result<Option<T>, Error> {
    let payload = response.payload.as_ref();
    payload
        .map(|payload| serde_json::from_slice(payload.document()))
        .transpose()
        .map_err(Error::UnreadableAnswer)
}

/// The payload of an answer that has to have one: `what`.
fn required<T: DeserializeOwned>(response: &RpcResponse, what: &str) -> Result<T, Error> {
    optional(response)?.ok_or_else(|| Error::Rejected(format!("daemon returned no {what}")))
}
