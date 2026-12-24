//! An engine that a test scripts, a transport in memory, and a server between the two.

use std::io;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::clock::{Clock, SystemClock};
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::redact::LogRedactor;
use kinhin_daemon::{
    Answer, Call, Client, Connect, Error, Handler, Incoming, Limits, Listen, Refusal, Server, Stopped, Stream,
};
use kinhin_schema::rpc::{RpcMethod, RpcResponse};
use serde_json::{Value, json};
use tokio::io::{AsyncReadExt, AsyncWriteExt, DuplexStream, duplex};
use tokio::sync::{mpsc, oneshot};
use tokio::task::JoinHandle;
use tokio_util::sync::CancellationToken;

/// How many bytes a connection in memory holds that nobody has read yet.
pub const PIPE_BYTES: usize = 64 * 1024;

/// A log that writes nowhere and keeps its lines in memory.
pub fn quiet_log() -> Log {
    log_with(Arc::new(SystemClock::new()))
}

pub fn log_with(clock: Arc<dyn Clock>) -> Log {
    let options = LogOptions {
        echo: false,
        ..LogOptions::default()
    };
    Log::new(
        options,
        Arc::new(LogRedactor::new().unwrap()),
        clock,
        Box::new(io::sink()),
    )
    .0
}

/// The log's lines so far.
pub fn lines(log: &Log) -> Vec<String> {
    log.recent(usize::MAX)
        .iter()
        .map(|entry| entry.message.clone())
        .collect()
}

/// What the engine does with the next call of one kind.
enum Script {
    Answer(Value),
    Refuse(String),
    Panic,
    Hold(oneshot::Sender<()>, oneshot::Receiver<()>),
}

/// An engine that answers every call with nothing, unless it is told otherwise, and records what it does.
#[derive(Default)]
pub struct Engine {
    methods: Option<Vec<RpcMethod>>,
    scripts: Mutex<Vec<(Call, Script)>>,
    calls: Mutex<Vec<Call>>,
    events: Mutex<Vec<String>>,
}

/// A call that waits inside the engine.
pub struct Held {
    started: oneshot::Receiver<()>,
    release: oneshot::Sender<()>,
}

impl Held {
    /// Waits until the engine is in the call.
    pub async fn started(&mut self) {
        (&mut self.started).await.unwrap();
    }

    /// Lets the call finish.
    pub fn release(self) {
        self.release.send(()).unwrap();
    }
}

impl Engine {
    /// An engine that serves only `methods`.
    pub fn serving(methods: Vec<RpcMethod>) -> Self {
        Self {
            methods: Some(methods),
            ..Self::default()
        }
    }

    pub fn answer(&self, call: Call, payload: Value) {
        self.script(call, Script::Answer(payload));
    }

    pub fn refuse(&self, call: Call, reason: &str) {
        self.script(call, Script::Refuse(reason.to_owned()));
    }

    pub fn panic(&self, call: Call) {
        self.script(call, Script::Panic);
    }

    pub fn hold(&self, call: Call) -> Held {
        let (send_started, started) = oneshot::channel();
        let (release, wait) = oneshot::channel();
        self.script(call, Script::Hold(send_started, wait));
        Held { started, release }
    }

    fn script(&self, call: Call, script: Script) {
        self.scripts.lock().unwrap().push((call, script));
    }

    /// The calls it got.
    pub fn calls(&self) -> Vec<Call> {
        self.calls.lock().unwrap().clone()
    }

    /// `+` and the call when it starts, `-` when it ends.
    pub fn events(&self) -> Vec<String> {
        self.events.lock().unwrap().clone()
    }

    fn record(&self, sign: char, call: &Call) {
        self.events.lock().unwrap().push(format!("{sign}{call:?}"));
    }

    fn next_script(&self, call: &Call) -> Option<Script> {
        let mut scripts = self.scripts.lock().unwrap();
        let index = scripts.iter().position(|(wanted, _)| wanted == call)?;
        Some(scripts.remove(index).1)
    }
}

#[async_trait]
impl Handler for Engine {
    fn methods(&self) -> &[RpcMethod] {
        self.methods.as_deref().unwrap_or(RpcMethod::KNOWN)
    }

    async fn handle(&self, call: Call) -> Result<Answer, Refusal> {
        self.record('+', &call);
        self.calls.lock().unwrap().push(call.clone());
        let outcome = match self.next_script(&call) {
            None => Ok(Answer::empty()),
            Some(Script::Answer(payload)) => Answer::with(&payload),
            Some(Script::Refuse(reason)) => Err(Refusal::new(reason)),
            Some(Script::Panic) => panic!("the engine is broken"),
            Some(Script::Hold(started, release)) => {
                started.send(()).ok();
                release.await.ok();
                Ok(Answer::empty())
            }
        };
        self.record('-', &call);
        outcome
    }
}

/// The client's side of a transport in memory.
#[derive(Clone)]
pub struct Memory(mpsc::Sender<io::Result<Incoming>>);

