//! Real sockets, below a folder of the test.

use std::os::unix::fs::PermissionsExt as _;
use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};

use async_trait::async_trait;
use kinhin_outside::frame::{Frame, Stream, receive, send};
use kinhin_outside::tunnel::{Connection, Network};
use kinhin_outside::unix::sockets::{Listener, Service, SystemNetwork, relay_command, serve};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, UnixStream};
use tokio::sync::Notify;
use tokio_util::sync::CancellationToken;

/// Answers a call with 7 once it was told to go on.
#[derive(Default)]
struct Slow {
    go_on: Notify,
    served: AtomicUsize,
}

#[async_trait]
impl Service for Slow {
    async fn serve(&self, mut stream: Box<dyn Connection>) {
        receive(&mut stream).await.unwrap();
        self.go_on.notified().await;
        send(&mut stream, &Frame::Output(Stream::Stdout, Vec::new()))
            .await
            .unwrap();
        send(&mut stream, &Frame::Exit(7)).await.unwrap();
        self.served.fetch_add(1, Ordering::SeqCst);
    }

    async fn turn_away(&self, mut stream: Box<dyn Connection>) {
        stream.write_all(b"full").await.unwrap();
    }
}

#[tokio::test]
async fn a_socket_serves_this_user_and_so_many_at_once() {
    let folder = tempfile::tempdir().unwrap();
    let path = folder.path().join("s").to_str().unwrap().to_owned();
    let listener = Listener::own(&path).unwrap();
    assert_eq!(std::fs::metadata(&path).unwrap().permissions().mode() & 0o777, 0o600);
    // One of an earlier runner makes room.
    let listener = {
        drop(listener);
        Listener::own(&path).unwrap()
    };
    Listener::own("/missing/s").unwrap_err();
    let (slow, stop) = (Arc::new(Slow::default()), CancellationToken::new());
    let serving = tokio::spawn({
        let (slow, stop) = (slow.clone(), stop.clone());
        async move { serve(listener, slow, 1, &stop).await }
    });

    let mut first = UnixStream::connect(&path).await.unwrap();
    let mut second = UnixStream::connect(&path).await.unwrap();
    let mut answer = String::new();
    second.read_to_string(&mut answer).await.unwrap();
    assert_eq!(answer, "full");
    // The one that is being served ends in peace.
    stop.cancel();
    send(&mut first, &Frame::Request(Vec::new())).await.unwrap();
    slow.go_on.notify_one();
    serving.await.unwrap();
    assert_eq!(slow.served.load(Ordering::SeqCst), 1);
}

#[tokio::test]
async fn another_user_gets_no_answer() {
    let folder = tempfile::tempdir().unwrap();
    let path = folder.path().join("s").to_str().unwrap().to_owned();
    // This user is another one to it.
    let own = rustix::process::geteuid().as_raw();
    let listener = Listener::Own(tokio::net::UnixListener::bind(&path).unwrap(), own + 1);
    let stop = CancellationToken::new();
    let serving = tokio::spawn({
        let stop = stop.clone();
        async move { serve(listener, Arc::new(Slow::default()), 1, &stop).await }
    });
    let mut refused = UnixStream::connect(&path).await.unwrap();
    assert_eq!(refused.read(&mut [0; 4]).await.unwrap(), 0);
    stop.cancel();
    serving.await.unwrap();
}

#[tokio::test]
async fn a_shim_reaches_the_helper_through_the_socket() {
    let folder = tempfile::tempdir().unwrap();
    let path = folder.path().join("s").to_str().unwrap().to_owned();
    let words = [&path, "tart", "list"].map(str::to_owned);
    assert_eq!(relay_command(&words[..1]).await, 1);
    // Nobody is there yet.
    assert_eq!(relay_command(&words).await, 1);
    let listener = Listener::own(&path).unwrap();
    let (slow, stop) = (Arc::new(Slow::default()), CancellationToken::new());
    slow.go_on.notify_one();
    let serving = tokio::spawn({
        let stop = stop.clone();
        async move { serve(listener, slow, 1, &stop).await }
    });
    assert_eq!(relay_command(&words).await, 7);
    stop.cancel();
    serving.await.unwrap();
}

#[tokio::test]
async fn the_network_of_this_machine() {
    let address = SystemNetwork.resolve("127.0.0.1").await.unwrap();
    assert_eq!(address, ["127.0.0.1".parse::<std::net::IpAddr>().unwrap()]);
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let address = listener.local_addr().unwrap();
    let mut remote = SystemNetwork.dial(address).await.unwrap();
    let (mut accepted, _) = listener.accept().await.unwrap();
    remote.write_all(b"x").await.unwrap();
    assert_eq!(accepted.read_u8().await.unwrap(), b'x');
    drop(listener);
    assert!(SystemNetwork.dial(address).await.is_err());
}

/// The way to the internet of a runner on a Mac.
#[tokio::test]
async fn a_port_serves_this_machine() {
    let (listener, port) = Listener::loopback().unwrap();
    let (slow, stop) = (Arc::new(Slow::default()), CancellationToken::new());
    slow.go_on.notify_one();
    let serving = tokio::spawn({
        let (slow, stop) = (slow.clone(), stop.clone());
        async move { serve(listener, slow, 1, &stop).await }
    });
    let mut stream = tokio::net::TcpStream::connect(("127.0.0.1", port)).await.unwrap();
    send(&mut stream, &Frame::Request(Vec::new())).await.unwrap();
    let mut answer = Vec::new();
    stream.read_to_end(&mut answer).await.unwrap();
    assert!(!answer.is_empty());
    stop.cancel();
    serving.await.unwrap();
    assert_eq!(slow.served.load(Ordering::SeqCst), 1);
}
