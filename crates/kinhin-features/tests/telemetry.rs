//! Telemetry from what is recorded to the collector: `TelemetryServiceTests`, `OTelBackendTests`,
//! `TelemetryTransportTests` and `TelemetryPersistenceTests` in Swift.
#![cfg(test)]

use std::path::Path;
use std::sync::Arc;
use std::time::{Duration, UNIX_EPOCH};

use kinhin_config::{JobAttribute, ListenAddress, LogFormat, LogLevel, OtlpProtocol, Signal, Telemetry};
use kinhin_core::clock::SystemClock;
use kinhin_core::log::{Level, Log, LogOptions, LogWriter};
use kinhin_core::redact::LogRedactor;
use kinhin_core::telemetry::{Attributes, Counter, Gauge, Histogram, Series, attribute};
use kinhin_domain::Secret;
use kinhin_features::telemetry::{Outcome, Service, Surroundings};
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::TempDir;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};
use tokio::time::sleep;
use wiremock::matchers::{header, path};
use wiremock::{Mock, MockServer, Request, ResponseTemplate};

/// Long enough for whatever is on its way.
const PATIENCE: Duration = Duration::from_mins(1);

struct Bench {
    service: Service,
    log: Log,
    os: Arc<FaultyOs>,
    support: TempDir,
    _writer: LogWriter,
}

impl Bench {
    fn new() -> Self {
        Self::with(&[])
    }

    fn with(environment: &[(&str, &str)]) -> Self {
        Self::in_folder(environment, TempDir::new().unwrap())
    }

    fn in_folder(environment: &[(&str, &str)], support: TempDir) -> Self {
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let clock = Arc::new(SystemClock::new());
        let sink = Box::new(std::io::sink());
        let (log, writer) = Log::new(LogOptions::default(), redactor.clone(), clock.clone(), sink);
        let os = Arc::new(FaultyOs::new());
        let service = Service::new(Surroundings {
            log: log.clone(),
            redactor,
            clock,
            os: os.clone(),
            support: support.path().to_owned(),
            environment: environment.iter().copied().collect(),
            version: "1.2.3".to_owned(),
            read_token: Arc::new(|name| match name {
                "good" => Ok(Some(Secret::new("collector-token".to_owned()))),
                _ => panic!("the store breaks"),
            }),
            place: "the token file",
        });
        Self {
            service,
            log,
            os,
            support,
            _writer: writer,
        }
    }

    /// Records one of each.
    fn record(&self) {
        let telemetry = self.log.telemetry();
        telemetry.count(Counter::JobsPickedUp, Attributes::new());
        telemetry.record(Histogram::RunDuration, 3.0, Attributes::new());
        let account = Attributes::from([(attribute::ACCOUNT, "collector-token".to_owned())]);
        telemetry.publish(
            Gauge::QueueDepth,
            vec![Series {
                attributes: account,
                value: 1.0,
            }],
        );
        if let Some(mut job) = telemetry.trace("kinhin.job", UNIX_EPOCH) {
            job.set(attribute::TASK, "deploy collector-token");
            job.set(attribute::RUN_ATTEMPT, kinhin_core::telemetry::Value::Number(1));
            job.child("run", UNIX_EPOCH).end(UNIX_EPOCH, Some("no collector-token"));
            job.end(UNIX_EPOCH, None);
        }
        self.log.info("engine", "a line with collector-token");
    }

    fn logged(&self, level: Level) -> Vec<String> {
        let entries = self.log.recent(1_000).into_iter();
        let own = entries.filter(|entry| entry.level == level);
        own.map(|entry| entry.message.clone()).collect()
    }

    fn failures(&self) -> u64 {
        self.service.status().unwrap().failures
    }
}

fn to(endpoint: &str) -> Telemetry {
    Telemetry {
        enabled: true,
        endpoint: Some(endpoint.to_owned()),
        ..Telemetry::default()
    }
}

/// Where a request went.
fn paths(requests: &[Request]) -> Vec<String> {
    let mut paths: Vec<_> = requests.iter().map(|request| request.url.path().to_owned()).collect();
    paths.sort_unstable();
    paths
}

