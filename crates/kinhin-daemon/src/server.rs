//! Accepts connections and answers each one's single request. Ported from `RPCServer.swift`.

use std::io;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::log::Log;
use tokio::io::AsyncWriteExt;
use tokio::sync::Semaphore;
use tokio::time::{sleep, timeout};
use tokio_util::sync::CancellationToken;
use tokio_util::task::TaskTracker;

use crate::dispatch::Dispatcher;
use crate::wire::{Frame, read_frame, response_line};
use crate::{Handler, Incoming, Listen, Stream};

/// What one client, or many, may ask of the server. The defaults are the protocol's.
#[derive(Clone, Debug)]
pub struct Limits {
    /// How many connections may be open. One more is closed without an answer.
    pub connections: usize,
    /// How many bytes a request may have, with its line break. A longer one is closed without an answer.
    pub request_bytes: usize,
    /// How long a client may take to send its whole request. A slower one is closed without an answer.
    pub request: Duration,
    /// How long a call may take, with its time in line, before the client is told that it timed out. It runs on.
    pub handler: Duration,
    /// How long a client may take to read its answer before the connection is closed. No client waits longer than this
    /// for one. Swift has no such limit.
    pub answer: Duration,
    /// How many changes may wait in line, at least one. One more is refused. Swift has no such limit.
    pub waiting_changes: usize,
    /// How many calls that do not wait in line may run, those whose client got a timeout included. One more is refused.
    /// Swift has no such limit.
    pub running_calls: usize,
    /// How long the end of the server waits for what still runs. It is less than the 20 seconds after which launchd kills
    /// a service that does not stop.
    pub shutdown: Duration,
}

impl Default for Limits {
    fn default() -> Self {
        Self {
            connections: 32,
            request_bytes: 1_000_000,
            request: Duration::from_secs(10),
            handler: Duration::from_mins(2),
            answer: Duration::from_mins(1),
            waiting_changes: 64,
            running_calls: 64,
            shutdown: Duration::from_secs(15),
        }
    }
}

/// How the server ended.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[must_use]
pub enum Stopped {
    /// Everything it had started has finished.
    Finished,
    /// Something was still running after [`Limits::shutdown`]. It runs until the process ends.
    OutOfTime,
}

/// The RPC server.
pub struct Server {
    handler: Arc<dyn Handler>,
    log: Log,
    version: String,
    limits: Limits,
}

impl Server {
    /// A server that passes calls to `handler` and reports `version`, the version of kinhin.
    pub fn new(handler: Arc<dyn Handler>, log: Log, version: impl Into<String>) -> Self {
        Self {
            handler,
            log,
            version: version.into(),
            limits: Limits::default(),
        }
    }

    /// The same server with other limits.
    #[must_use]
    pub fn with_limits(self, limits: Limits) -> Self {
        Self { limits, ..self }
    }

    /// Serves until `stop` is cancelled. Then it closes the listener, which removes the socket, drops the connections
    /// whose request has not come and the changes that wait in line, and waits for what runs.
    ///
    /// Do not drop this future: what it started would go on with nobody waiting for it.
    pub async fn serve(self, mut listener: Box<dyn Listen>, stop: CancellationToken) -> Stopped {
        let Self {
            handler,
            log,
            version,
            limits,
        } = self;
        let tasks = TaskTracker::new();
        let dispatcher = Dispatcher::new(handler, log.clone(), version, &limits, tasks.clone(), stop.clone());
        let reception = Reception {
            slots: Arc::new(Semaphore::new(limits.connections)),
            dispatcher: Arc::new(dispatcher),
            log: log.clone(),
            tasks: tasks.clone(),
            stop,
            limits,
        };
        reception.accept_all(listener.as_mut()).await;
        if let Err(error) = listener.close() {
            log.warn("rpc", &format!("could not remove the socket: {error}"));
        }
        let limit = reception.limits.shutdown;
        // The task that runs changes ends when nothing can send it one anymore.
        drop(reception);
        tasks.close();
        if timeout(limit, tasks.wait()).await.is_err() {
            log.warn(
                "rpc",
                &format!("some calls did not finish within {limit:?} of the stop"),
            );
            return Stopped::OutOfTime;
        }
        Stopped::Finished
    }
}

/// The accept loop and what it hands to each connection.
struct Reception {
    slots: Arc<Semaphore>,
    dispatcher: Arc<Dispatcher>,
    log: Log,
    tasks: TaskTracker,
    stop: CancellationToken,
    limits: Limits,
}

