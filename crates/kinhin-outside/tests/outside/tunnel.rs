//! `OutsideRunnerTunnelTests`, over streams in memory: nothing leaves this process.

use std::collections::BTreeMap;
use std::io;
use std::net::{IpAddr, SocketAddr};
use std::pin::Pin;
use std::sync::{Arc, Mutex};
use std::task::{Context, Poll};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::log::Log;
use kinhin_outside::tunnel::{Connection, Network, Tunnel};
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWriteExt, DuplexStream, ReadBuf, duplex, join, sink};
use tokio::task::JoinHandle;

use crate::{log, logged};

#[derive(Default)]
struct FakeNetwork {
    names: BTreeMap<&'static str, Vec<&'static str>>,
    /// The other ends of the connections, for the next ones that are dialed.
    remotes: Mutex<Vec<Box<dyn Connection>>>,
    dialed: Mutex<Vec<String>>,
}

#[async_trait]
impl Network for FakeNetwork {
    async fn resolve(&self, host: &str) -> io::Result<Vec<IpAddr>> {
        if let Ok(address) = host.parse() {
            return Ok(vec![address]);
        }
        let found = self.names.get(host).ok_or(io::ErrorKind::HostUnreachable)?;
        Ok(found.iter().map(|address| address.parse().unwrap()).collect())
    }

    async fn dial(&self, address: SocketAddr) -> io::Result<Box<dyn Connection>> {
        self.dialed.lock().unwrap().push(address.to_string());
        let remote = self.remotes.lock().unwrap().pop();
        let remote = remote.ok_or(io::ErrorKind::ConnectionRefused)?;
        Ok(remote)
    }
}

struct Bench {
    network: Arc<FakeNetwork>,
    tunnel: Tunnel,
    log: Log,
}

impl Bench {
    fn new() -> Self {
        let names = BTreeMap::from([
            ("public.test", vec!["1.1.1.1"]),
            ("two.test", vec!["1.1.1.1", "2606:4700:4700::1111"]),
            ("both.test", vec!["1.1.1.1", "127.0.0.1"]),
            ("lan.test", vec!["192.168.1.5"]),
            ("v6.test", vec!["::1"]),
            ("nothing.test", vec![]),
        ]);
        let network = Arc::new(FakeNetwork {
            names,
            ..FakeNetwork::default()
        });
        let (log, _) = log();
        let tunnel = Tunnel {
            instance: "kinhin-1-ab".to_owned(),
            network: network.clone(),
            log: log.clone(),
        };
        Self { network, tunnel, log }
    }

    fn connect(&self) -> (DuplexStream, JoinHandle<()>) {
        let (client, server) = duplex(64 * 1024);
        let tunnel = self.tunnel.clone();
        (client, tokio::spawn(async move { tunnel.serve(server).await }))
    }

    /// A connection to `public.test`: the end of the runner and that of the server.
    async fn open(&self) -> (DuplexStream, DuplexStream, JoinHandle<()>) {
        let (ours, theirs) = duplex(1024);
        self.network.remotes.lock().unwrap().push(Box::new(theirs));
        let (mut client, task) = self.connect();
        client.write_all(&connect_to("public.test:443")).await.unwrap();
        let mut answer = [0; 39];
        client.read_exact(&mut answer).await.unwrap();
        assert_eq!(&answer, b"HTTP/1.1 200 Connection Established\r\n\r\n");
        (client, ours, task)
    }

    /// The status of the answer to `request`.
    async fn ask(&self, request: &[u8]) -> String {
        let (mut client, task) = self.connect();
        client.write_all(request).await.unwrap();
        let mut answer = String::new();
        client.read_to_string(&mut answer).await.unwrap();
        task.await.unwrap();
        let status = answer.strip_prefix("HTTP/1.1 ").unwrap();
        status.split("\r\n").next().unwrap().to_owned()
    }
}

fn connect_to(authority: &str) -> Vec<u8> {
    format!("CONNECT {authority} HTTP/1.1\r\nHost: {authority}\r\n\r\n").into_bytes()
}

#[tokio::test]
async fn every_private_address_and_other_port_is_refused() {
    let bench = Bench::new();
    for authority in [
        "127.0.0.1:443",
        "[::1]:443",
        "[::ffff:127.0.0.1]:443",
        "0.0.0.0:443",
        "169.254.169.254:443",
        "10.0.0.1:443",
        "[fd00::1]:443",
        "lan.test:443",
        "v6.test:443",
        // A name with a public and a private address is refused as a whole.
        "both.test:443",
        "public.test:22",
        "public.test:80",
        "1.1.1.1:8443",
    ] {
        assert_eq!(bench.ask(&connect_to(authority)).await, "403 Forbidden", "{authority}");
    }
    assert!(bench.network.dialed.lock().unwrap().is_empty());
    let said = logged(&bench.log);
    assert!(said.contains(&"the runner's network relay refused lan.test, which resolves to 192.168.1.5".to_owned()));
    assert!(said.contains(&"the runner's network relay refused port 22 of public.test".to_owned()));
}

