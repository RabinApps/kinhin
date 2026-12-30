//! A Relay server that does what a test says, and a listener that is connected to it.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use futures_util::{SinkExt as _, StreamExt as _};
use kinhin_domain::{HostArch, HostFacts, HostOs, OsVersion, RuntimeId, Secret};
use kinhin_forges::ForgeHttp;
use kinhin_forges::relay::{
    FleetFacts, PoolFacts, RelayCredentials, RelayListener, RelayServer, RelaySettings, RelaySnapshot, SaveToken,
};
use serde_json::{Value, json};
use tokio::io::{AsyncReadExt as _, AsyncWriteExt as _};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::{Notify, mpsc};
use tokio::time::timeout;
use tokio_tungstenite::accept_hdr_async;
use tokio_tungstenite::tungstenite::Message;
use tokio_tungstenite::tungstenite::handshake::server::{ErrorResponse, Request, Response};
use tokio_tungstenite::tungstenite::protocol::CloseFrame;

use crate::contract::Contract;
use crate::support::Rig;

/// How long a test waits for what has to happen.
const PATIENCE: Duration = Duration::from_secs(10);

/// What a server does with the next connection.
pub(crate) enum Welcome {
    /// Sends this and hangs up.
    Raw(String),
    /// Opens the socket and never reads it.
    Deaf,
    /// Takes the request and never answers.
    Hang,
}

pub(crate) enum Say {
    Message(Message),
    /// Ends the connection without a word.
    Cut,
}

#[derive(Default)]
struct Shared {
    /// What `/api/openapi.json` holds.
    document: Value,
    /// Whether that is never answered.
    hangs: bool,
    /// How many requests got no answer.
    hanging: usize,
    /// Those of the next connections that are not usual.
    welcomes: Vec<Welcome>,
    refused: Vec<String>,
    /// The first line of each request but those for a connection.
    asked: Vec<String>,
    tokens: Vec<String>,
    speaker: Option<mpsc::UnboundedSender<Say>>,
}

pub(crate) struct Relay {
    pub(crate) address: String,
    shared: Arc<Mutex<Shared>>,
    heard: mpsc::UnboundedReceiver<Value>,
    ended: Arc<Notify>,
    contract: Contract,
}

impl Relay {
    pub(crate) async fn start() -> Self {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let address = format!("http://{}", listener.local_addr().unwrap());
        let shared = Arc::new(Mutex::new(Shared::default()));
        let (hear, heard) = mpsc::unbounded_channel();
        let ended = Arc::new(Notify::new());
        let (state, end) = (Arc::clone(&shared), Arc::clone(&ended));
        tokio::spawn(async move {
            while let Ok((stream, _)) = listener.accept().await {
                tokio::spawn(serve(stream, Arc::clone(&state), hear.clone(), Arc::clone(&end)));
            }
        });
        Self {
            address,
            shared,
            heard,
            ended,
            contract: Contract::load(),
        }
    }

    pub(crate) fn needs(&self, minimum: &str) {
        self.shared.lock().unwrap().document = json!({"info": {"x-clients": {"kinhin": {"min": minimum}}}});
    }

    pub(crate) fn refuse(&self, token: &str) {
        self.shared.lock().unwrap().refused.push(token.to_owned());
    }

    /// Answers no request for the versions it accepts.
    pub(crate) fn hang(&self) {
        self.shared.lock().unwrap().hangs = true;
    }

    /// How many requests got no answer.
    pub(crate) fn hanging(&self) -> usize {
        self.shared.lock().unwrap().hanging
    }

    pub(crate) fn welcome(&self, welcome: Welcome) {
        self.shared.lock().unwrap().welcomes.push(welcome);
    }

    /// The requests but those for a connection.
    pub(crate) fn asked(&self) -> Vec<String> {
        self.shared.lock().unwrap().asked.clone()
    }

    /// The tokens of all connections.
    pub(crate) fn tokens(&self) -> Vec<String> {
        self.shared.lock().unwrap().tokens.clone()
    }

    pub(crate) fn say(&self, say: Say) {
        let shared = self.shared.lock().unwrap();
        shared.speaker.as_ref().unwrap().send(say).unwrap();
    }

    pub(crate) fn send(&self, frame: &Value) {
        self.say(Say::Message(Message::text(frame.to_string())));
    }

    /// Sends `items` on the stream of the connection.
    pub(crate) fn stream(&self, items: &Value) {
        self.send(&json!({"_tag": "Chunk", "requestId": "0", "values": items}));
    }

