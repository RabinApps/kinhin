//! Both sides of a shim: the broker outside and the relay in the sandbox.

use std::sync::{Arc, Mutex};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::log::Log;
use kinhin_outside::Error;
use kinhin_outside::broker::{Broker, Handler};
use kinhin_outside::frame::{Call, Frame, MAXIMUM_PAYLOAD, Stream, receive, send};
use kinhin_outside::relay::{arguments, complain, relay};
use kinhin_outside::request::Request;
use kinhin_outside::step::StepOutput;
use tokio::io::{AsyncWriteExt, DuplexStream, duplex};
use tokio::sync::Notify;
use tokio::task::JoinHandle;
use tokio_util::sync::CancellationToken;

use crate::{log, logged};

/// `stop <what>` decides what it does.
#[derive(Default)]
struct Script {
    ends: Mutex<Vec<&'static str>>,
    is_running: Notify,
}

#[async_trait]
impl Handler for Script {
    async fn perform(
        &self,
        request: Request,
        output: &dyn StepOutput,
        cancel: &CancellationToken,
    ) -> Result<i32, Error> {
        let Request::Stop(what) = request else {
            return Ok(0);
        };
        match what.as_str() {
            "prints" => {
                output.write(Stream::Stdout, b"out").await;
                output.write(Stream::Stderr, b"err").await;
                Ok(300)
            }
            "fails" => Err(Error::Step("no s3cr3t-value here".to_owned())),
            "floods" => {
                self.is_running.notify_one();
                let data = vec![0; 3 * MAXIMUM_PAYLOAD];
                while !cancel.is_cancelled() {
                    output.write(Stream::Stdout, &data).await;
                }
                self.ends.lock().unwrap().push("flood");
                Err(Error::Cancelled)
            }
            _ => {
                self.is_running.notify_one();
                cancel.cancelled().await;
                self.ends.lock().unwrap().push("cancelled");
                Err(Error::Cancelled)
            }
        }
    }
}

struct Bench {
    script: Arc<Script>,
    broker: Broker,
    log: Log,
    stop: CancellationToken,
}

impl Bench {
    fn new() -> Self {
        let script = Arc::new(Script::default());
        let (log, redactor) = log();
        redactor.register_secret("s3cr3t-value");
        let broker = Broker {
            instance: "kinhin-1-ab".to_owned(),
            handler: script.clone(),
            log: log.clone(),
            redactor,
        };
        let stop = CancellationToken::new();
        Self {
            script,
            broker,
            log,
            stop,
        }
    }

    fn connect(&self) -> (DuplexStream, JoinHandle<()>) {
        let (shim, server) = duplex(64 * 1024);
        let (broker, stop) = (self.broker.clone(), self.stop.clone());
        (shim, tokio::spawn(async move { broker.answer(server, &stop).await }))
    }

    /// The exit status and both outputs of `tool` with `arguments`.
    async fn call(&self, tool: &str, arguments: &[&str]) -> (u8, String, String) {
        let (mut shim, served) = self.connect();
        let (mut out, mut errors) = (Vec::new(), Vec::new());
        let call = Call {
            tool: tool.to_owned(),
            arguments: arguments.iter().map(|&argument| argument.to_owned()).collect(),
        };
        let status = relay(&call, &mut shim, &mut out, &mut errors).await;
        drop(shim);
        served.await.unwrap();
        (
            status,
            String::from_utf8(out).unwrap(),
            String::from_utf8(errors).unwrap(),
        )
    }
}

fn answer(status: u8, out: &str, errors: &str) -> (u8, String, String) {
    (status, out.to_owned(), errors.to_owned())
}

#[tokio::test]
async fn a_shim_prints_what_the_helper_says() {
    let bench = Bench::new();
    assert_eq!(
        bench.call("tart", &["list", "--source", "local", "-q"]).await,
        answer(0, "", "")
    );
    // 300 is no exit status, and must not turn into a success.
    assert_eq!(bench.call("tart", &["stop", "prints"]).await, answer(1, "out", "err"));
    let said = "kinhin: no [REDACTED] here\n";
    assert_eq!(bench.call("tart", &["stop", "fails"]).await, answer(1, "", said));
    let refused = "kinhin: kinhin refuses this: tart push x\n";
    assert_eq!(bench.call("tart", &["push", "x"]).await, answer(1, "", refused));
    assert_eq!(
        logged(&bench.log),
        [
            "a call of the runner failed: no [REDACTED] here",
            "a call of the runner failed: kinhin refuses this: tart push x"
        ]
    );
}

