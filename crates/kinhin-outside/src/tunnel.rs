//! The runner's only way to the internet: an HTTPS `CONNECT` relay, which decides where a connection goes. Port 443 of a
//! name whose every address is public. It resolves the name itself and connects to exactly the addresses it checked, so a
//! name cannot change its answer in between. It never reads what it passes on, and logs only what it refuses.

use std::io;
use std::net::{IpAddr, SocketAddr};
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::log::Log;
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt, split};
use tokio::sync::watch;
use tokio::time::timeout;

use crate::address::is_public;
use crate::text::shown;

/// How many connections it serves at once. The runner keeps a handful open.
pub const MAXIMUM_CONNECTIONS: usize = 64;
const PORT: u16 = 443;
const MAXIMUM_REQUEST: usize = 8 * 1024;
/// For all of a request, not for each piece of it.
const REQUEST_TIME: Duration = Duration::from_secs(10);
/// How long a side may take to read what is passed on.
const WRITE_TIME: Duration = Duration::from_mins(1);
/// The runner's websocket pings well inside this. Anything quiet for longer is gone.
const IDLE_TIME: Duration = Duration::from_mins(30);

/// A connection both ways.
pub trait Connection: AsyncRead + AsyncWrite + Unpin + Send {}

impl<T: AsyncRead + AsyncWrite + Unpin + Send> Connection for T {}

/// The names and the connections of this machine.
#[async_trait]
pub trait Network: Send + Sync {
    /// Every address of `host`.
    async fn resolve(&self, host: &str) -> io::Result<Vec<IpAddr>>;
    /// Connects, or fails soon.
    async fn dial(&self, address: SocketAddr) -> io::Result<Box<dyn Connection>>;
}

/// The relay of one instance.
#[derive(Clone)]
pub struct Tunnel {
    /// The instance, for the log.
    pub instance: String,
    /// The machine.
    pub network: Arc<dyn Network>,
    /// Gets what is refused.
    pub log: Log,
}

/// Why a request goes nowhere.
#[derive(Debug, PartialEq, Eq)]
struct Refusal {
    status: &'static str,
    why: String,
}

impl Refusal {
    fn new(status: &'static str, why: impl Into<String>) -> Self {
        Self {
            status,
            why: why.into(),
        }
    }

    fn unreadable() -> Self {
        Self::new(BAD_REQUEST, "a request it could not read")
    }
}

const BAD_REQUEST: &str = "400 Bad Request";
const FORBIDDEN: &str = "403 Forbidden";
const BAD_GATEWAY: &str = "502 Bad Gateway";

impl Tunnel {
    /// Serves one connection of the runner to its end.
    pub async fn serve(&self, mut client: impl Connection) {
        match self.open(&mut client).await {
            Ok((remote, early)) => pass_on(client, remote, &early).await,
            Err(refusal) => self.refuse(client, &refusal).await,
        }
    }

    /// Turns `client` away because there are too many already.
    pub async fn turn_away(&self, client: impl Connection) {
        let refusal = Refusal::new("503 Service Unavailable", "a connection over the limit");
        self.refuse(client, &refusal).await;
    }

