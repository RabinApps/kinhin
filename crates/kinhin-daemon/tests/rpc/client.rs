//! `RPCClientErrorTests`, `RPCHostileClientTests`, `RPCCommandTests` and the methods of `RPCClient`.

use std::pin::Pin;
use std::sync::{Arc, Mutex};
use std::task::{Context, Poll};
use std::time::Duration;
use std::{error, io};

use async_trait::async_trait;
use kinhin_daemon::{Call, Client, Connect, Error, Stream};
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{BenchmarkOptions, PipelineLogRequest, RpcMethod};
use serde_json::{Value, json};
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt, ReadBuf, duplex};
use tokio::time::Instant;

use crate::support::Daemon;

/// A daemon that reads the request and then sends these parts, `pause` apart. Then it closes.
pub struct Rogue {
    pub parts: Vec<Vec<u8>>,
    pub pause: Duration,
}

impl Rogue {
    fn client(parts: Vec<Vec<u8>>, pause: Duration) -> Client {
        Client::over(Arc::new(Self { parts, pause }))
    }

    fn answering(line: &str) -> Client {
        Self::client(vec![line.as_bytes().to_vec()], Duration::ZERO)
    }
}

#[async_trait]
impl Connect for Rogue {
    async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
        let (ours, mut theirs) = duplex(64 * 1024);
        let (parts, pause) = (self.parts.clone(), self.pause);
        tokio::spawn(async move {
            let mut request = [0; 1024];
            let _length = theirs.read(&mut request).await.unwrap();
            for part in parts {
                if theirs.write_all(&part).await.is_err() {
                    return;
                }
                tokio::time::sleep(pause).await;
            }
        });
        Ok(Box::new(ours))
    }
}

/// A connection that breaks at once, for reading and, unless `sends`, for writing.
#[derive(Clone, Copy)]
pub struct Broken {
    pub sends: bool,
}

impl AsyncRead for Broken {
    fn poll_read(self: Pin<&mut Self>, _: &mut Context<'_>, _: &mut ReadBuf<'_>) -> Poll<io::Result<()>> {
        Poll::Ready(Err(io::ErrorKind::ConnectionReset.into()))
    }
}

impl AsyncWrite for Broken {
    fn poll_write(self: Pin<&mut Self>, _: &mut Context<'_>, data: &[u8]) -> Poll<io::Result<usize>> {
        Poll::Ready(if self.sends {
            Ok(data.len())
        } else {
            Err(io::ErrorKind::BrokenPipe.into())
        })
    }

    fn poll_flush(self: Pin<&mut Self>, _: &mut Context<'_>) -> Poll<io::Result<()>> {
        Poll::Ready(Ok(()))
    }

    fn poll_shutdown(self: Pin<&mut Self>, _: &mut Context<'_>) -> Poll<io::Result<()>> {
        Poll::Ready(Ok(()))
    }
}

#[async_trait]
impl Connect for Broken {
    async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
        Ok(Box::new(*self))
    }
}

/// `testAnEndlessResponseIsCutOffAtTheCapLongBeforeTheDeadline`.
#[tokio::test(start_paused = true)]
async fn an_endless_answer_is_cut_off_at_the_limit() {
    let client = Rogue::client(vec![vec![b'A'; 65_536]; 100], Duration::ZERO).with_max_answer_bytes(1_000_000);
    let start = Instant::now();
    let error = client.ping().await.unwrap_err();
    assert_eq!(
        error.to_string(),
        "daemon answered with more data than a response may hold"
    );
    assert!(start.elapsed() < Client::PING_LIMIT);
}

/// `testATricklingResponseStopsAtTheTotalDeadline`.
#[tokio::test(start_paused = true)]
async fn the_time_limit_is_for_the_whole_answer() {
    let client = Rogue::client(vec![vec![b'x']; 600], Duration::from_millis(300));
    for (method, limit) in [
        (RpcMethod::Ping, Client::PING_LIMIT),
        (RpcMethod::Stop, Client::CALL_LIMIT),
    ] {
        let start = Instant::now();
        let error = client.send(method, None, limit).await.unwrap_err();
        assert!(matches!(error, Error::Timeout(None)), "{error}");
        assert_eq!(start.elapsed(), limit);
    }
}