#[tokio::test]
async fn a_shim_that_leaves_or_talks_on_ends_its_work() {
    let bench = Bench::new();
    let stop = Frame::Request(br#"{"tool":"tart","arguments":["stop","waits"]}"#.to_vec());
    let (mut shim, served) = bench.connect();
    send(&mut shim, &stop).await.unwrap();
    bench.script.is_running.notified().await;
    drop(shim);
    served.await.unwrap();

    let (mut shim, served) = bench.connect();
    send(&mut shim, &stop).await.unwrap();
    bench.script.is_running.notified().await;
    shim.write_all(b"x").await.unwrap();
    served.await.unwrap();

    // One that never reads, and one whose helper ends.
    let (mut shim, served) = bench.connect();
    let flood = Frame::Request(br#"{"tool":"tart","arguments":["stop","floods"]}"#.to_vec());
    send(&mut shim, &flood).await.unwrap();
    bench.script.is_running.notified().await;
    bench.stop.cancel();
    served.await.unwrap();
    assert_eq!(*bench.script.ends.lock().unwrap(), ["cancelled", "cancelled", "flood"]);
}

/// Time is paused: it moves on by itself once nothing else happens.
#[tokio::test(start_paused = true)]
async fn garbage_and_silence_get_no_answer() {
    let bench = Bench::new();
    for bytes in [
        &b"GET / HTTP/1.1\r\n\r\n"[..],
        &[3, 0, 0, 0, 1, 0],
        &[4, 0, 0, 0, 9, b'{'],
        b"",
    ] {
        let (mut shim, served) = bench.connect();
        shim.write_all(bytes).await.unwrap();
        let started = tokio::time::Instant::now();
        assert!(receive(&mut shim).await.is_err());
        assert!(started.elapsed() <= Duration::from_secs(10));
        served.await.unwrap();
    }
    // A request that is no call gets the reason.
    let (mut shim, served) = bench.connect();
    send(&mut shim, &Frame::Request(b"[1]".to_vec())).await.unwrap();
    let said = b"kinhin: kinhin refuses this: a request it cannot read\n".to_vec();
    assert_eq!(receive(&mut shim).await.unwrap(), Frame::Output(Stream::Stderr, said));
    assert_eq!(receive(&mut shim).await.unwrap(), Frame::Exit(1));
    served.await.unwrap();
}

#[tokio::test]
async fn a_shim_says_why_it_has_no_answer() {
    let words = |words: &[&str]| words.iter().map(|&word| word.to_owned()).collect::<Vec<_>>();
    assert_eq!(arguments(&words(&["/s"])).unwrap_err(), "needs a socket and a tool");
    let given = words(&["/s", "tart", "stop", "vm"]);
    let (socket, call) = arguments(&given).unwrap();
    assert_eq!((socket, call.tool.as_str(), call.arguments.len()), ("/s", "tart", 2));

    // What the helper sends, and what the shim says then.
    for (frames, why) in [
        (vec![], "kinhin's helper went away"),
        (vec![Frame::Request(Vec::new())], "an answer it cannot read"),
    ] {
        let (mut shim, mut helper) = duplex(1024);
        for frame in frames {
            send(&mut helper, &frame).await.unwrap();
        }
        helper.shutdown().await.unwrap();
        let mut errors = Vec::new();
        assert_eq!(relay(&call, &mut shim, &mut Vec::new(), &mut errors).await, 1);
        assert_eq!(String::from_utf8(errors).unwrap(), format!("kinhin relay: {why}\n"));
    }

    let (mut shim, helper) = duplex(1024);
    drop(helper);
    let mut errors = Vec::new();
    assert_eq!(relay(&call, &mut shim, &mut Vec::new(), &mut errors).await, 1);
    let long = Call {
        arguments: vec!["a".repeat(MAXIMUM_PAYLOAD)],
        ..call.clone()
    };
    assert_eq!(relay(&long, &mut shim, &mut Vec::new(), &mut errors).await, 1);
    let said = "kinhin relay: kinhin's helper went away\nkinhin relay: the command is too long\n";
    assert_eq!(String::from_utf8(errors).unwrap(), said);

    // Its own output is closed.
    let (mut shim, mut helper) = duplex(1024);
    send(&mut helper, &Frame::Output(Stream::Stdout, b"x".to_vec()))
        .await
        .unwrap();
    let (mut closed, _) = duplex(1);
    let mut errors = Vec::new();
    assert_eq!(relay(&call, &mut shim, &mut closed, &mut errors).await, 1);
    assert_eq!(errors, b"kinhin relay: its output is closed\n");
    complain(&mut closed, "nobody hears this").await;
}
