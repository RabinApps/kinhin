//! A daemon that a restart talks to. `DaemonRestartTests.FakeDaemon`.

use std::collections::VecDeque;
use std::path::PathBuf;
use std::sync::{Arc, Mutex};

use async_trait::async_trait;
use kinhin_daemon::{Client, Connect, Error, Stream};
use kinhin_schema::Base64Json;
use serde_json::{Value, json};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader, duplex, split};
use tokio_util::sync::CancellationToken;

/// An answer to `status` or `ping`, or `None` when nobody is there.
type Said = Option<Value>;

#[derive(Default)]
pub struct FakeDaemon {
    statuses: Mutex<VecDeque<Said>>,
    pings: Mutex<VecDeque<Said>>,
    rejected: Vec<&'static str>,
    sent: Mutex<Vec<String>>,
    /// The request that never gets an answer, because the user gives up just then.
    gives_up: Mutex<Option<(usize, CancellationToken)>>,
}

/// A fleet with instances in these phases.
pub fn fleet(running: bool, paused: bool, phases: &[&str]) -> Value {
    let records: Vec<_> = phases
        .iter()
        .map(|phase| json!({"id": "kinhin-1", "phase": phase, "createdAt": 0.0, "updatedAt": 0.0}))
        .collect();
    json!({
        "running": running, "paused": paused, "queueDepth": 0, "desired": 0, "capacityCap": 0, "jobCapacity": 0,
        "records": records, "updatedAt": 0.0,
    })
}

pub fn with_tasks(tasks: i64) -> Value {
    let mut fleet = fleet(true, false, &[]);
    fleet["runningTasks"] = json!(tasks);
    fleet
}

/// A daemon that makes an image, or does no more work.
pub fn at_work(is_working: bool) -> Value {
    let mut fleet = with_tasks(0);
    if is_working {
        fleet["machineJob"] = json!("prepare_image");
    }
    fleet
}

/// A daemon whose benchmark holds its fleet.
pub fn measuring() -> Value {
    let mut fleet = fleet(true, true, &[]);
    fleet["machineJob"] = json!("benchmark");
    fleet
}

impl FakeDaemon {
    /// Answers `status` with each of these in turn, then with the last.
    pub fn new(statuses: impl IntoIterator<Item = Said>) -> Self {
        Self {
            statuses: Mutex::new(statuses.into_iter().collect()),
            pings: Mutex::new([Some(json!({"pong": true, "version": "9.9.9"}))].into()),
            ..Self::default()
        }
    }

    pub fn with_pings(self, pings: impl IntoIterator<Item = Said>) -> Self {
        Self {
            pings: Mutex::new(pings.into_iter().collect()),
            ..self
        }
    }

    pub fn rejecting(self, rejected: &[&'static str]) -> Self {
        Self {
            rejected: rejected.to_vec(),
            ..self
        }
    }

    /// At the `nth` request, 1 being the first, `cancel` is cancelled and no answer comes.
    pub fn giving_up_at(self, nth: usize, cancel: &CancellationToken) -> Self {
        Self {
            gives_up: Mutex::new(Some((nth, cancel.clone()))),
            ..self
        }
    }

    /// Whether this request gets no answer.
    fn gives_up_now(&self) -> bool {
        let mut gives_up = self.gives_up.lock().unwrap();
        let Some((left, cancel)) = gives_up.as_mut() else {
            return false;
        };
        *left -= 1;
        if *left > 0 {
            return false;
        }
        cancel.cancel();
        *gives_up = None;
        true
    }

    /// The methods it was asked for that change something.
    pub fn sent(&self) -> Vec<String> {
        let sent = self.sent.lock().unwrap().clone();
        sent.into_iter().filter(|method| method != "ping").collect()
    }

    pub fn pings(&self) -> usize {
        self.sent
            .lock()
            .unwrap()
            .iter()
            .filter(|method| *method == "ping")
            .count()
    }

    fn answer(&self, method: &str) -> Option<Value> {
        let next = |answers: &Mutex<VecDeque<Said>>| {
            let mut answers = answers.lock().unwrap();
            if answers.len() > 1 {
                answers.pop_front().unwrap()
            } else {
                answers[0].clone()
            }
        };
        if method == "status" {
            return next(&self.statuses).as_ref().map(payload);
        }
        self.sent.lock().unwrap().push(method.to_owned());
        if method == "ping" {
            return next(&self.pings).as_ref().map(payload);
        }
        if self.rejected.contains(&method) {
            return Some(json!({"id": 1, "ok": false, "error": "undecodable request"}));
        }
        Some(json!({"id": 1, "ok": true}))
    }
}

fn payload(document: &Value) -> Value {
    let payload = Base64Json::from_document(serde_json::to_vec(document).unwrap());
    json!({"id": 1, "ok": true, "payload": payload})
}

pub struct Address(pub Arc<FakeDaemon>);

pub fn client(daemon: &Arc<FakeDaemon>) -> Client {
    Client::over(Arc::new(Address(daemon.clone())))
}

#[async_trait]
impl Connect for Address {
    async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
        let (ours, theirs) = duplex(64 * 1024);
        let daemon = self.0.clone();
        tokio::spawn(async move {
            let (read, mut write) = split(theirs);
            let request = BufReader::new(read).lines().next_line().await.unwrap().unwrap();
            let request: Value = serde_json::from_str(&request).unwrap();
            if daemon.gives_up_now() {
                std::future::pending::<()>().await;
            }
            // Without an answer the connection just ends, as with a daemon that is gone.
            if let Some(answer) = daemon.answer(request["method"].as_str().unwrap()) {
                write.write_all(format!("{answer}\n").as_bytes()).await.unwrap();
            }
        });
        Ok(Box::new(ours))
    }
}

/// Nobody listens.
pub struct Nobody;

#[async_trait]
impl Connect for Nobody {
    async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
        Err(Error::ConnectionFailed {
            path: PathBuf::from("daemon.sock"),
            source: None,
        })
    }
}