fn has(request: &Request, text: &str) -> bool {
    request.body.windows(text.len()).any(|part| part == text.as_bytes())
}

async fn collector(status: u16) -> MockServer {
    let server = MockServer::start().await;
    let answer = ResponseTemplate::new(status).insert_header("grpc-status", "0");
    Mock::given(wiremock::matchers::method("POST"))
        .respond_with(answer)
        .mount(&server)
        .await;
    server
}

/// Waits until `is_so`, which something else brings about.
async fn until(mut is_so: impl AsyncFnMut() -> bool) {
    while !is_so().await {
        sleep(Duration::from_millis(5)).await;
    }
}

#[tokio::test]
async fn everything_arrives_without_secrets() {
    for protocol in [OtlpProtocol::HttpProtobuf, OtlpProtocol::Grpc] {
        let (server, bench) = (collector(200).await, Bench::new());
        let config = Telemetry {
            protocol,
            headers_keychain: Some("good".to_owned()),
            ..to(&server.uri())
        };
        assert_eq!(bench.service.apply(&config).await, Outcome::Started);
        assert!(bench.log.telemetry().is_on());
        bench.record();
        bench.service.shut_down(PATIENCE).await;
        assert!(!bench.log.telemetry().is_on());

        let requests = server.received_requests().await.unwrap();
        let expected = match protocol {
            OtlpProtocol::HttpProtobuf => ["/v1/logs", "/v1/metrics", "/v1/traces"].map(str::to_owned),
            OtlpProtocol::Grpc => {
                [("logs", "Logs"), ("metrics", "Metrics"), ("trace", "Trace")].map(|(package, service)| {
                    format!("/opentelemetry.proto.collector.{package}.v1.{service}Service/Export")
                })
            }
        };
        assert_eq!(paths(&requests), expected);
        for request in &requests {
            assert_eq!(request.headers["authorization"], "Bearer collector-token");
            assert!(!has(request, "collector-token"), "{}", request.url);
            assert!(has(request, "service.name"));
        }
        assert_eq!(bench.logged(Level::Warn), [""; 0]);
    }
}

/// `testApplyIsIdempotent`, `testReloadSwapsThePipeline`
#[tokio::test]
async fn only_a_change_starts_it_anew() {
    let (server, bench) = (collector(200).await, Bench::new());
    let off = Telemetry {
        log_format: LogFormat::Json,
        ..Telemetry::default()
    };
    assert_eq!(bench.service.apply(&off).await, Outcome::Off);
    assert!(bench.service.status().is_none());
    assert_eq!(bench.logged(Level::Info), [""; 0], "it was off before");

    let config = to(&server.uri());
    assert_eq!(bench.service.apply(&config).await, Outcome::Started);
    let started = bench.service.status().unwrap().started_at;
    let same = Telemetry {
        log_format: LogFormat::Json,
        ..config.clone()
    };
    assert_eq!(bench.service.apply(&same).await, Outcome::Unchanged);
    assert_eq!(bench.service.status().unwrap().started_at, started);
    let only_logs = Telemetry {
        signals: [Signal::Logs].into(),
        log_level: LogLevel::Warn,
        ..config
    };
    assert_eq!(bench.service.apply(&only_logs).await, Outcome::Started);
    server.reset().await;
    bench.record();
    bench.log.warn("engine", "careful");
    assert_eq!(bench.service.apply(&Telemetry::default()).await, Outcome::Off);
    let requests = server.received_requests().await.unwrap();
    assert_eq!(paths(&requests), ["/v1/logs"]);
    assert!(has(&requests[0], "careful") && !has(&requests[0], "a line with"));
    assert_eq!(bench.logged(Level::Info).last().unwrap(), "disabled");
    // It is off already.
    bench.service.shut_down(PATIENCE).await;
}

