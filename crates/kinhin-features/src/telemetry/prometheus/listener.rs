//! Where Prometheus fetches the metrics: `/metrics` of the address in `telemetry.prometheus_listen`.
//! `PrometheusListener.swift`.

use std::io;
use std::net::SocketAddr;
use std::sync::Arc;
use std::time::Duration;

use kinhin_config::ListenAddress;
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio::sync::Semaphore;
use tokio::time::timeout;
use tokio_util::task::AbortOnDropHandle;

/// How many clients are served at once. One more is turned away.
const CLIENTS: usize = 16;
/// The longest request. A real one has a few hundred bytes.
const MAX_REQUEST: u64 = 16 * 1024;
/// How long a client may take, so that one that says nothing keeps no connection.
pub(in crate::telemetry) const PATIENCE: Duration = Duration::from_secs(5);

/// Makes the text of an answer.
pub(in crate::telemetry) type Page = Arc<dyn Fn() -> String + Send + Sync>;

/// Serves the metrics until it is dropped or stopped.
pub(in crate::telemetry) struct Listener {
    pub(in crate::telemetry) address: SocketAddr,
    serving: AbortOnDropHandle<()>,
}

impl Listener {
    /// Listens on `address` and nowhere else.
    pub(in crate::telemetry) async fn open(
        address: &ListenAddress,
        patience: Duration,
        page: Page,
    ) -> io::Result<Self> {
        let listener = TcpListener::bind((address.host.as_str(), address.port)).await?;
        listener.local_addr().map(|address| Self {
            address,
            serving: AbortOnDropHandle::new(tokio::spawn(serve(listener, patience, page))),
        })
    }

    /// Returns when the address is free again.
    pub(in crate::telemetry) async fn stop(self) {
        self.serving.abort();
        // It says that it was ended.
        let _ = self.serving.await;
    }
}

async fn serve(listener: TcpListener, patience: Duration, page: Page) {
    let places = Arc::new(Semaphore::new(CLIENTS));
    // They end with this task.
    let mut clients = tokio::task::JoinSet::new();
    loop {
        // A connection that broke before it was taken says nothing about the next one.
        let client = listener.accept().await;
        while clients.try_join_next().is_some() {}
        if let Some((place, (client, _))) = Arc::clone(&places).try_acquire_owned().ok().zip(client.ok()) {
            let page = Arc::clone(&page);
            clients.spawn(async move {
                let _place = place;
                let _ = timeout(patience, answer(client, &page)).await;
            });
        }
    }
}

async fn answer(mut client: TcpStream, page: &Page) {
    let request = read(&mut client).await;
    // Whoever goes away without its answer does not need one.
    let _ = client.write_all(response(&request, page).as_bytes()).await;
    let _ = client.shutdown().await;
}

/// The start of a request up to its empty line, or what came before the connection broke.
async fn read(client: impl AsyncRead + Unpin) -> String {
    let mut client = client.take(MAX_REQUEST);
    let mut request = Vec::new();
    while !request.windows(4).any(|end| end == b"\r\n\r\n")
        && client.read_buf(&mut request).await.is_ok_and(|size| size > 0)
    {}
    String::from_utf8_lossy(&request).into_owned()
}

fn response(request: &str, page: &Page) -> String {
    let mut words = request.lines().next().unwrap_or_default().split(' ');
    let (method, target) = (words.next().unwrap_or_default(), words.next());
    let empty = |status: &str| format!("HTTP/1.1 {status}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
    let Some(target) = target else {
        return empty("400 Bad Request");
    };
    let path = target.split('?').next().unwrap_or_default();
    if path != "/metrics" {
        return empty("404 Not Found");
    }
    if !matches!(method, "GET" | "HEAD") {
        return empty("405 Method Not Allowed");
    }
    let text = page();
    let head = format!(
        "HTTP/1.1 200 OK\r\nContent-Type: text/plain; version=0.0.4; charset=utf-8\r\nContent-Length: \
         {}\r\nConnection: close\r\n\r\n",
        text.len()
    );
    if method == "HEAD" { head } else { head + &text }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn page() -> Page {
        Arc::new(|| "up 1\n".to_owned())
    }

    /// `testResponses` in `PrometheusListenerTests`.
    #[test]
    fn only_the_metrics_are_served() {
        for (request, status) in [
            ("GET /metrics HTTP/1.1\r\n\r\n", "200 OK"),
            ("GET /metrics?a=b HTTP/1.1\r\n\r\n", "200 OK"),
            ("HEAD /metrics HTTP/1.1\r\n\r\n", "200 OK"),
            ("POST /metrics HTTP/1.1\r\n\r\n", "405 Method Not Allowed"),
            ("GET / HTTP/1.1\r\n\r\n", "404 Not Found"),
            ("nonsense", "400 Bad Request"),
            ("", "400 Bad Request"),
        ] {
            let answer = response(request, &page());
            let expected = format!("HTTP/1.1 {status}\r\n");
            assert!(answer.starts_with(&expected));
            let has_page = answer.ends_with("\r\n\r\nup 1\n");
            assert_eq!(has_page, request.starts_with("GET /metrics"));
        }
    }

    #[tokio::test]
    async fn a_request_ends_with_its_empty_line_or_its_client() {
        let endless = "x".repeat(20_000);
        for (sent, length) in [("GET / HTTP/1.1\r\n\r\n", 18), ("GET /", 5), (endless.as_str(), 16_384)] {
            assert_eq!(read(sent.as_bytes()).await.len(), length);
        }
    }

    async fn ask(address: SocketAddr, request: &str) -> String {
        let mut client = TcpStream::connect(address).await.unwrap();
        client.write_all(request.as_bytes()).await.unwrap();
        let mut answer = String::new();
        // One that is turned away may also see a broken connection.
        let _ = client.read_to_string(&mut answer).await;
        answer
    }

    #[tokio::test]
    async fn a_client_that_says_nothing_only_keeps_its_place() {
        let anywhere = ListenAddress {
            host: "127.0.0.1".to_owned(),
            port: 0,
        };
        let forever = Duration::from_hours(1);
        let listener = Listener::open(&anywhere, forever, page()).await.unwrap();
        let request = "GET /metrics HTTP/1.1\r\n\r\n";
        assert!(ask(listener.address, request).await.ends_with("up 1\n"));
        let mut silent = Vec::new();
        // Its place is only free once its task has ended, which nobody sees.
        while !ask(listener.address, request).await.is_empty() {
            silent.push(TcpStream::connect(listener.address).await.unwrap());
        }
        assert!(silent.len() <= CLIENTS);
        // It is taken: only one can have it.
        let same = ListenAddress {
            port: listener.address.port(),
            ..anywhere.clone()
        };
        assert!(Listener::open(&same, forever, page()).await.is_err());
        listener.stop().await;
        let listener = Listener::open(&same, Duration::ZERO, page()).await.unwrap();
        assert_eq!(ask(listener.address, "").await, "", "its time is over at once");
    }
}