/// The end of `RPCClient.send`: whatever is not a line is a timeout.
#[tokio::test]
async fn a_connection_without_an_answer_reads_as_a_timeout() {
    for text in ["", "{\"id\":1,\"ok\":true}"] {
        let error = Rogue::answering(text).ping().await.unwrap_err();
        assert!(matches!(error, Error::Timeout(None)), "{text}: {error}");
    }
    let reset = Client::over(Arc::new(Broken { sends: true })).ping().await.unwrap_err();
    assert_eq!(reset.to_string(), "daemon did not answer in time");
    assert!(error::Error::source(&reset).is_some(), "the cause is kept");
    let unsent = Client::over(Arc::new(Broken { sends: false }))
        .ping()
        .await
        .unwrap_err();
    assert_eq!(unsent.to_string(), "the connection to the daemon broke: broken pipe");
}

/// `testRejectedResponseThrowsWithTheDaemonsReason`, `testRejectionMapsToUserFacingMessage`.
#[tokio::test]
async fn an_answer_that_is_no_success_is_an_error() {
    for (line, message) in [
        (
            "{\"id\":1,\"ok\":false,\"error\":\"no engine\"}\n",
            "daemon rejected the request: no engine",
        ),
        (
            "{\"id\":1,\"ok\":false}\n",
            "daemon rejected the request: unknown error",
        ),
        (
            "nonsense\n",
            "could not read the daemon's answer: expected ident at line 1 column 2",
        ),
    ] {
        let client = Rogue::answering(line);
        let error = client.command(RpcMethod::Start, None).await.unwrap_err();
        assert_eq!(error.to_string(), message);
        assert!(!client.is_alive().await);
    }
}

/// `RPCHardeningTests.testAPreFieldDaemonsPongDecodesWithNilVersions`.
#[tokio::test]
async fn an_older_daemons_ping_has_no_version() {
    // The payloads are {"pong":true}, and [] in the last one.
    for line in [
        "{\"id\":1,\"ok\":true}\n",
        "{\"id\":1,\"ok\":true,\"payload\":\"eyJwb25nIjp0cnVlfQ==\"}\n",
        "{\"id\":1,\"ok\":true,\"payload\":\"W10=\"}\n",
    ] {
        let client = Rogue::answering(line);
        assert!(client.is_alive().await);
        let ping = client.ping().await.unwrap();
        assert!(ping.pong);
        assert_eq!((ping.protocol, ping.version, ping.capabilities), (None, None, None));
    }
}

fn options() -> BenchmarkOptions {
    serde_json::from_value(json!({
        "allToolchains": false, "confirmed": true, "force": false, "includeHost": false, "intensity": "quick",
        "keep": false, "suites": ["boot"], "toolchains": [],
    }))
    .unwrap()
}

fn log_request() -> PipelineLogRequest {
    PipelineLogRequest {
        id: "vm".to_owned(),
        job_id: "7".to_owned(),
        step_index: None,
    }
}