#[tokio::test]
async fn the_status_says_what_it_does() {
    let bench = Bench::with(&[("OTEL_TRACES_SAMPLER", "dice")]);
    let config = Telemetry {
        job_attributes: [JobAttribute::Workflow, JobAttribute::Repository].into(),
        prometheus_listen: ListenAddress::parse(&free_address().await),
        sampling_ratio: 0.5,
        persist: true,
        log_level: LogLevel::Error,
        ..to("http://me:hidden@localhost:1/")
    };
    assert_eq!(bench.service.apply(&config).await, Outcome::Started);
    let status = bench.service.status().unwrap();
    assert_eq!(status.signals, ["logs", "metrics", "traces"]);
    assert_eq!(status.protocol, "http/protobuf");
    assert_eq!(status.endpoints["logs"], "http://localhost:1/v1/logs");
    let address = config.prometheus_listen.unwrap();
    assert_eq!(status.prometheus, Some(format!("127.0.0.1:{}", address.port)));
    assert_eq!(status.job_attributes, ["repository", "workflow"]);
    assert!(status.persist && (status.sampling_ratio - 0.5).abs() < f64::EPSILON);
    assert_eq!((status.failures, status.last_failure), (0, None));
    let options = bench.log.telemetry().options();
    assert!(options.by_repository && options.by_workflow);
    assert_eq!(options.log_level, Some(Level::Error));
    assert!(bench.logged(Level::Warn)[0].contains("'dice' is not"));
}

async fn free_address() -> String {
    let taken = TcpListener::bind("127.0.0.1:0").await.unwrap();
    taken.local_addr().unwrap().to_string()
}

#[tokio::test]
async fn prometheus_can_fetch_the_metrics() {
    let bench = Bench::new();
    let address = free_address().await;
    let config = Telemetry {
        signals: [Signal::Metrics].into(),
        prometheus_listen: ListenAddress::parse(&address),
        headers_keychain: Some("good".to_owned()),
        log_level: LogLevel::Debug,
        ..to("http://localhost:1")
    };
    assert_eq!(bench.service.apply(&config).await, Outcome::Started);
    bench.record();
    let mut client = TcpStream::connect(&address).await.unwrap();
    client.write_all(b"GET /metrics HTTP/1.1\r\n\r\n").await.unwrap();
    let mut page = String::new();
    client.read_to_string(&mut page).await.unwrap();
    assert!(page.contains("\nkinhin_jobs_picked_up 1\n"), "{page}");
    assert!(
        page.contains("\nkinhin_queue_depth{kinhin_account=\"[REDACTED]\"} 1\n"),
        "{page}"
    );
    // The address is free again for the next one.
    let open = Telemetry {
        prometheus_listen: ListenAddress::parse(&address.replace("127.0.0.1", "0.0.0.0")),
        ..config
    };
    assert_eq!(bench.service.apply(&open).await, Outcome::Started);
    let warnings = bench.logged(Level::Warn);
    assert!(
        warnings.last().unwrap().contains("which is not loopback"),
        "{warnings:?}"
    );
}