impl Memory {
    /// A connection to the server. It is closed already when the server is gone.
    pub async fn open(&self) -> DuplexStream {
        let (ours, theirs) = duplex(PIPE_BYTES);
        self.0.send(Ok(Incoming::Peer(Box::new(theirs)))).await.ok();
        ours
    }

    /// Makes `accept` return this.
    pub async fn deliver(&self, accepted: io::Result<Incoming>) {
        self.0.send(accepted).await.unwrap();
    }
}

#[async_trait]
impl Connect for Memory {
    async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
        Ok(Box::new(self.open().await))
    }
}

struct MemoryListener {
    incoming: mpsc::Receiver<io::Result<Incoming>>,
    closed: Arc<AtomicBool>,
    close: io::Result<()>,
}

#[async_trait]
impl Listen for MemoryListener {
    async fn accept(&mut self) -> io::Result<Incoming> {
        match self.incoming.recv().await {
            Some(accepted) => accepted,
            None => std::future::pending().await,
        }
    }

    fn close(self: Box<Self>) -> io::Result<()> {
        self.closed.store(true, Ordering::SeqCst);
        let Self {
            mut incoming, close, ..
        } = *self;
        incoming.close();
        // Dropping the receiver can leave a connection behind that is being sent right now, and nobody would close it.
        tokio::spawn(async move { while incoming.recv().await.is_some() {} });
        close
    }
}

/// A running server.
pub struct Daemon {
    pub engine: Arc<Engine>,
    pub memory: Memory,
    pub client: Client,
    pub log: Log,
    pub stop: CancellationToken,
    pub listener_closed: Arc<AtomicBool>,
    serving: JoinHandle<Stopped>,
}

/// How a server is set up.
pub struct Setup {
    pub engine: Engine,
    pub limits: Limits,
    pub log: Log,
    pub close: io::Result<()>,
}

impl Default for Setup {
    fn default() -> Self {
        Self {
            engine: Engine::default(),
            limits: Limits::default(),
            log: quiet_log(),
            close: Ok(()),
        }
    }
}

impl Setup {
    pub fn start(self) -> Daemon {
        let (sender, incoming) = mpsc::channel(256);
        let memory = Memory(sender);
        let engine = Arc::new(self.engine);
        let stop = CancellationToken::new();
        let listener_closed = Arc::new(AtomicBool::new(false));
        let listener = MemoryListener {
            incoming,
            closed: Arc::clone(&listener_closed),
            close: self.close,
        };
        let handler: Arc<dyn Handler> = engine.clone();
        let server = Server::new(handler, self.log.clone(), "1.2.3").with_limits(self.limits);
        Daemon {
            engine,
            client: Client::over(Arc::new(memory.clone())),
            memory,
            log: self.log,
            serving: tokio::spawn(server.serve(Box::new(listener), stop.clone())),
            stop,
            listener_closed,
        }
    }
}

impl Daemon {
    pub fn start() -> Self {
        Setup::default().start()
    }

    /// Sends `bytes` on a connection of its own and returns all that comes back until the server closes it. The sending
    /// side stays open.
    pub async fn exchange(&self, bytes: &[u8]) -> String {
        let mut stream = self.memory.open().await;
        // The server may close before it has read everything.
        stream.write_all(bytes).await.ok();
        read_all(&mut stream).await
    }

    /// Calls `method` in a task of its own, with a client that waits for as long as it takes.
    pub fn call(&self, method: RpcMethod, payload: Option<Value>) -> JoinHandle<RpcResponse> {
        let client = self.client.clone();
        let payload = payload.map(|payload| kinhin_daemon::document(&payload).unwrap());
        tokio::spawn(async move { client.send(method, payload, Duration::MAX).await.unwrap() })
    }

    /// Whether the server answers a ping.
    pub async fn is_alive(&self) -> bool {
        self.client.is_alive().await
    }

    /// Waits until the engine recorded `event`. The tasks in between need no time, only turns.
    pub async fn until(&self, event: &str) {
        while !self.engine.events().iter().any(|seen| seen == event) {
            tokio::task::yield_now().await;
        }
    }

    /// Asks the server to stop and waits for its end.
    pub async fn stop(self) -> Stopped {
        self.stop.cancel();
        self.serving.await.unwrap()
    }
}

/// What the server sends until it closes. A connection that breaks ends there too.
pub async fn read_all(stream: &mut (impl tokio::io::AsyncRead + Unpin)) -> String {
    let mut bytes = Vec::new();
    stream.read_to_end(&mut bytes).await.ok();
    String::from_utf8(bytes).unwrap()
}

/// `response` as JSON, with its payload decoded.
pub fn shown(response: &RpcResponse) -> Value {
    let payload = response.payload.as_ref();
    json!({
        "ok": response.ok,
        "error": response.error,
        "payload": payload.map(|payload| serde_json::from_slice::<Value>(payload.document()).unwrap()),
    })
}

/// How `response` reads when it is a refusal.
pub fn refused(reason: &str) -> Value {
    json!({"ok": false, "error": reason, "payload": null})
}

/// A successful answer without a payload.
pub fn done() -> Value {
    json!({"ok": true, "error": null, "payload": null})
}