    /// Returns when the listener has seen it.
    pub(crate) async fn close(&self, code: u16, reason: &str) {
        let frame = CloseFrame {
            code: code.into(),
            reason: reason.to_owned().into(),
        };
        self.say(Say::Message(Message::Close(Some(frame))));
        self.ended().await;
    }

    /// Returns when a connection has ended.
    pub(crate) async fn ended(&self) {
        timeout(PATIENCE, self.ended.notified())
            .await
            .expect("the connection goes on");
    }

    /// The next frame but pings. It has to fit the contract.
    pub(crate) async fn hear(&mut self) -> Value {
        loop {
            let frame = timeout(PATIENCE, self.heard.recv())
                .await
                .expect("kinhin says nothing")
                .unwrap();
            let problems = self.contract.problems(&frame, "SocketClientFrame");
            assert!(problems.is_empty(), "{frame}: {problems:?}");
            let payload = match frame["tag"].as_str() {
                Some("Connect") => Some("ConnectPayload"),
                Some("Status") => Some("StatusPayload"),
                Some("JobUpdate") => Some("JobUpdatePayload"),
                _ => None,
            };
            if let Some(payload) = payload {
                let problems = self.contract.problems(&frame["payload"], payload);
                assert!(problems.is_empty(), "{frame}: {problems:?}");
            }
            if frame["_tag"] != "Ping" {
                return frame;
            }
        }
    }

    /// Skips what comes before the next request or ack called `tag`.
    pub(crate) async fn hear_next(&mut self, tag: &str) -> Value {
        let wait = async {
            loop {
                let frame = self.hear().await;
                if frame["tag"] == tag || frame["_tag"] == tag {
                    return frame;
                }
            }
        };
        // The statuses of a short beat never end.
        let found = timeout(PATIENCE, wait).await;
        found.unwrap_or_else(|_| panic!("kinhin says no {tag}"))
    }

    /// What was heard and not looked at.
    pub(crate) fn rest(&mut self) -> Vec<Value> {
        std::iter::from_fn(|| self.heard.try_recv().ok()).collect()
    }
}

async fn serve(
    mut stream: TcpStream,
    shared: Arc<Mutex<Shared>>,
    hear: mpsc::UnboundedSender<Value>,
    ended: Arc<Notify>,
) {
    const CONNECT: &[u8] = b"GET /api/machines/connect ";
    let mut start = [0; CONNECT.len()];
    while stream.peek(&mut start).await.unwrap_or_default() < start.len() {
        tokio::task::yield_now().await;
    }
    let answer = {
        let mut shared = shared.lock().unwrap();
        if start != CONNECT {
            let body = shared.document.to_string();
            let length = body.len();
            let answer = format!("HTTP/1.1 200 OK\r\nconnection: close\r\ncontent-length: {length}\r\n\r\n{body}");
            Some(if shared.hangs {
                Welcome::Hang
            } else {
                Welcome::Raw(answer)
            })
        } else if shared
            .welcomes
            .first()
            .is_some_and(|welcome| !matches!(welcome, Welcome::Deaf))
        {
            Some(shared.welcomes.remove(0))
        } else {
            None
        }
    };
    if let Some(answer) = answer {
        let mut request = [0; 4096];
        let length = stream.read(&mut request).await.unwrap_or_default();
        let request = String::from_utf8_lossy(&request[..length]).into_owned();
        if !request.as_bytes().starts_with(CONNECT) {
            let line = request.split(" HTTP/").next().unwrap_or_default().to_owned();
            shared.lock().unwrap().asked.push(line);
        }
        if let Welcome::Raw(answer) = answer {
            let _ = stream.write_all(answer.as_bytes()).await;
        } else {
            shared.lock().unwrap().hanging += 1;
            // Until kinhin hangs up.
            let _ = stream.read(&mut [0; 1]).await;
        }
        return;
    }
    #[allow(clippy::result_large_err, reason = "the library wants it so")]
    let check = |request: &Request, response: Response| {
        let token = request.headers()["authorization"].to_str().unwrap();
        let token = token.strip_prefix("Bearer ").unwrap().to_owned();
        let mut shared = shared.lock().unwrap();
        let is_refused = shared.refused.contains(&token);
        shared.tokens.push(token);
        if is_refused {
            let mut refusal = ErrorResponse::new(None);
            *refusal.status_mut() = 401.try_into().unwrap();
            return Err(refusal);
        }
        Ok(response)
    };
    let Ok(mut socket) = accept_hdr_async(stream, check).await else {
        return;
    };
    let (speaker, mut said) = mpsc::unbounded_channel();
    let is_deaf = {
        let mut shared = shared.lock().unwrap();
        shared.speaker = Some(speaker);
        !shared.welcomes.is_empty() && matches!(shared.welcomes.remove(0), Welcome::Deaf)
    };
    loop {
        tokio::select! {
            say = said.recv() => match say {
                // It fails when kinhin hangs up on what it gets.
                Some(Say::Message(message)) => socket.send(message).await.unwrap_or_default(),
                Some(Say::Cut) | None => break,
            },
            message = socket.next(), if !is_deaf => match message {
                Some(Ok(Message::Text(text))) => hear.send(serde_json::from_str(&text).unwrap()).unwrap_or_default(),
                Some(Ok(_)) => {}
                Some(Err(_)) | None => break,
            },
        }
    }
    drop(socket);
    ended.notify_one();
}