#[tokio::test]
async fn what_cannot_start_leaves_it_off() {
    let missing = Bench::with(&[("OTEL_EXPORTER_OTLP_CERTIFICATE", "/nowhere/ca.pem")]);
    let folder = TempDir::new().unwrap();
    let file = |name: &str, text: &str| {
        let path = folder.path().join(name);
        std::fs::write(&path, text).unwrap();
        path.to_string_lossy().into_owned()
    };
    let (empty, broken) = (
        file("empty.pem", "nothing"),
        file(
            "broken.pem",
            "-----BEGIN CERTIFICATE-----\n!\n-----END CERTIFICATE-----\n",
        ),
    );
    let with_file = |path: &str| Bench::with(&[("OTEL_EXPORTER_OTLP_CERTIFICATE", path)]);
    let taken = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let busy = Telemetry {
        prometheus_listen: ListenAddress::parse(&taken.local_addr().unwrap().to_string()),
        ..to("https://localhost:1")
    };
    let kept = Telemetry {
        persist: true,
        ..to("https://localhost:1")
    };
    let (full, half_full) = (Bench::new(), Bench::new());
    full.os.fail(Call::CreateDir, 1, std::io::ErrorKind::StorageFull);
    // The place of the lines is taken, that of the traces is not.
    std::fs::create_dir(half_full.support.path().join("telemetry-queue")).unwrap();
    std::fs::write(half_full.support.path().join("telemetry-queue/logs"), "").unwrap();
    for (bench, config, why) in [
        (missing, to("https://localhost:1"), "cannot read '/nowhere/ca.pem'"),
        (
            with_file(&empty),
            to("https://localhost:1"),
            "contains no PEM certificate",
        ),
        (with_file(&broken), to("https://localhost:1"), "could not be set up"),
        (Bench::new(), busy, "could not start the Prometheus endpoint"),
        (full, kept.clone(), "telemetry.persist: cannot use the queue directory"),
        (half_full, kept, "telemetry.persist: cannot use the queue directory"),
    ] {
        let outcome = bench.service.apply(&config).await;
        assert!(
            matches!(&outcome, Outcome::Failed(reason) if reason.contains(why)),
            "{outcome:?}"
        );
        assert!(!bench.log.telemetry().is_on());
        assert!(bench.logged(Level::Error)[0].ends_with("telemetry stays off"));
    }
    // A store that breaks down says nothing about the config.
    let bench = Bench::new();
    let config = Telemetry {
        headers_keychain: Some("broken".to_owned()),
        ..to("http://localhost:1")
    };
    assert_eq!(bench.service.apply(&config).await, Outcome::Off);
}

#[tokio::test]
async fn a_collector_on_another_machine_is_asked_too() {
    let bench = Bench::with(&[("OTEL_METRIC_EXPORT_INTERVAL", "1000")]);
    // No machine has a name that ends so.
    let config = to("http://collector.invalid:4318");
    assert_eq!(bench.service.apply(&config).await, Outcome::Started);
    bench.record();
    until(async || bench.failures() > 0).await;
    let (_, why) = bench.service.status().unwrap().last_failure.unwrap();
    assert!(why.contains(" not sent to http://collector.invalid:4318/v1/"), "{why}");
}

#[tokio::test]
async fn only_the_own_certificates_are_trusted() {
    let ca_file = Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/telemetry/ca.pem");
    let bench = Bench::with(&[("OTEL_EXPORTER_OTLP_CERTIFICATE", &ca_file.to_string_lossy())]);
    assert_eq!(bench.service.apply(&to("https://localhost:1")).await, Outcome::Started);
    assert!(bench.logged(Level::Info)[0].contains(" ca=custom"));
}

/// What a collector refuses for good is dropped; the rest is sent again.
#[tokio::test]
async fn what_the_collector_cannot_take_now_is_sent_later() {
    let server = MockServer::start().await;
    let (busy, wrong) = (ResponseTemplate::new(503), ResponseTemplate::new(400));
    Mock::given(path("/v1/traces"))
        .respond_with(busy)
        .up_to_n_times(1)
        .mount(&server)
        .await;
    Mock::given(path("/v1/logs"))
        .respond_with(wrong)
        .up_to_n_times(1)
        .mount(&server)
        .await;
    Mock::given(header("content-type", "application/x-protobuf"))
        .respond_with(ResponseTemplate::new(200))
        .mount(&server)
        .await;
    let bench = Bench::with(&[("OTEL_METRIC_EXPORT_INTERVAL", "1000")]);
    assert_eq!(bench.service.apply(&to(&server.uri())).await, Outcome::Started);
    bench.record();
    let sent = async |path: &str| {
        let requests = server.received_requests().await.unwrap();
        let own = requests.into_iter().filter(|request| request.url.path() == path);
        own.map(|request| request.body).collect::<Vec<_>>()
    };
    until(async || sent("/v1/traces").await.len() == 2).await;
    let traces = sent("/v1/traces").await;
    assert_eq!(traces[0], traces[1]);
    until(async || bench.failures() == 2).await;
    let (_, why) = bench.service.status().unwrap().last_failure.unwrap();
    assert!(
        why.contains(" not sent to http://127.0.0.1:") && why.contains("HTTP "),
        "{why}"
    );
    bench.service.shut_down(PATIENCE).await;
    assert_eq!(sent("/v1/logs").await.len(), 1, "it would be refused again");
    assert_eq!(bench.logged(Level::Warn).len(), 2);
    let metrics = sent("/v1/metrics").await;
    let failures = b"kinhin.telemetry.export.failures";
    assert!(
        metrics
            .last()
            .unwrap()
            .windows(failures.len())
            .any(|part| part == failures)
    );
}