#[tokio::test]
async fn a_bad_request_is_refused() {
    let bench = Bench::new();
    let endless = "A".repeat(9000);
    let long_name = format!("CONNECT {}:443 HTTP/1.1\r\n\r\n", "a".repeat(254));
    for (request, status) in [
        ("GET http://public.test/ HTTP/1.1\r\n\r\n", "405 Method Not Allowed"),
        ("CONNECT public.test HTTP/1.1\r\n\r\n", "400 Bad Request"),
        ("CONNECT public.test:x HTTP/1.1\r\n\r\n", "400 Bad Request"),
        ("CONNECT public.test:99999 HTTP/1.1\r\n\r\n", "400 Bad Request"),
        ("CONNECT :443 HTTP/1.1\r\n\r\n", "400 Bad Request"),
        ("CONNECT a\u{1}b:443 HTTP/1.1\r\n\r\n", "400 Bad Request"),
        ("CONNECT public.test:443 SPDY/3\r\n\r\n", "400 Bad Request"),
        ("hello\r\n\r\n", "400 Bad Request"),
        (&long_name, "400 Bad Request"),
        (&endless, "400 Bad Request"),
        ("CONNECT missing.test:443 HTTP/1.0\r\n\r\n", "502 Bad Gateway"),
        ("CONNECT nothing.test:443 HTTP/1.0\r\n\r\n", "502 Bad Gateway"),
    ] {
        assert_eq!(bench.ask(request.as_bytes()).await, status, "{request}");
    }
    assert_eq!(bench.ask(b"CONNECT \xFF:443 HTTP/1.1\r\n\r\n").await, "400 Bad Request");
    assert!(bench.network.dialed.lock().unwrap().is_empty());
    // Every address is tried once.
    assert_eq!(bench.ask(&connect_to("two.test:443")).await, "502 Bad Gateway");
    let dialed = bench.network.dialed.lock().unwrap().clone();
    assert_eq!(dialed, ["1.1.1.1:443", "[2606:4700:4700::1111]:443"]);
}

#[tokio::test]
async fn bytes_go_both_ways_until_both_sides_are_done() {
    let bench = Bench::new();
    let (ours, theirs) = duplex(1024);
    bench.network.remotes.lock().unwrap().push(Box::new(theirs));
    let (mut client, task) = bench.connect();
    // What a client sends right behind its request reaches the server too.
    let request = [connect_to("public.test:443"), b"early ".to_vec()].concat();
    client.write_all(&request).await.unwrap();
    client.write_all(b"hello").await.unwrap();
    client.shutdown().await.unwrap();
    let mut server = ours;
    let mut got = String::new();
    server.read_to_string(&mut got).await.unwrap();
    assert_eq!(got, "early hello");
    // The server still answers after the end of the client.
    server.write_all(b"bye").await.unwrap();
    drop(server);
    let mut answer = String::new();
    client.read_to_string(&mut answer).await.unwrap();
    assert_eq!(answer, "HTTP/1.1 200 Connection Established\r\n\r\nbye");
    task.await.unwrap();
}

/// Time is paused: it moves on by itself once nothing else happens.
#[tokio::test(start_paused = true)]
async fn nobody_holds_a_connection_for_ever() {
    let bench = Bench::new();
    // A request that comes byte by byte: each piece in time, and all of it not.
    let (mut client, task) = bench.connect();
    let started = tokio::time::Instant::now();
    while !task.is_finished() {
        let _ = client.write_all(b"C").await;
        tokio::time::sleep(Duration::from_secs(3)).await;
    }
    assert!(started.elapsed() < Duration::from_secs(20));

    // A connection on which nothing moves.
    let (_client, _server, task) = bench.open().await;
    let started = tokio::time::Instant::now();
    task.await.unwrap();
    assert_eq!(started.elapsed().as_secs(), 30 * 60);

    // A server that does not read.
    let (mut client, _server, task) = bench.open().await;
    let started = tokio::time::Instant::now();
    let flood = vec![0; 256 * 1024];
    client.write_all(&flood).await.unwrap_err();
    task.await.unwrap();
    assert_eq!(started.elapsed().as_secs(), 60);
}

#[tokio::test]
async fn a_client_that_leaves_and_one_too_many() {
    let bench = Bench::new();
    let (client, task) = bench.connect();
    drop(client);
    task.await.unwrap();
    let (mut client, server) = duplex(1024);
    bench.tunnel.turn_away(server).await;
    let mut answer = String::new();
    client.read_to_string(&mut answer).await.unwrap();
    assert!(answer.starts_with("HTTP/1.1 503 Service Unavailable\r\n"));
    let said = logged(&bench.log);
    assert_eq!(
        said.last().unwrap(),
        "the runner's network relay refused a connection over the limit"
    );
}

/// The other side reset the connection.
struct Reset;

impl AsyncRead for Reset {
    fn poll_read(self: Pin<&mut Self>, _: &mut Context<'_>, _: &mut ReadBuf<'_>) -> Poll<io::Result<()>> {
        Poll::Ready(Err(io::ErrorKind::ConnectionReset.into()))
    }
}

#[tokio::test]
async fn a_lost_connection_ends_both_directions() {
    let bench = Bench::new();
    // The runner, before its request.
    bench.tunnel.serve(join(Reset, sink())).await;
    assert!(bench.network.dialed.lock().unwrap().is_empty());

    // The server, while nothing comes from the runner.
    let remote = Box::new(join(Reset, sink()));
    bench.network.remotes.lock().unwrap().push(remote);
    let (mut client, task) = bench.connect();
    client.write_all(&connect_to("public.test:443")).await.unwrap();
    task.await.unwrap();

    // The server is gone when the runner writes.
    let (mut client, server, task) = bench.open().await;
    drop(server);
    let _ = client.write_all(b"x").await;
    task.await.unwrap();
}