#[tokio::test]
async fn each_method_reads_its_payload() {
    let daemon = Daemon::start();
    let (engine, client) = (&daemon.engine, &daemon.client);
    let instance = || Call::PipelineDetail { id: "vm".to_owned() };

    let fleet = json!({
        "capacityCap": 2, "desired": 1, "jobCapacity": 2, "paused": false, "queueDepth": 3, "records": [],
        "running": true, "updatedAt": 820_000_000.5,
    });
    for include_usage in [true, false] {
        engine.answer(Call::Status { include_usage }, fleet.clone());
        assert_eq!(client.status(include_usage).await.unwrap().queue_depth, 3);
    }

    engine.answer(
        instance(),
        json!({
            "fetchedAt": 1, "forge": "gitea", "granularity": "step", "jobs": [], "state": "running", "title": "CI",
        }),
    );
    assert_eq!(client.pipeline_detail("vm").await.unwrap().unwrap().title, "CI");
    assert_eq!(client.pipeline_detail("vm").await.unwrap(), None);

    let text = json!({"fetchedAt": 1, "scope": "job", "text": "ok", "truncated": false});
    engine.answer(Call::PipelineLog(log_request()), text);
    let log = client.pipeline_log(&log_request()).await.unwrap();
    assert_eq!(log.unwrap().text, "ok");
    assert_eq!(client.pipeline_log(&log_request()).await.unwrap(), None);

    engine.answer(Call::BenchStart(options()), json!({"runID": "r1"}));
    assert_eq!(client.bench_start(&options()).await.unwrap(), "r1");
    let run = json!({
        "elapsedSeconds": 1.5, "runID": "r1", "startedAt": "2026-12-20T16:41:32Z", "state": "running",
        "progress": {"completed": [], "phase": "boot"},
    });
    engine.answer(Call::BenchStatus { run_id: None }, run);
    let run = client.bench_status(None).await.unwrap();
    assert_eq!(run.started_at.timestamp().to_iso8601(), "2026-12-20T16:41:32Z");

    let entry = json!({"runID": "r1", "startedAt": "2026-12-20T16:41:32Z"});
    engine.answer(Call::BenchReports, json!({"reports": [entry]}));
    assert_eq!(client.bench_reports().await.unwrap()[0].run_id, "r1");
    let report = include_str!("../../../kinhin-features/src/bench/samples/swift-report.json");
    let report: serde_json::Value = serde_json::from_str(report).unwrap();
    let call = Call::BenchReport {
        run_id: "r1".to_owned(),
    };
    engine.answer(call, report.clone());
    let read = client.bench_report("r1".to_owned()).await.unwrap();
    assert_eq!(read.run_id, report["runID"]);

    let healing = json!({"automatic": false, "enabled": true, "events": []});
    engine.answer(Call::HealingStatus, healing);
    assert!(client.healing_status().await.unwrap().enabled);
    let telemetry = json!({
        "enabled": true, "endpoints": {}, "exportFailures": 0, "jobAttributes": [], "signals": ["logs"],
    });
    engine.answer(Call::TelemetryStatus, telemetry);
    assert_eq!(client.telemetry_status().await.unwrap().signals, ["logs"]);
    engine.answer(Call::EtaStatus, json!({"enabled": true, "storeBuilt": false}));
    assert_eq!(client.eta_status().await.unwrap().samples, None);
    engine.answer(Call::EtaRebuild, json!({"enabled": true, "rebuilt": false}));
    assert!(!client.eta_rebuild().await.unwrap().rebuilt);
    let quiet = Rogue::answering("{\"id\":1,\"ok\":true}\n");
    assert_eq!(quiet.logs().await.unwrap(), []);
}

#[tokio::test]
async fn each_method_without_a_payload_sends_its_parameters() {
    let daemon = Daemon::start();
    let client = &daemon.client;
    let secret = || SecretText::new("t".to_owned());
    let run_id = Some("r1".to_owned());
    client.healing_decide("e", true).await.unwrap();
    client.healing_decide("e", false).await.unwrap();
    client.replace_token(secret()).await.unwrap();
    client.replace_account_token("work", secret()).await.unwrap();
    client.reload_config().await.unwrap();
    client.eta_clear().await.unwrap();
    // An older daemon says nothing more.
    assert!(client.eta_rebuild().await.unwrap().rebuilt);
    assert!(client.bench_cancel(run_id.clone()).await.unwrap());
    let id = || "e".to_owned();
    assert_eq!(
        daemon.engine.calls(),
        [
            Call::HealingApprove { id: id() },
            Call::HealingDismiss { id: id() },
            Call::ReplaceToken { token: secret() },
            Call::ReplaceAccountToken {
                account: "work".to_owned(),
                token: secret()
            },
            Call::ReloadConfig,
            Call::EtaClear,
            Call::EtaRebuild,
            Call::BenchCancel { run_id },
        ]
    );
}

/// `RPCClient.benchCancel`: nothing to cancel is not a failure.
#[tokio::test]
async fn cancelling_no_benchmark_is_false() {
    let daemon = Daemon::start();
    let call = || Call::BenchCancel { run_id: None };
    daemon.engine.refuse(call(), "no benchmark run '(none running)'");
    assert!(!daemon.client.bench_cancel(None).await.unwrap());
    daemon.engine.refuse(call(), "broken");
    let error = daemon.client.bench_cancel(None).await.unwrap_err();
    assert_eq!(error.to_string(), "daemon rejected the request: broken");
}

