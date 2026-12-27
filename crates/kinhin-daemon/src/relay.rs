//! Carries the calls of the app to the daemon on Windows, where the daemon has a named pipe. Dart cannot open one without
//! hand-written calls into Windows, and would have to check again whose process serves it. So the app starts this program
//! and talks to it over standard input and output. `docs/rpc-protocol.md` has the lines.
//!
//! Only Windows needs it, but it works on every system, and so do its tests.

use std::str::from_utf8;
use std::sync::Arc;
use std::time::Duration;

use tokio::io::{AsyncBufReadExt, AsyncRead, AsyncWrite, AsyncWriteExt, BufReader};
use tokio::select;
use tokio::task::JoinSet;
use tokio::time::timeout;

use crate::wire::{Frame, read_frame};
use crate::{Client, Connect, Error};

/// The argument with which the app starts this program as its relay. The path of the daemon's socket follows it.
pub const RELAY_ARGUMENT: &str = "__app-relay";

/// Answers the calls that come from `input` on `output`, several at once, until one of the two closes. The app holds both,
/// so the relay never outlives it. A line that is no call ends it too.
pub async fn relay(daemon: Arc<dyn Connect>, input: impl AsyncRead + Unpin, mut output: impl AsyncWrite + Unpin) {
    let mut lines = BufReader::new(input).split(b'\n');
    let mut calls = JoinSet::new();
    loop {
        select! {
            line = lines.next_segment() => {
                let Some(call) = line.ok().flatten().and_then(|line| Call::read(&line)) else {
                    return;
                };
                calls.spawn(call.answer(Arc::clone(&daemon)));
            }
            Some(Ok(answer)) = calls.join_next() => {
                if output.write_all(&answer).await.and(output.flush().await).is_err() {
                    return;
                }
            }
        }
    }
}

/// One call of the app: `NUMBER MILLISECONDS REQUEST`.
struct Call {
    /// Tells the answers apart. The daemon's own number does not: it is -1 for a request that the daemon cannot read.
    number: u64,
    limit: Duration,
    /// Goes to the daemon as it is, with a line break.
    request: Vec<u8>,
}

impl Call {
    fn read(line: &[u8]) -> Option<Self> {
        let (number, rest) = from_utf8(line).ok()?.split_once(' ')?;
        let (limit, request) = rest.split_once(' ')?;
        Some(Self {
            number: number.parse().ok()?,
            limit: Duration::from_millis(limit.parse().ok()?),
            request: format!("{request}\n").into_bytes(),
        })
    }

    /// The line for the app.
    async fn answer(self, daemon: Arc<dyn Connect>) -> Vec<u8> {
        let outcome = match timeout(self.limit, exchange(daemon.as_ref(), &self.request)).await {
            Ok(Ok(answer)) => [b"answer ".as_slice(), &answer].concat(),
            Ok(Err(Error::ConnectionFailed { .. })) => b"absent".to_vec(),
            // One line, whatever is in a path.
            Ok(Err(error)) => format!("failed {error}").replace('\n', " ").into_bytes(),
            Err(_) => b"late".to_vec(),
        };
        [format!("{} ", self.number).as_bytes(), &outcome, b"\n"].concat()
    }
}

/// Sends `request` over a connection of its own and returns the line of the answer, without its line break.
async fn exchange(daemon: &dyn Connect, request: &[u8]) -> Result<Vec<u8>, Error> {
    let mut stream = daemon.connect().await?;
    stream.write_all(request).await.map_err(Error::ConnectionBroke)?;
    match read_frame(stream.as_mut(), Client::MAX_ANSWER_BYTES).await {
        // Anything behind a line break would look like another answer to the app.
        Frame::Line(answer) => Ok(answer.into_iter().take_while(|byte| *byte != b'\n').collect()),
        Frame::TooLong => Err(Error::ResponseTooLarge),
        Frame::Ended(_) => Err(Error::Timeout(None)),
        Frame::Failed(error) => Err(Error::Timeout(Some(error))),
    }
}
