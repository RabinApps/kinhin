//! The named pipe on Windows: what `socket.rs` tests of the Unix socket. The unit tests in `src/transport/windows.rs` have
//! the security descriptor and servers of other users.

use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::os::SystemOs;
use kinhin_daemon::{Client, Connect, DaemonSocket, Error, Incoming, Listen, Server, Stopped, bind};
use tempfile::TempDir;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::time::timeout;
use tokio_util::sync::CancellationToken;

use crate::support::{Engine, quiet_log};

fn place() -> (TempDir, PathBuf) {
    let folder = tempfile::tempdir().unwrap();
    let path = folder.path().join("daemon.sock");
    (folder, path)
}

async fn listen(path: &Path) -> Box<dyn Listen> {
    bind(Arc::new(SystemOs), path).await.unwrap()
}

fn server() -> Server {
    Server::new(Arc::new(Engine::default()), quiet_log(), "1.2.3")
}

async fn assert_taken(path: &Path) {
    let error = bind(Arc::new(SystemOs), path).await.err().unwrap();
    assert_eq!(
        error.to_string(),
        format!("another daemon is already serving {}", path.display())
    );
}

#[tokio::test]
async fn a_client_reaches_a_server_until_it_ends() {
    let (_folder, path) = place();
    let client = Client::new(&path);
    let error = client.ping().await.unwrap_err();
    assert!(matches!(error, Error::ConnectionFailed { source: None, .. }), "{error}");

    let stop = CancellationToken::new();
    let serving = tokio::spawn(server().serve(listen(&path).await, stop.clone()));
    for _ in 0..20 {
        assert_eq!(client.ping().await.unwrap().version.unwrap(), "1.2.3");
    }
    let calls = (0..20).map(|_| {
        let client = client.clone();
        tokio::spawn(async move { client.is_alive().await })
    });
    for call in calls.collect::<Vec<_>>() {
        assert!(call.await.unwrap());
    }
    assert_taken(&path).await;
    assert!(client.is_alive().await, "the second one did no harm");

    stop.cancel();
    assert_eq!(serving.await.unwrap(), Stopped::Finished);
    assert!(!client.is_alive().await);
    // The name is free again, as soon as Windows has finished what the pipe was doing.
    let again = async {
        while bind(Arc::new(SystemOs), &path).await.is_err() {
            tokio::time::sleep(Duration::from_millis(50)).await;
        }
    };
    timeout(Duration::from_secs(10), again).await.unwrap();
}

/// Windows throws away what is in a pipe when it closes.
#[tokio::test]
async fn a_client_that_takes_its_time_still_gets_its_answer() {
    let (_folder, path) = place();
    let stop = CancellationToken::new();
    let serving = tokio::spawn(server().serve(listen(&path).await, stop.clone()));
    let mut stream = DaemonSocket::new(&path).connect().await.unwrap();
    stream.write_all(b"{\"id\":7,\"method\":\"ping\"}\n").await.unwrap();
    tokio::time::sleep(Duration::from_millis(500)).await;
    stop.cancel();
    tokio::time::sleep(Duration::from_millis(100)).await;
    assert!(!serving.is_finished());
    let mut answer = Vec::new();
    while !answer.ends_with(b"\n") {
        assert_ne!(stream.read_buf(&mut answer).await.unwrap(), 0);
    }
    assert!(answer.starts_with(b"{\"id\":7,\"ok\":true"));
    drop(stream);
    assert_eq!(serving.await.unwrap(), Stopped::Finished);
}

#[tokio::test]
async fn a_client_waits_for_a_busy_server() {
    let (_folder, path) = place();
    let mut listener = listen(&path).await;
    let socket = DaemonSocket::new(&path);
    let _first = socket.connect().await.unwrap();
    // The server has taken nobody yet, so there is no room for another.
    assert_taken(&path).await;
    let mut second = socket.connect();
    assert!(timeout(Duration::from_millis(300), &mut second).await.is_err());
    assert!(matches!(listener.accept().await.unwrap(), Incoming::Peer(_)));
    second.await.unwrap();
    listener.close().unwrap();
}