/// The error of each method that needs a payload when the daemon answers `line`.
async fn failures(line: &str) -> Vec<String> {
    let client = Rogue::answering(line);
    [
        client.status(true).await.map(drop),
        client.bench_start(&options()).await.map(drop),
        client.bench_status(None).await.map(drop),
        client.bench_reports().await.map(drop),
        client.bench_report("r1".to_owned()).await.map(drop),
        client.healing_status().await.map(drop),
        client.telemetry_status().await.map(drop),
        client.eta_status().await.map(drop),
    ]
    .map(|result| result.unwrap_err().to_string())
    .to_vec()
}

/// The messages of `RPCClient`.
#[tokio::test]
async fn a_missing_payload_and_an_older_daemon_have_their_own_messages() {
    let rejected = |why: &str| format!("daemon rejected the request: {why}");
    assert_eq!(
        failures("{\"id\":1,\"ok\":true}\n").await,
        [
            "daemon returned no status payload",
            "daemon returned no run id",
            "daemon returned no benchmark status",
            "daemon returned no benchmark reports",
            "daemon returned no benchmark report",
            "daemon returned no healing status",
            "daemon returned no telemetry status",
            "daemon returned no eta status",
        ]
        .map(rejected)
    );
    let old = "{\"id\":-1,\"ok\":false,\"error\":\"undecodable request\"}\n";
    let healing = rejected("this daemon predates healing — restart it after updating kinhin");
    let eta = rejected("this daemon predates ETA — restart it after updating kinhin");
    assert_eq!(
        failures(old).await,
        [
            rejected("undecodable request"),
            "benchmarks are not supported here: this daemon predates benchmarks — restart it after updating kinhin"
                .to_owned(),
            rejected("undecodable request"),
            rejected("this daemon predates benchmark reports — restart it after updating kinhin"),
            rejected("undecodable request"),
            healing.clone(),
            rejected("this daemon predates telemetry status — restart it after updating kinhin"),
            eta.clone(),
        ]
    );
    let client = Rogue::answering(old);
    assert_eq!(client.healing_decide("e", true).await.unwrap_err().to_string(), healing);
    assert_eq!(client.eta_clear().await.unwrap_err().to_string(), eta);
    assert_eq!(client.eta_rebuild().await.unwrap_err().to_string(), eta);

    let refusal = "{\"id\":1,\"ok\":false,\"error\":\"busy\"}\n";
    assert_eq!(failures(refusal).await, [(); 8].map(|()| rejected("busy")));
    let client = Rogue::answering(refusal);
    for result in [
        client.pipeline_detail("vm").await.map(drop),
        client.pipeline_log(&log_request()).await.map(drop),
        client.logs().await.map(drop),
        client.healing_decide("e", false).await,
    ] {
        assert_eq!(result.unwrap_err().to_string(), rejected("busy"));
    }
}

#[tokio::test]
async fn a_payload_of_the_wrong_shape_is_an_error() {
    // The payload is [].
    for error in failures("{\"id\":1,\"ok\":true,\"payload\":\"W10=\"}\n").await {
        assert!(error.starts_with("could not read the daemon's answer: "), "{error}");
    }
}

/// Request ids count up, so two calls of one client never share one.
#[tokio::test]
async fn every_request_has_an_id_of_its_own() {
    #[derive(Default)]
    struct Recorder(Arc<Mutex<Vec<Value>>>);

    #[async_trait]
    impl Connect for Recorder {
        async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
            let (ours, mut theirs) = duplex(1024);
            let requests = Arc::clone(&self.0);
            tokio::spawn(async move {
                let mut request = vec![0; 1024];
                let length = theirs.read(&mut request).await.unwrap();
                let request: Value = serde_json::from_slice(&request[..length]).unwrap();
                requests.lock().unwrap().push(request);
            });
            Ok(Box::new(ours))
        }
    }

    let recorder = Recorder::default();
    let requests = Arc::clone(&recorder.0);
    let client = Client::over(Arc::new(recorder));
    let payload = kinhin_daemon::document(&json!({"id": "vm"})).unwrap();
    client.command(RpcMethod::DeleteVm, Some(payload)).await.unwrap_err();
    client.clone().command(RpcMethod::Stop, None).await.unwrap_err();
    assert_eq!(
        *requests.lock().unwrap(),
        [
            json!({"id": 1, "method": "delete_vm", "payload": "eyJpZCI6InZtIn0="}),
            json!({"id": 2, "method": "stop"}),
        ]
    );
}
