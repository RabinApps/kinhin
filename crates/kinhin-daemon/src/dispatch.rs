//! Turns one request line into its answer. Ported from `Daemon.handle`, the gate of `Daemon.EngineRef` and the handler
//! timeout of `RPCServer`.
//!
//! Every call runs in a task of its own, so neither a client that leaves nor a panic can stop it halfway or take
//! something else down. Those tasks are in the server's [`TaskTracker`], which waits for them at the end.

use std::sync::Arc;
use std::time::{Duration, SystemTime};

use kinhin_core::log::Log;
use kinhin_schema::rpc::{LogEntry, PROTOCOL, PingReply, RpcMethod, RpcRequest, RpcResponse};
use kinhin_schema::{DateError, Timestamp, method_spec};
use tokio::sync::{Semaphore, mpsc, oneshot};
use tokio::time::timeout;
use tokio_util::sync::CancellationToken;
use tokio_util::task::TaskTracker;

use crate::call::{Decoded, Undecodable, decode};
use crate::wire::describe;
use crate::without_commands;
use crate::{Answer, Call, Handler, Limits, Refusal};

/// How many log lines `logs` answers.
const LOG_LINES: usize = 300;

/// Answers requests.
pub(crate) struct Dispatcher {
    handler: Arc<dyn Handler>,
    log: Log,
    version: String,
    time_limit: Duration,
    /// One permit per call that does not wait in line, held until it ends, also when its client got a timeout.
    unordered: Arc<Semaphore>,
    /// The line of changes. Its task ends when this is dropped.
    changes: mpsc::Sender<Job>,
    tasks: TaskTracker,
}

/// A call on its way to the handler.
struct Job {
    method: String,
    call: Call,
    handler: Arc<dyn Handler>,
    log: Log,
    tasks: TaskTracker,
    reply: oneshot::Sender<Result<Answer, Refusal>>,
}

impl Dispatcher {
    /// Starts the task that runs changes. Once `stop` is cancelled it finishes the change it is in and drops the ones
    /// that wait.
    pub(crate) fn new(
        handler: Arc<dyn Handler>,
        log: Log,
        version: String,
        limits: &Limits,
        tasks: TaskTracker,
        stop: CancellationToken,
    ) -> Self {
        let (changes, mut waiting) = mpsc::channel::<Job>(limits.waiting_changes.max(1));
        tasks.spawn(async move {
            while let Some(job) = waiting.recv().await {
                if !stop.is_cancelled() {
                    job.run().await;
                }
            }
        });
        Self {
            handler,
            log,
            version,
            time_limit: limits.handler,
            unordered: Arc::new(Semaphore::new(limits.running_calls)),
            changes,
            tasks,
        }
    }

    /// The answer to a request line. Dropping this future does not stop a call that was accepted.
    pub(crate) async fn answer(&self, line: &[u8]) -> RpcResponse {
        let request: RpcRequest = match serde_json::from_slice(line) {
            Ok(request) => request,
            Err(error) => return self.undecodable(&describe(&error)),
        };
        let decoded = if self.serves(&request.method) {
            decode(&request, &self.log)
        } else {
            Err(Undecodable::Method)
        };
        let outcome = match decoded {
            Ok(Decoded::Ping) => Answer::with(&self.ping()),
            Ok(Decoded::Logs) => self.logs(),
            Ok(Decoded::Call(call)) => self.carry_out(&request.method, call).await,
            Err(Undecodable::Payload(hint)) => Err(Refusal::new(hint)),
            Err(Undecodable::Method) => return self.undecodable("unknown method"),
        };
        let (mut payload, mut error) = match outcome {
            Ok(answer) => (answer.into_payload(), None),
            Err(refusal) => (None, Some(refusal.into_reason())),
        };
        // The lines of a log stay as they were written.
        if request.without_commands == Some(true) && !matches!(request.method, RpcMethod::Logs) {
            error = error.map(|error| without_commands::in_text(&error));
            payload = payload.map(without_commands::in_answer);
        }
        RpcResponse {
            ok: error.is_none(),
            error,
            id: request.id,
            payload,
        }
    }

    /// Clients recognize an older daemon by exactly this answer, so an unknown method gets it too.
    fn undecodable(&self, why: &str) -> RpcResponse {
        self.log.warn("rpc", &format!("undecodable request: {why}"));
        RpcResponse {
            error: Some("undecodable request".to_owned()),
            id: -1,
            ok: false,
            payload: None,
        }
    }

