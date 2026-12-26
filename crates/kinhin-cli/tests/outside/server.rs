//! Stands in for Bitbucket's server: gives one step at a time, and takes its output and its exit code.

use std::sync::{Arc, Mutex};
use std::time::Duration;

use tokio::io::{AsyncBufReadExt as _, AsyncReadExt as _, AsyncWriteExt as _, BufReader};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::Mutex as AsyncMutex;
use tokio::sync::mpsc::{UnboundedReceiver, UnboundedSender, unbounded_channel};
use tokio::time::timeout;

type Outcome = (i32, String);

/// What the runner is told when it asks.
#[derive(Default)]
struct Next {
    script: Option<String>,
    /// Whether somebody cancelled the step that runs.
    is_cancelled: bool,
}

pub struct Server {
    next: Arc<Mutex<Next>>,
    results: AsyncMutex<UnboundedReceiver<Outcome>>,
}

impl Server {
    /// Listens on the `port` that the script leads the runner's connections to.
    pub async fn start(port: u16) -> Self {
        let listener = TcpListener::bind(("127.0.0.1", port)).await.unwrap();
        let next = Arc::<Mutex<Next>>::default();
        let (told, results) = unbounded_channel();
        let steps = next.clone();
        tokio::spawn(async move {
            while let Ok((connection, _)) = listener.accept().await {
                tokio::spawn(answer(connection, steps.clone(), told.clone()));
            }
        });
        Self {
            next,
            results: AsyncMutex::new(results),
        }
    }

    /// The runner gets `script` when it asks next.
    pub fn give(&self, script: &str) {
        self.next.lock().unwrap().script = Some(script.to_owned());
    }

    /// Has the runner run `script`, and returns its exit code and its output.
    pub async fn step(&self, script: &str, limit: Duration) -> Outcome {
        self.give(script);
        self.result(limit).await
    }

    /// Cancels the step that runs, as somebody does in Bitbucket.
    pub fn cancel(&self) {
        self.next.lock().unwrap().is_cancelled = true;
    }

    /// How the step that was given ended.
    pub async fn result(&self, limit: Duration) -> Outcome {
        let mut results = self.results.lock().await;
        timeout(limit, results.recv()).await.expect("a step that ends").unwrap()
    }
}

async fn answer(connection: TcpStream, next: Arc<Mutex<Next>>, told: UnboundedSender<Outcome>) {
    // Only the runner speaks here, but a stray or malformed request must not end the test.
    let Some(()) = handle(connection, &next, &told).await else {
        return;
    };
}

/// Reads one request and says what to answer, or `None` for one it could not read.
async fn handle(connection: TcpStream, next: &Mutex<Next>, told: &UnboundedSender<Outcome>) -> Option<()> {
    let mut stream = BufReader::new(connection);
    let (mut request, mut length) = (String::new(), 0usize);
    stream.read_line(&mut request).await.ok()?;
    loop {
        let mut line = String::new();
        if stream.read_line(&mut line).await.ok()? <= 2 {
            break;
        }
        if let Some(value) = line.to_ascii_lowercase().strip_prefix("content-length:") {
            length = value.trim().parse().ok()?;
        }
    }
    let mut body = vec![0; length];
    stream.read_exact(&mut body).await.ok()?;
    let reply = if request.starts_with("GET /step ") {
        next.lock().unwrap().script.take().unwrap_or_default()
    } else if request.starts_with("GET /cancelled ") {
        let is_cancelled = std::mem::take(&mut next.lock().unwrap().is_cancelled);
        if is_cancelled { "yes" } else { "no" }.to_owned()
    } else if let Some(code) = request.split(['/', ' ']).nth(3).and_then(|code| code.parse().ok()) {
        drop(told.send((code, String::from_utf8_lossy(&body).into_owned())));
        String::new()
    } else {
        String::new()
    };
    let reply = format!(
        "HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{reply}",
        reply.len()
    );
    // A runner that was killed does not wait for it.
    drop(stream.write_all(reply.as_bytes()).await);
    Some(())
}