impl Reception {
    async fn accept_all(&self, listener: &mut dyn Listen) {
        let mut failures = 0;
        while let Some(accepted) = self.stop.run_until_cancelled(listener.accept()).await {
            match accepted {
                Ok(incoming) => {
                    failures = 0;
                    self.receive(incoming);
                }
                Err(error) => {
                    failures += 1;
                    if failures == 1 {
                        self.log
                            .warn("rpc", &format!("accept failed ({error}); retrying with backoff"));
                    }
                    let pause = sleep(accept_retry_delay(error.kind(), failures));
                    self.stop.run_until_cancelled(pause).await;
                }
            }
        }
    }

    fn receive(&self, incoming: Incoming) {
        let Incoming::Peer(stream) = incoming else {
            self.log.warn("rpc", "dropped a connection from another user");
            return;
        };
        let Ok(slot) = Arc::clone(&self.slots).try_acquire_owned() else {
            let open = self.limits.connections;
            self.log
                .warn("rpc", &format!("dropped a connection: {open} already open"));
            return;
        };
        let connection = Connection {
            stream,
            dispatcher: Arc::clone(&self.dispatcher),
            log: self.log.clone(),
            limits: self.limits.clone(),
        };
        let stop = self.stop.clone();
        self.tasks.spawn(async move {
            connection.serve(stop).await;
            drop(slot);
        });
    }
}

/// How long to wait after `accept` failed `failures` times in a row. A signal or a client that left is tried again at
/// once. Anything else, such as no free file descriptors, would only spin.
fn accept_retry_delay(error: io::ErrorKind, failures: u32) -> Duration {
    if matches!(error, io::ErrorKind::Interrupted | io::ErrorKind::ConnectionAborted) {
        return Duration::ZERO;
    }
    let doublings = failures.saturating_sub(1).min(5);
    Duration::from_millis(50)
        .saturating_mul(2_u32.saturating_pow(doublings))
        .min(Duration::from_secs(1))
}

/// One accepted connection.
struct Connection {
    stream: Box<dyn Stream>,
    dispatcher: Arc<Dispatcher>,
    log: Log,
    limits: Limits,
}

impl Connection {
    /// Reads one request, answers it and closes. The time to read counts from now, for the whole request: a client that
    /// sends a byte now and then runs out of it too.
    async fn serve(mut self, stop: CancellationToken) {
        let request = timeout(
            self.limits.request,
            read_frame(self.stream.as_mut(), self.limits.request_bytes),
        );
        let line = match stop.run_until_cancelled(request).await {
            Some(Ok(Frame::Line(line) | Frame::Ended(line))) if !line.is_empty() => line,
            _ => return,
        };
        let answer = response_line(self.dispatcher.answer(&line).await);
        match timeout(self.limits.answer, send(self.stream.as_mut(), &answer)).await {
            Ok(Ok(())) => {}
            Ok(Err(error)) => self.log.warn("rpc", &format!("could not write response: {error}")),
            Err(_) => self
                .log
                .warn("rpc", "could not write response: the client does not read it"),
        }
    }
}

/// Writes `answer` and says that nothing more comes. A pipe on Windows loses what the client has not read when it closes,
/// so this also waits there until the client has left.
async fn send(stream: &mut dyn Stream, answer: &[u8]) -> io::Result<()> {
    let written = stream.write_all(answer).await;
    // It fails for a client that has left already, which it may do.
    stream.shutdown().await.ok();
    written
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `RPCHardeningTests.testAcceptRetriesAtOnceOnlyForSignalsAndAbortedClients` and
    /// `testAcceptBacksOffExponentiallyUpToASecondOnDescriptorExhaustion`.
    #[test]
    fn accept_backs_off_up_to_a_second_except_for_signals_and_aborted_clients() {
        for kind in [io::ErrorKind::Interrupted, io::ErrorKind::ConnectionAborted] {
            assert_eq!(accept_retry_delay(kind, 5), Duration::ZERO);
        }
        let delays = (1..=10).map(|failures| accept_retry_delay(io::ErrorKind::Other, failures).as_millis());
        assert_eq!(
            delays.collect::<Vec<_>>(),
            [50, 100, 200, 400, 800, 1000, 1000, 1000, 1000, 1000]
        );
        assert_eq!(accept_retry_delay(io::ErrorKind::Other, 0).as_millis(), 50);
    }

    /// Section 1 of `docs/rpc-protocol.md`.
    #[test]
    fn the_default_limits_are_the_protocols() {
        let limits = Limits::default();
        assert_eq!((limits.connections, limits.request_bytes), (32, 1_000_000));
        assert_eq!((limits.request.as_secs(), limits.handler.as_secs()), (10, 120));
    }
}
