//! `telemetry:` and `telemetry_status`, with a collector that takes everything. `TelemetryServiceTests`.

use kinhin_schema::rpc::{RpcMethod, TelemetryStatus};
use kinhin_testkit::runtime::RuntimeOperation;
use wiremock::{Mock, MockServer, ResponseTemplate};

use crate::world::{CONFIG, Running, World, ask, until};

/// A server that answers every request with `status`.
async fn collector(status: u16) -> MockServer {
    let server = MockServer::start().await;
    let answer = ResponseTemplate::new(status);
    Mock::given(wiremock::matchers::any())
        .respond_with(answer)
        .mount(&server)
        .await;
    server
}

/// Whether some request of the kind `signal` has `text` in it.
async fn has(server: &MockServer, signal: &str, text: &str) -> bool {
    let requests = server.received_requests().await.unwrap_or_default();
    let mut own = requests
        .iter()
        .filter(|request| request.url.path() == format!("/v1/{signal}"));
    own.any(|request| {
        let mut parts = request.body.windows(text.len());
        parts.any(|part| part == text.as_bytes())
    })
}

fn sending_to(server: &MockServer) -> String {
    let endpoint = server.uri();
    format!(
        "{CONFIG}telemetry: {{enabled: true, endpoint: '{endpoint}', headers_keychain: ops, export_interval_seconds: 1}}\n"
    )
}

async fn telemetry(daemon: &Running) -> TelemetryStatus {
    ask(&daemon.client, RpcMethod::TelemetryStatus).await
}

async fn reload(daemon: &Running) {
    daemon.client.command(RpcMethod::ReloadConfig, None).await.unwrap();
}

/// `testStatusReportsDisabled`, and that a new config needs no new engine for it.
#[tokio::test]
async fn it_is_off_until_the_config_wants_it() {
    let world = World::new();
    let daemon = world.start().await;
    let off = serde_json::json!({
        "enabled": false, "endpoints": {}, "exportFailures": 0, "jobAttributes": [], "signals": []
    });
    let status = async || serde_json::to_value(telemetry(&daemon).await).unwrap();
    assert_eq!(status().await, off);

    let server = collector(200).await;
    world.configure(&sending_to(&server));
    reload(&daemon).await;
    assert!(!daemon.logged("engine rebuilt"));
    let found = telemetry(&daemon).await;
    assert!(found.enabled && found.started_at.is_some());
    assert_eq!(found.signals, ["logs", "metrics", "traces"]);
    assert_eq!(found.endpoints["logs"], format!("{}/v1/logs", server.uri()));
    assert_eq!(found.otlp_protocol.as_deref(), Some("http/protobuf"));
    assert_eq!((found.persist, found.sampling_ratio), (Some(false), Some(1.0)));
    assert_eq!((found.export_failures, found.last_failure_at), (0, None));

    world.configure(CONFIG);
    reload(&daemon).await;
    assert_eq!(status().await, off);
    daemon.end().await.unwrap();
}

/// The end of a daemon sends what is left, and says who it was. Nothing in it is a secret.
#[tokio::test]
async fn the_end_of_the_daemon_sends_the_rest() {
    let mut world = World::new();
    world.environment.push((
        "KINHIN_TOKEN_TELEMETRY_OPS",
        "authorization=Bearer a-collector-token".to_owned(),
    ));
    let server = collector(200).await;
    world.configure(&sending_to(&server));
    world.wait_for_jobs(1);
    let mut provisioned = world.outside.runtime.control().park_next(RuntimeOperation::AwaitReady);
    let daemon = world.start().await;
    provisioned.reached().await;
    provisioned.release();
    daemon.end().await.unwrap();
    assert!(has(&server, "metrics", "kinhin.runner.provision.duration").await);
    assert!(has(&server, "metrics", "1.2.3").await);
    assert!(has(&server, "logs", "detaching from the fleet").await);
    for signal in ["metrics", "logs", "traces"] {
        for secret in ["a-stored-token", "a-collector-token"] {
            assert!(!has(&server, signal, secret).await, "{signal}");
        }
    }
}

/// A collector that is away holds up nothing.
#[tokio::test]
async fn what_cannot_be_sent_is_in_the_status() {
    let world = World::new();
    let server = collector(400).await;
    world.configure(&sending_to(&server));
    let daemon = world.start().await;
    until("a failure", async || telemetry(&daemon).await.export_failures > 0).await;
    let found = telemetry(&daemon).await;
    assert!(found.last_failure_at.is_some());
    let problem = found.last_failure.unwrap();
    assert!(problem.contains("400"), "{problem}");
    assert!(daemon.status().await.running);
    daemon.end().await.unwrap();
}

/// After a reset nothing says where to send it.
#[tokio::test]
async fn it_ends_with_the_config() {
    let world = World::new();
    let server = collector(200).await;
    world.configure(&sending_to(&server));
    let daemon = world.start().await;
    assert!(telemetry(&daemon).await.enabled);
    daemon.client.command(RpcMethod::Stop, None).await.unwrap();
    std::fs::remove_file(world.file("config.yaml")).unwrap();
    daemon.client.command(RpcMethod::ReloadConfig, None).await.unwrap_err();
    assert!(!telemetry(&daemon).await.enabled);
    daemon.end().await.unwrap();
}

/// `kinhin start` without a daemon
#[tokio::test]
async fn a_fleet_in_the_terminal_has_it_too() {
    let world = World::new();
    let server = collector(200).await;
    world.configure(&sending_to(&server));
    world.terminal().run(async {}, |_| {}).await.unwrap();
    assert!(has(&server, "logs", "stopping fleet engine").await);
}
