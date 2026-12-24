//! Servers that break HTTP itself.

use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

use tokio::io::{AsyncReadExt as _, AsyncWriteExt as _};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::Barrier;
use tokio::task::{JoinHandle, JoinSet};

/// Listens until it is dropped.
pub(crate) struct RawServer {
    pub(crate) uri: String,
    task: JoinHandle<()>,
}

impl Drop for RawServer {
    fn drop(&mut self) {
        self.task.abort();
    }
}

/// What a server sends after the request.
#[derive(Clone, Copy)]
pub(crate) enum Script {
    /// This, and then it hangs up.
    Bytes(&'static str),
    /// A body without a length that does not end.
    Endless,
    /// The head, and then a byte every so often.
    Trickle(Duration),
    /// Nothing, while the connection stays open.
    Silence,
}

pub(crate) async fn serve(script: Script) -> RawServer {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let uri = format!("http://{}", listener.local_addr().unwrap());
    let task = tokio::spawn(async move {
        loop {
            let (stream, _) = listener.accept().await.unwrap();
            // The client hanging up is how most of these end.
            let _ = answer(stream, script).await;
        }
    });
    RawServer { uri, task }
}

async fn answer(mut stream: TcpStream, script: Script) -> std::io::Result<()> {
    read_head(&mut stream).await?;
    match script {
        Script::Bytes(bytes) => stream.write_all(bytes.as_bytes()).await,
        Script::Endless => {
            stream.write_all(b"HTTP/1.1 200 OK\r\n\r\n").await?;
            loop {
                stream.write_all(&[b' '; 4096]).await?;
            }
        }
        Script::Trickle(pause) => {
            stream.write_all(b"HTTP/1.1 200 OK\r\n\r\n").await?;
            loop {
                stream.write_all(b" ").await?;
                tokio::time::sleep(pause).await;
            }
        }
        // Until the client hangs up.
        Script::Silence => stream.read_u8().await.map(drop),
    }
}

async fn read_head(stream: &mut TcpStream) -> std::io::Result<()> {
    let mut head = Vec::new();
    while !head.ends_with(b"\r\n\r\n") {
        head.push(stream.read_u8().await?);
    }
    Ok(())
}

/// A server that answers `body` only once `group` requests are open, and the most that ever were.
pub(crate) async fn serve_in_groups(group: usize, body: &'static str) -> (RawServer, Arc<AtomicUsize>) {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let uri = format!("http://{}", listener.local_addr().unwrap());
    let most_open = Arc::new(AtomicUsize::new(0));
    let most = Arc::clone(&most_open);
    let task = tokio::spawn(async move {
        let barrier = Arc::new(Barrier::new(group));
        let open = Arc::new(AtomicUsize::new(0));
        let mut connections = JoinSet::new();
        loop {
            let (mut stream, _) = listener.accept().await.unwrap();
            let (barrier, open, most) = (Arc::clone(&barrier), Arc::clone(&open), Arc::clone(&most));
            connections.spawn(async move {
                read_head(&mut stream).await.unwrap();
                most.fetch_max(open.fetch_add(1, Ordering::Relaxed) + 1, Ordering::Relaxed);
                barrier.wait().await;
                open.fetch_sub(1, Ordering::Relaxed);
                let head = format!(
                    "HTTP/1.1 200 OK\r\nconnection: close\r\ncontent-length: {}\r\n\r\n",
                    body.len()
                );
                stream.write_all((head + body).as_bytes()).await.unwrap();
            });
        }
    });
    (RawServer { uri, task }, most_open)
}
