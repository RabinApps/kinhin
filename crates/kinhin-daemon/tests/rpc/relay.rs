//! What carries the calls of the app on Windows, on every system. `kinhin-cli` tests it as a program, with the real socket.

use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_daemon::{Call, Client, Connect, Error, Stream, relay};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader, DuplexStream, Lines, duplex};
use tokio::task::JoinHandle;

use crate::client::{Broken, Rogue};
use crate::support::Daemon;

/// The app's side of a relay.
struct App {
    input: DuplexStream,
    output: Lines<BufReader<DuplexStream>>,
    relay: JoinHandle<()>,
}

impl App {
    fn over(daemon: impl Connect + 'static) -> Self {
        let (input, theirs) = duplex(4096);
        let (ours, output) = duplex(4096);
        Self {
            input,
            output: BufReader::new(output).lines(),
            relay: tokio::spawn(relay(Arc::new(daemon), theirs, ours)),
        }
    }

    async fn send(&mut self, line: &str) {
        self.input.write_all(format!("{line}\n").as_bytes()).await.unwrap();
    }

    async fn next(&mut self) -> String {
        self.output.next_line().await.unwrap().unwrap()
    }

    async fn ask(&mut self, line: &str) -> String {
        self.send(line).await;
        self.next().await
    }
}

/// A daemon that cannot be reached.
struct Unreachable(fn(PathBuf) -> Error);

#[async_trait]
impl Connect for Unreachable {
    async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
        Err((self.0)(PathBuf::from("/x\ny")))
    }
}

/// A daemon that sends this and closes.
fn sending(answer: &[u8]) -> Rogue {
    Rogue {
        parts: vec![answer.to_vec()],
        pause: Duration::ZERO,
    }
}

#[tokio::test]
async fn an_answer_does_not_wait_for_an_earlier_call() {
    let daemon = Daemon::start();
    let mut held = daemon.engine.hold(Call::Pause);
    let mut app = App::over(daemon.memory.clone());
    app.send(r#"1 60000 {"id":5,"method":"pause"}"#).await;
    held.started().await;
    let answer = app.ask(r#"2 60000 {"id":6,"method":"ping"}"#).await;
    assert!(
        answer.starts_with(r#"2 answer {"id":6,"ok":true,"payload":"#),
        "{answer}"
    );
    held.release();
    assert_eq!(app.next().await, r#"1 answer {"id":5,"ok":true}"#);
    // The daemon says no itself, also to what is no request.
    assert_eq!(
        app.ask("3 60000 no request").await,
        r#"3 answer {"error":"undecodable request","id":-1,"ok":false}"#
    );
}

#[tokio::test(start_paused = true)]
async fn a_call_ends_at_its_limit() {
    let daemon = Daemon::start();
    let _held = daemon.engine.hold(Call::Pause);
    let mut app = App::over(daemon.memory.clone());
    assert_eq!(app.ask(r#"9 1500 {"id":5,"method":"pause"}"#).await, "9 late");
}

async fn assert_heard(daemon: impl Connect + 'static, expected: &str) {
    assert_eq!(App::over(daemon).ask("1 60000 ask").await, expected);
}

#[tokio::test]
async fn the_app_hears_why_there_is_no_answer() {
    assert_heard(
        Unreachable(|path| Error::ConnectionFailed { path, source: None }),
        "1 absent",
    )
    .await;
    assert_heard(
        Unreachable(|path| Error::UnsafeSocketPath { path, source: None }),
        "1 failed /x y is not a socket directory or socket owned by this user",
    )
    .await;
    assert_heard(
        Broken { sends: false },
        "1 failed the connection to the daemon broke: broken pipe",
    )
    .await;
    let nothing = "1 failed daemon did not answer in time";
    assert_heard(Broken { sends: true }, nothing).await;
    assert_heard(sending(b"half"), nothing).await;
    assert_heard(
        sending(&vec![b'x'; Client::MAX_ANSWER_BYTES + 1]),
        "1 failed daemon answered with more data than a response may hold",
    )
    .await;
}

#[tokio::test]
async fn a_daemon_cannot_answer_another_call() {
    assert_heard(sending(b"one\n2 answer two\n"), "1 answer one").await;
}

#[tokio::test]
async fn it_ends_with_the_app() {
    let end = |relay| tokio::time::timeout(Duration::from_secs(10), relay);

    let App { input, relay, .. } = App::over(sending(b"answer\n"));
    drop(input);
    end(relay).await.unwrap().unwrap();

    let App {
        mut input,
        output,
        relay,
    } = App::over(sending(b"answer\n"));
    drop(output);
    input.write_all(b"1 60000 ask\n").await.unwrap();
    end(relay).await.unwrap().unwrap();
}

#[tokio::test]
async fn it_ends_at_a_line_that_is_no_call() {
    for line in [
        &b""[..],
        b"x 1 ask",
        b"1",
        b"1 x ask",
        b"1 60000",
        b"\xff 1 ask",
        b"-1 1 ask",
    ] {
        let mut app = App::over(sending(b"answer\n"));
        app.input.write_all(&[line, b"\n"].concat()).await.unwrap();
        assert_eq!(app.output.next_line().await.unwrap(), None, "{line:?}");
        app.relay.await.unwrap();
    }
}
