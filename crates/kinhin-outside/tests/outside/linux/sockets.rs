//! Real sockets, below a folder of the test.

use std::os::unix::fs::PermissionsExt as _;
use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};

use async_trait::async_trait;
use kinhin_outside::frame::{Frame, Stream, receive, send};
use kinhin_outside::linux::sockets::{Service, SystemNetwork, listen, relay_command, serve};
use kinhin_outside::tunnel::Network;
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
    async fn serve(&self, mut stream: UnixStream) {
        receive(&mut stream).await.unwrap();
        self.go_on.notified().await;
        send(&mut stream, &Frame::Output(Stream::Stdout, Vec::new()))
            .await
            .unwrap();
        send(&mut stream, &Frame::Exit(7)).await.unwrap();
        self.served.fetch_add(1, Ordering::SeqCst);
    }

    async fn turn_away(&self, mut stream: UnixStream) {
        stream.write_all(b"full").await.unwrap();
    }
}

fn own() -> u32 {
    rustix::process::geteuid().as_raw()
}

#[tokio::test]
async fn a_socket_serves_this_user_and_so_many_at_once() {
    let folder = tempfile::tempdir().unwrap();
    let path = folder.path().join("s").to_str().unwrap().to_owned();
    let listener = listen(&path).unwrap();
    assert_eq!(std::fs::metadata(&path).unwrap().permissions().mode() & 0o777, 0o600);
    // One of an earlier runner makes room.
    let listener = {
        drop(listener);
        listen(&path).unwrap()
    };
    listen("/missing/s").unwrap_err();
    let (slow, stop) = (Arc::new(Slow::default()), CancellationToken::new());
    let serving = tokio::spawn({
        let (slow, stop) = (slow.clone(), stop.clone());
        async move { serve(listener, own(), slow, 1, &stop).await }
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
    let listener = listen(&path).unwrap();
    let stop = CancellationToken::new();
    let serving = tokio::spawn({
        let stop = stop.clone();
        // This user is another one to it.
        async move { serve(listener, own() + 1, Arc::new(Slow::default()), 1, &stop).await }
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
    let listener = listen(&path).unwrap();
    let (slow, stop) = (Arc::new(Slow::default()), CancellationToken::new());
    slow.go_on.notify_one();
    let serving = tokio::spawn({
        let stop = stop.clone();
        async move { serve(listener, own(), slow, 1, &stop).await }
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