/// A listener, and what it called.
pub(crate) struct Machine {
    pub(crate) rig: Rig,
    pub(crate) listener: RelayListener,
    pub(crate) facts: Arc<Mutex<FleetFacts>>,
    pub(crate) saved: Arc<Mutex<Vec<String>>>,
    pub(crate) wakes: Arc<Mutex<usize>>,
}

pub(crate) struct Options {
    pub(crate) version: String,
    pub(crate) facts: FleetFacts,
    pub(crate) beat: Duration,
    pub(crate) claim_limit: Duration,
    /// Instead of a place that takes each token.
    pub(crate) save_token: Option<SaveToken>,
}

impl Default for Options {
    fn default() -> Self {
        Self {
            version: "0.2.0".to_owned(),
            facts: mac(&[(RuntimeId::Tart, 1)]),
            beat: Duration::from_secs(25),
            claim_limit: Duration::from_mins(10),
            save_token: None,
        }
    }
}

/// A Mac whose instances have 4 cores and 8 GB.
pub(crate) fn mac(pools: &[(RuntimeId, usize)]) -> FleetFacts {
    let pool = |slots| PoolFacts {
        slots,
        room: slots,
        cpus: 4,
        memory_mb: 8192,
    };
    FleetFacts {
        host: host(),
        pools: pools
            .iter()
            .map(|(runtime, slots)| (*runtime, pool(*slots)))
            .collect::<BTreeMap<_, _>>(),
        runner_version: "2.330.0".to_owned(),
        takes_other_forges: false,
        disk: None,
    }
}

pub(crate) const fn host() -> HostFacts {
    HostFacts {
        os: HostOs::MacOs,
        arch: HostArch::Arm64,
        memory_gb: 16,
        os_version: OsVersion {
            major: 26,
            minor: 1,
            patch: 0,
        },
    }
}

impl Machine {
    pub(crate) fn new(relay: &Relay, options: Options) -> Self {
        let rig = Rig::new();
        let facts = Arc::new(Mutex::new(options.facts));
        let saved = Arc::new(Mutex::new(Vec::new()));
        let wakes = Arc::new(Mutex::new(0));
        let server = RelayServer::new(Some(&relay.address), false, &*rig.services.redactor).unwrap();
        let token = Secret::new("tok-1".to_owned());
        let settings = RelaySettings {
            account: "relay".to_owned(),
            credentials: RelayCredentials::new(server, "m-1", token).unwrap(),
            version: options.version,
            beat: options.beat,
            claim_limit: options.claim_limit,
            facts: {
                let facts = Arc::clone(&facts);
                Arc::new(move || facts.lock().unwrap().clone())
            },
            save_token: options.save_token.unwrap_or_else(|| {
                let saved = Arc::clone(&saved);
                Arc::new(move |token| {
                    saved.lock().unwrap().push(token.expose().clone());
                    Ok(())
                })
            }),
            wake: {
                let wakes = Arc::clone(&wakes);
                Arc::new(move || *wakes.lock().unwrap() += 1)
            },
        };
        let http = ForgeHttp::new(rig.services.clone()).unwrap();
        Self {
            listener: RelayListener::new(http, settings),
            rig,
            facts,
            saved,
            wakes,
        }
    }

    /// Waits until the listener is as `is_there` says.
    pub(crate) async fn until(&self, is_there: impl Fn(&RelaySnapshot) -> bool) -> RelaySnapshot {
        let wait = async {
            loop {
                let snapshot = self.listener.snapshot();
                if is_there(&snapshot) {
                    return snapshot;
                }
                tokio::time::sleep(Duration::from_millis(2)).await;
            }
        };
        let found = timeout(PATIENCE, wait).await;
        found.unwrap_or_else(|_| panic!("still {:?}\n{:#?}", self.listener.snapshot(), self.rig.log()))
    }

    pub(crate) fn has_logged(&self, text: &str) -> bool {
        self.rig.log().iter().any(|line| line.contains(text))
    }
}
