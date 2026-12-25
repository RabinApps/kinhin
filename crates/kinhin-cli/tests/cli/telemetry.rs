//! `telemetry`. `TelemetryCommandTests`.

use std::time::UNIX_EPOCH;

use serde_json::{Value, json};

use crate::world::{Outcome, Script, World};

/// Seconds from 1970 to 2001, where the dates of the RPC count from.
const REFERENCE: f64 = 978_307_200.0;

/// The date `seconds` ago, as the RPC has it.
fn ago(seconds: f64) -> f64 {
    let now = std::time::SystemTime::now().duration_since(UNIX_EPOCH).unwrap();
    now.as_secs_f64() - REFERENCE - seconds
}

fn is_on(more: &Value) -> Value {
    let mut status = json!({
        "enabled": true, "signals": ["logs", "metrics", "traces"], "otlpProtocol": "grpc", "jobAttributes": [],
        "endpoints": {"logs": "http://localhost:4317", "traces": "http://localhost:4318/v1/traces"},
        "exportFailures": 0,
    });
    let status_fields = status.as_object_mut().unwrap();
    status_fields.extend(more.as_object().unwrap().clone());
    status
}

async fn asked(status: Value, arguments: &[&str]) -> Outcome {
    let daemon = Script::new(&[("telemetry_status", Ok(Some(status)))]);
    World::with_daemon(&daemon).run(arguments).await
}

#[tokio::test]
async fn it_shows_what_the_daemon_sends() {
    let off = json!({"enabled": false, "signals": [], "endpoints": {}, "jobAttributes": [], "exportFailures": 0});
    let shown = asked(off, &["telemetry"]).await;
    let text = "telemetry is off (telemetry.enabled is false, or OTEL_SDK_DISABLED is set)\n";
    assert_eq!((shown.code, shown.stdout.as_str()), (0, text));

    let shown = asked(is_on(&json!({"samplingRatio": 1.0})), &["telemetry", "status"]).await;
    let head = "telemetry: on, grpc, signals logs, metrics, traces\n  logs -> http://localhost:4317\n  \
                traces -> http://localhost:4318/v1/traces\n";
    assert_eq!(shown.code, 0);
    assert_eq!(shown.stdout, format!("{head}  no export problems reported\n"));

    let more = json!({
        "prometheus": "127.0.0.1:9464", "jobAttributes": ["repository", "workflow"], "samplingRatio": 0.07,
        "persist": true, "startedAt": ago(7_300.0),
    });
    let shown = asked(is_on(&more), &["telemetry"]).await;
    let rest = "  prometheus: http://127.0.0.1:9464/metrics\n  job dimensions: repository, workflow\n  \
                trace sampling: 7% of jobs\n  persist: spans and logs are queued on disk\n  running since 2h ago\n  \
                no export problems reported\n";
    assert_eq!(shown.stdout, format!("{head}{rest}"));

    // Swift's daemon always says how. One that does not is no reason to fail.
    let mut unknown = is_on(&json!({"signals": ["logs"], "samplingRatio": 0.5}));
    unknown.as_object_mut().unwrap().remove("otlpProtocol");
    let shown = asked(unknown, &["telemetry"]).await;
    assert!(shown.stdout.starts_with("telemetry: on, ?, signals logs\n"));
    assert!(!shown.stdout.contains("sampling"));
}

#[tokio::test]
async fn a_failure_of_the_last_minutes_needs_attention() {
    for (seconds, code, part) in [
        (30.0, 1, "  export problem (30s ago, 4 so far): refused\n"),
        (200.0, 1, "  export problem (3m ago, 4 so far): refused\n"),
        (600.0, 0, "  last export problem (10m ago, 4 so far): refused\n"),
    ] {
        let failed = json!({"exportFailures": 4, "lastFailure": "refused", "lastFailureAt": ago(seconds + 0.2)});
        let shown = asked(is_on(&failed), &["telemetry"]).await;
        assert_eq!(shown.code, code);
        // A busy machine takes a second or more to get here.
        let shown = ["(31s", "(32s", "(33s"]
            .iter()
            .fold(shown.stdout, |text, late| text.replace(late, "(30s"));
        assert!(shown.ends_with(part), "{shown}");
        let quiet = asked(is_on(&failed), &["telemetry", "-q"]).await;
        assert_eq!((quiet.code, quiet.stdout.as_str()), (code, ""));
    }
}

#[tokio::test]
async fn a_script_can_read_the_dates() {
    let shown = asked(is_on(&json!({"startedAt": 0.0})), &["telemetry", "--json"]).await;
    let expected = is_on(&json!({"startedAt": "2001-01-01T00:00:00Z"}));
    assert_eq!(shown.json(), json!({"daemon": true, "status": expected}));
}

/// `testDocumentWithoutADaemonDescribesTheConfig`
#[tokio::test]
async fn without_a_daemon_it_says_what_the_config_would_start() {
    let world = World::new();
    let shown = world.run(&["telemetry"]).await;
    let text = "no daemon is running; telemetry is off in the config\n";
    assert_eq!((shown.code, shown.stdout.as_str()), (0, text));

    world.write(
        "config.yaml",
        "telemetry: {enabled: true, endpoint: 'http://localhost:4318', signals: [traces, metrics], prometheus_listen: \
         '127.0.0.1:9464'}\n",
    );
    let shown = world.run(&["telemetry", "status"]).await;
    assert_eq!(shown.code, 1);
    assert!(
        shown
            .stdout
            .starts_with("telemetry is enabled in the config, but no daemon is running")
    );
    let document = world.run(&["telemetry", "status", "--json"]).await.json();
    assert_eq!(document["daemon"], false);
    let expected = json!({
        "enabled": true, "endpoints": {}, "exportFailures": 0, "jobAttributes": [],
        "prometheus": "127.0.0.1:9464", "signals": ["metrics", "traces"],
    });
    assert_eq!(document["status"], expected);
    world.write(
        "config.yaml",
        "telemetry: {enabled: true, prometheus_listen: '[::1]:9464'}\n",
    );
    let document = world.run(&["telemetry", "--json"]).await.json();
    assert_eq!(document["status"]["prometheus"], "[::1]:9464");
}

#[tokio::test]
async fn a_daemon_that_refuses_is_a_failure() {
    let daemon = Script::new(&[("telemetry_status", Err("broken"))]);
    let shown = World::with_daemon(&daemon).run(&["telemetry"]).await;
    assert_eq!(shown.code, 4);
    assert!(shown.stderr.contains("broken"), "{}", shown.stderr);
}

#[tokio::test]
async fn what_cannot_be_asked_is_a_failure() {
    let daemon = Script::new(&[("telemetry_status", Err("broken"))]);
    let refused = World::with_daemon(&daemon).run(&["telemetry"]).await;
    let text = "kinhin: broken\n";
    assert_eq!((refused.code, refused.stderr.as_str()), (4, text));

    let mut world = World::new();
    world.set("KINHIN_INSTANCE_PREFIX", "not a prefix!");
    let outcome = world.run(&["telemetry"]).await;
    assert_eq!(outcome.code, 1);
    assert!(outcome.stderr.contains("KINHIN_INSTANCE_PREFIX"), "{outcome:?}");
}