    fn serves(&self, method: &RpcMethod) -> bool {
        matches!(method, RpcMethod::Ping | RpcMethod::Logs) || self.handler.methods().contains(method)
    }

    fn ping(&self) -> PingReply {
        let unported = self.handler.unported();
        let served = RpcMethod::KNOWN
            .iter()
            .filter(|method| self.serves(method) && !unported.contains(method));
        PingReply {
            capabilities: Some(served.map(|method| method.as_str().to_owned()).collect()),
            pong: true,
            protocol: Some(PROTOCOL),
            version: Some(self.version.clone()),
        }
    }

    fn logs(&self) -> Result<Answer, Refusal> {
        let entries = self.log.recent(LOG_LINES);
        let entries: Result<Vec<LogEntry>, DateError> = entries
            .iter()
            .map(|entry| {
                date(entry.timestamp).map(|timestamp| LogEntry {
                    component: entry.component.clone(),
                    level: entry.level.as_str().to_owned(),
                    message: entry.message.clone(),
                    seq: entry.seq,
                    timestamp: timestamp.into(),
                })
            })
            .collect();
        Answer::with(&entries?)
    }

    /// Runs `call`, at once or in line, and waits for it for a limited time, which includes the time in line.
    async fn carry_out(&self, method: &RpcMethod, call: Call) -> Result<Answer, Refusal> {
        let method_name = method.as_str();
        let (reply, answer) = oneshot::channel();
        let job = Job {
            method: method_name.to_owned(),
            call,
            handler: Arc::clone(&self.handler),
            log: self.log.clone(),
            tasks: self.tasks.clone(),
            reply,
        };
        let accepted = if method_spec(method).is_some_and(|spec| spec.gated) {
            self.changes.try_send(job).is_ok()
        } else {
            self.run_now(job)
        };
        if !accepted {
            self.log.warn(
                "rpc",
                &format!("refused {method_name}: too many calls have not finished"),
            );
            return Err(Refusal::new("the daemon is busy: too many calls have not finished"));
        }
        let Ok(answered) = timeout(self.time_limit, answer).await else {
            let limit = self.time_limit;
            self.log.warn(
                "rpc",
                &format!("{method_name} did not finish within {limit:?}; answered with a timeout"),
            );
            return Err(Refusal::new(format!("daemon timed out handling {method_name}")));
        };
        // Only a job that was dropped in line gives no answer.
        answered.unwrap_or_else(|_| Err(Refusal::new("the daemon is stopping")))
    }

    fn run_now(&self, job: Job) -> bool {
        let permit = Arc::clone(&self.unordered).try_acquire_owned();
        permit
            .map(|permit| {
                self.tasks.spawn(async move {
                    job.run().await;
                    drop(permit);
                });
            })
            .is_ok()
    }
}

impl Job {
    /// Runs the call to its end, whatever happens to its client meanwhile.
    async fn run(self) {
        let Self {
            method,
            call,
            handler,
            log,
            tasks,
            reply,
        } = self;
        // In a task of its own, so that a panic ends only that.
        let handling = tasks.spawn(async move { handler.handle(call).await });
        let outcome = handling.await.unwrap_or_else(|error| {
            log.error("rpc", &format!("{method} failed: {error}"));
            Err(Refusal::new(format!("the daemon failed while handling {method}")))
        });
        if reply.send(outcome).is_err() {
            log.warn(
                "rpc",
                &format!("dropping late {method} response (client already got a timeout)"),
            );
        }
    }
}

/// A date for the wire.
pub(crate) fn date(time: SystemTime) -> Result<Timestamp, DateError> {
    let seconds = time
        .duration_since(SystemTime::UNIX_EPOCH)
        .map_or_else(|before| -before.duration().as_secs_f64(), |after| after.as_secs_f64());
    Timestamp::from_unix_seconds(seconds)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_log_date_can_lie_before_1970_but_not_after_9999() {
        let second = Duration::from_secs(1);
        let before = date(SystemTime::UNIX_EPOCH - second).unwrap();
        assert_eq!(before.to_iso8601(), "1969-12-31T23:59:59Z");
        let far = SystemTime::UNIX_EPOCH + Duration::from_secs(300_000_000_001);
        assert_eq!(date(far), Err(DateError::OutOfRange));
    }
}