    async fn refuse(&self, mut client: impl Connection, refusal: &Refusal) {
        let Refusal { status, why } = refusal;
        let text = format!("the runner's network relay refused {why}");
        self.log.warn(&self.instance, &text);
        let answer = format!("HTTP/1.1 {status}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
        // A client that is gone needs no answer.
        drop(timeout(WRITE_TIME, client.write_all(answer.as_bytes())).await);
        drop(timeout(WRITE_TIME, client.shutdown()).await);
    }

    /// Where the client wants to go, once it may, and what it already sent after its request.
    async fn open(&self, client: &mut impl Connection) -> Result<(Box<dyn Connection>, Vec<u8>), Refusal> {
        let request = timeout(REQUEST_TIME, read_request(client)).await;
        let (head, early) = request.ok().flatten().ok_or_else(Refusal::unreadable)?;
        let (host, port) = target(&head)?;
        if port != PORT {
            return Err(Refusal::new(FORBIDDEN, format!("port {port} of {host}")));
        }
        let addresses = self.network.resolve(&host).await.unwrap_or_default();
        if addresses.is_empty() {
            return Err(Refusal::new(BAD_GATEWAY, format!("{host}, which does not resolve")));
        }
        // One private answer is enough: a name that also points here is not asked again.
        if let Some(inside) = addresses.iter().find(|address| !is_public(**address)) {
            let why = format!("{host}, which resolves to {inside}");
            return Err(Refusal::new(FORBIDDEN, why));
        }
        for address in addresses {
            if let Ok(remote) = self.network.dial(SocketAddr::new(address, port)).await {
                return Ok((remote, early));
            }
        }
        Err(Refusal::new(BAD_GATEWAY, format!("{host}, which did not answer")))
    }
}

/// The head up to its blank line, and what came after it. `None` for one that never ends or is no text.
async fn read_request(client: &mut (impl AsyncRead + Unpin)) -> Option<(String, Vec<u8>)> {
    const END: &[u8] = b"\r\n\r\n";
    let mut received = Vec::new();
    while received.len() < MAXIMUM_REQUEST {
        let count = client.read_buf(&mut received).await.ok()?;
        if count == 0 {
            return None;
        }
        if let Some(end) = received.windows(END.len()).position(|bytes| bytes == END) {
            let early = received.split_off(end + END.len());
            return String::from_utf8(received).ok().map(|head| (head, early));
        }
    }
    None
}

/// `CONNECT host:port HTTP/1.x`. The headers after it are not needed.
fn target(head: &str) -> Result<(String, u16), Refusal> {
    let line = head.split("\r\n").next().unwrap_or_default();
    let parts: Vec<_> = line.split(' ').collect();
    let [method, authority, "HTTP/1.1" | "HTTP/1.0"] = parts.as_slice() else {
        return Err(Refusal::unreadable());
    };
    if *method != "CONNECT" {
        return Err(Refusal::new("405 Method Not Allowed", "a request other than CONNECT"));
    }
    let target = authority.rsplit_once(':');
    let target = target.and_then(|(host, port)| port.parse().ok().map(|port| (host, port)));
    let (host, port) = target.ok_or_else(|| Refusal::new(BAD_REQUEST, "a CONNECT without a port"))?;
    let bare = host.strip_prefix('[').and_then(|host| host.strip_suffix(']'));
    let host = bare.unwrap_or(host);
    let is_plain = |byte: u8| byte.is_ascii_alphanumeric() || b".-:_".contains(&byte);
    if !(1..=253).contains(&host.len()) || !host.bytes().all(is_plain) {
        return Err(Refusal::new(
            BAD_REQUEST,
            format!("a CONNECT to a malformed name ({})", shown(host, 80)),
        ));
    }
    Ok((host.to_owned(), port))
}

/// Passes bytes both ways until both sides are done, one does not read any more, or nothing moved for a long time.
async fn pass_on(client: impl Connection, remote: Box<dyn Connection>, early: &[u8]) {
    let (mut from_client, mut to_client) = split(client);
    let (mut from_remote, mut to_remote) = split(remote);
    let (moved, mut movement) = watch::channel(());
    let established = b"HTTP/1.1 200 Connection Established\r\n\r\n";
    let there = pass(early, &mut from_client, &mut to_remote, &moved);
    let back = pass(established, &mut from_remote, &mut to_client, &moved);
    tokio::select! {
        _ = async { tokio::try_join!(there, back) } => {}
        () = async { while timeout(IDLE_TIME, movement.changed()).await.is_ok() {} } => {}
    }
}

/// One direction, after `first`. The end of one side goes on to the other, which can still answer.
async fn pass(
    first: &[u8],
    from: &mut (impl AsyncRead + Unpin),
    to: &mut (impl AsyncWrite + Unpin),
    moved: &watch::Sender<()>,
) -> io::Result<()> {
    let mut data = Vec::with_capacity(64 * 1024);
    data.extend(first);
    loop {
        timeout(WRITE_TIME, to.write_all(&data)).await??;
        data.clear();
        if from.read_buf(&mut data).await? == 0 {
            return to.shutdown().await;
        }
        moved.send_replace(());
    }
}