#[tokio::test]
async fn many_spans_do_not_wait_for_their_turn() {
    let (server, bench) = (collector(200).await, Bench::new());
    let config = Telemetry {
        export_interval_seconds: 3_600,
        ..to(&server.uri())
    };
    assert_eq!(bench.service.apply(&config).await, Outcome::Started);
    for _ in 0..512 {
        bench.record();
    }
    until(async || server.received_requests().await.unwrap().len() >= 2).await;
    let sent = paths(&server.received_requests().await.unwrap());
    assert!(!sent.contains(&"/v1/metrics".to_owned()));
}

/// A flood that nothing can take away in time.
#[tokio::test]
async fn too_many_lines_are_a_failure_and_no_burden() {
    let bench = Bench::new();
    assert_eq!(bench.service.apply(&to("http://localhost:1")).await, Outcome::Started);
    // This test has one thread, so nothing is sent before it waits.
    for _ in 0..2_050 {
        bench.log.info("engine", "again");
    }
    until(async || bench.failures() > 0).await;
    until(async || {
        let warnings = bench.logged(Level::Warn);
        warnings
            .iter()
            .any(|line| line.contains("of the logs were too many to keep"))
    })
    .await;
}

/// `testQueuedSpansAreSentByTheNextProcess`
#[tokio::test]
async fn what_is_kept_on_disk_is_sent_by_the_next_daemon() {
    let config = |endpoint: &str| Telemetry {
        persist: true,
        signals: [Signal::Traces].into(),
        ..to(endpoint)
    };
    let first = Bench::new();
    // Nobody is there.
    assert_eq!(
        first.service.apply(&config("http://localhost:1")).await,
        Outcome::Started
    );
    first.record();
    first.service.shut_down(PATIENCE).await;
    let warnings = first.logged(Level::Warn);
    assert!(warnings[0].contains("traces not sent to http://localhost:1/v1/traces"));

    let server = collector(200).await;
    let next = Bench::in_folder(&[], first.support);
    assert_eq!(next.service.apply(&config(&server.uri())).await, Outcome::Started);
    next.service.shut_down(PATIENCE).await;
    let requests = server.received_requests().await.unwrap();
    assert_eq!(requests.len(), 1);
    assert!(has(&requests[0], "kinhin.job"));
}

#[tokio::test]
async fn a_disk_that_fails_loses_only_telemetry() {
    let (server, bench) = (collector(200).await, Bench::new());
    let config = Telemetry {
        persist: true,
        signals: [Signal::Traces].into(),
        ..to(&server.uri())
    };
    assert_eq!(bench.service.apply(&config).await, Outcome::Started);
    // The message is not written; then the folder cannot be read, and nothing can be removed from it.
    bench.os.fail(Call::Rename, 1, std::io::ErrorKind::StorageFull);
    bench.os.fail(Call::ReadDir, 1, std::io::ErrorKind::PermissionDenied);
    bench.os.fail(Call::ReadDir, 2, std::io::ErrorKind::PermissionDenied);
    bench.record();
    bench.service.shut_down(PATIENCE).await;
    let warnings = bench.logged(Level::Warn);
    assert_eq!(warnings.len(), 2, "the folder has the same problem twice: {warnings:?}");
    assert!(server.received_requests().await.unwrap().is_empty());
}

