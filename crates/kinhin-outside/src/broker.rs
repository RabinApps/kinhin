//! Answers one shim. Its socket is the only thing that leads out of the runner's sandbox, besides the network relay.
//!
//! What is behind a shim is not trusted: it has a deadline for its request, may send nothing after it, and ends its own
//! work by leaving.

use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::log::Log;
use kinhin_core::redact::LogRedactor;
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, WriteHalf, split};
use tokio::sync::Mutex;
use tokio::time::timeout;
use tokio_util::sync::CancellationToken;

use crate::Error;
use crate::frame::{Frame, Stream, exit_status, output, receive, send};
use crate::request::Request;
use crate::step::StepOutput;

/// How many shims are answered at once. Atlassian's scripts make a handful.
pub const MAXIMUM_CONNECTIONS: usize = 32;
/// A shim writes its request at once. This is for all of it, not for each piece.
const REQUEST_TIME: Duration = Duration::from_secs(10);
/// The exit status of a call that was cancelled, as of a shell after Ctrl-C.
const CANCELLED: u8 = 130;
/// The longest reason that goes to the runner.
const REASON: usize = 2000;

/// Does what the runner asks.
#[async_trait]
pub trait Handler: Send + Sync {
    /// Returns the exit status for the shim. It stops soon after `cancel`.
    async fn perform(
        &self,
        request: Request,
        output: &dyn StepOutput,
        cancel: &CancellationToken,
    ) -> Result<i32, Error>;
}

/// What an answer needs from the rest of the process.
#[derive(Clone)]
pub struct Broker {
    /// The instance, for the log.
    pub instance: String,
    /// Does the work.
    pub handler: Arc<dyn Handler>,
    /// Gets the calls that failed.
    pub log: Log,
    /// Masks the reasons.
    pub redactor: Arc<LogRedactor>,
}

impl Broker {
    /// Answers the one request of `shim`. A shim that goes away cancels its work: that is how the runner ends a step. So
    /// does `stop`. Returns once the work has ended.
    pub async fn answer(&self, shim: impl AsyncRead + AsyncWrite + Send, stop: &CancellationToken) {
        let (mut reader, writer) = split(Box::pin(shim));
        let Ok(Ok(Frame::Request(call))) = timeout(REQUEST_TIME, receive(&mut reader)).await else {
            return;
        };
        let cancel = stop.child_token();
        let reply = Reply {
            writer: Mutex::new(writer),
            cancel: cancel.clone(),
        };
        let work = async {
            let status = self.perform(&call, &reply, &cancel).await;
            reply.send(Frame::Exit(status)).await;
        };
        tokio::pin!(work);
        // Nothing more is expected from a shim: whatever arrives, its end included, ends the request.
        tokio::select! {
            () = &mut work => return,
            _ = reader.read_u8() => {}
        }
        cancel.cancel();
        work.await;
    }

    async fn perform(&self, call: &[u8], reply: &dyn StepOutput, cancel: &CancellationToken) -> u8 {
        let request = serde_json::from_slice(call).map_err(|_| Error::refused("a request it cannot read"));
        let result = match request.and_then(|call| Request::parse(&call)) {
            Ok(request) => self.handler.perform(request, reply, cancel).await,
            Err(error) => Err(error),
        };
        match result {
            Ok(status) => exit_status(status),
            Err(Error::Cancelled) => CANCELLED,
            Err(error) => {
                let why = self.redactor.head(&error.to_string(), REASON);
                self.log
                    .warn(&self.instance, &format!("a call of the runner failed: {why}"));
                reply.write(Stream::Stderr, format!("kinhin: {why}\n").as_bytes()).await;
                1
            }
        }
    }
}

/// The way back to a shim.
struct Reply<S> {
    /// One frame at a time: both outputs of a command arrive at once.
    writer: Mutex<WriteHalf<S>>,
    /// Frees a writer whose shim no longer reads.
    cancel: CancellationToken,
}

impl<S: AsyncWrite + Unpin + Send> Reply<S> {
    async fn send(&self, frame: Frame) {
        let sent = async { send(&mut *self.writer.lock().await, &frame).await };
        // A shim that is gone reads nothing, and its end cancels the work.
        drop(self.cancel.run_until_cancelled(sent).await);
    }
}

#[async_trait]
impl<S: AsyncWrite + Unpin + Send> StepOutput for Reply<S> {
    async fn write(&self, stream: Stream, data: &[u8]) {
        for frame in output(stream, data) {
            self.send(frame).await;
        }
    }
}