/// gRPC says how it went before the answer when there is none.
#[tokio::test]
async fn a_grpc_collector_says_why_it_refuses() {
    for (status, message, is_kept) in [("16", "bad%20token", false), ("14", "", true)] {
        let server = MockServer::start().await;
        let answer = ResponseTemplate::new(200)
            .insert_header("grpc-status", status)
            .insert_header("grpc-message", message);
        Mock::given(header("content-type", "application/grpc"))
            .and(header("te", "trailers"))
            .respond_with(answer)
            .mount(&server)
            .await;
        let bench = Bench::new();
        let config = Telemetry {
            protocol: OtlpProtocol::Grpc,
            persist: true,
            signals: [Signal::Traces].into(),
            ..to(&server.uri())
        };
        assert_eq!(bench.service.apply(&config).await, Outcome::Started);
        bench.record();
        bench.service.shut_down(PATIENCE).await;
        let expected = format!("gRPC status {status} {}", message.replace("%20", " "));
        let warning = bench.logged(Level::Warn).remove(0);
        assert!(warning.ends_with(expected.trim_end()), "{warning}");
        let queue = bench.support.path().join("telemetry-queue/traces");
        assert_eq!(std::fs::read_dir(queue).unwrap().count(), usize::from(is_kept));
    }
}

/// Answers one call the way a real server does: the status comes after the answer. The bytes are HTTP/2 frames: length,
/// kind, flags and stream, then headers that are written out.
async fn answer_with_trailers(listener: TcpListener, status: Option<&str>) {
    let (mut client, _) = listener.accept().await.unwrap();
    let settings = [0, 0, 0, 4, 0, 0, 0, 0, 0];
    client.write_all(&settings).await.unwrap();
    // The request has come whole when its last frame says so.
    let mut received = vec![0; 24];
    client.read_exact(&mut received).await.unwrap();
    loop {
        let mut head = [0; 9];
        client.read_exact(&mut head).await.unwrap();
        let length = usize::from(head[1]) << 8 | usize::from(head[2]);
        client.read_exact(&mut vec![0; length]).await.unwrap();
        let (is_data, is_last) = (head[3] == 0, head[4] & 1 == 1);
        if is_data && is_last {
            break;
        }
    }
    let acknowledged = [0, 0, 0, 4, 1, 0, 0, 0, 0];
    // `:status: 200` has a number of its own.
    let headers = [0, 0, 1, 1, 4, 0, 0, 0, 1, 0x88];
    let answer = [0, 0, 5, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0];
    client
        .write_all(&[&acknowledged[..], &headers, &answer].concat())
        .await
        .unwrap();
    if let Some(status) = status {
        let mut trailers = vec![0, 0, 15, 1, 5, 0, 0, 0, 1, 0, 11];
        trailers.extend(b"grpc-status");
        trailers.extend([1, status.as_bytes()[0]]);
        client.write_all(&trailers).await.unwrap();
    } else {
        // It gives up on the call (RST_STREAM, internal error). A lost connection could also hide the headers above.
        client
            .write_all(&[0, 0, 4, 3, 0, 0, 0, 0, 1, 0, 0, 0, 2])
            .await
            .unwrap();
    }
    // Until the client has read it.
    let _ = client.read_to_end(&mut Vec::new()).await;
}

#[tokio::test]
async fn a_grpc_collector_can_say_how_it_went_after_its_answer() {
    for (status, why) in [
        (Some("0"), None),
        (Some("8"), Some("gRPC status 8")),
        (None, Some("not sent to")),
    ] {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let endpoint = format!("http://{}", listener.local_addr().unwrap());
        let server = tokio::spawn(answer_with_trailers(listener, status));
        let bench = Bench::new();
        let config = Telemetry {
            protocol: OtlpProtocol::Grpc,
            signals: [Signal::Traces].into(),
            ..to(&endpoint)
        };
        assert_eq!(bench.service.apply(&config).await, Outcome::Started);
        bench.record();
        bench.service.shut_down(PATIENCE).await;
        let warnings = bench.logged(Level::Warn);
        assert_eq!(warnings.len(), usize::from(why.is_some()), "{warnings:?}");
        assert!(warnings.iter().all(|line| line.contains(why.unwrap())));
        server.abort();
    }
}
