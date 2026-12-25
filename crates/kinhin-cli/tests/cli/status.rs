//! `status`: `StatusDocumentTests` and `scripts/golden/expected/{no-daemon,daemon-reads}.txt`.

use std::sync::Arc;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use kinhin_core::clock::Clock;
use serde_json::json;

use crate::start::status;
use crate::world::{Script, World};

const VERSION: &str = env!("CARGO_PKG_VERSION");

#[tokio::test]
async fn without_a_daemon_it_says_so_and_exits_with_1() {
    let world = World::new();
    let text = world.run(&["status"]).await;
    assert_eq!(
        (text.code, text.stdout.as_str(), text.stderr.as_str()),
        (1, "daemon: not running\n", "")
    );
    let document = world.run(&["status", "--json"]).await;
    assert_eq!(
        (document.code, document.stdout.as_str()),
        (1, "{\n  \"daemonRunning\": false\n}\n")
    );
    let quiet = world.run(&["status", "--quiet"]).await;
    assert_eq!((quiet.code, quiet.stdout.as_str(), quiet.stderr.as_str()), (1, "", ""));

    world.write("config.yaml", "docker: {image: runner}\n");
    let room = world.run(&["status"]).await;
    assert_eq!((room.code, room.stderr.as_str()), (1, ""));
    assert!(room.stdout.starts_with("daemon: not running\ncapacity: "), "{room:?}");
    world.write("config.yaml", "nonsense: 1\n");
    let broken = world.run(&["status"]).await;
    assert_eq!(broken.stdout, "daemon: not running\n");
    assert!(
        broken
            .stderr
            .starts_with("warning: could not read the config (config: "),
        "{broken:?}"
    );
    assert!(broken.stderr.ends_with("); capacity is not shown\n"));
}

#[tokio::test]
async fn a_daemon_that_answers_is_healthy() {
    let ping = |version: &str| ("ping", Ok(Some(json!({"pong": true, "version": version}))));
    let mut fleet = status(true, false);
    fleet["autoResume"] = json!(true);
    fleet["draining"] = json!(false);
    fleet["runningTasks"] = json!(0);
    fleet["pollInterval"] = json!(20);
    fleet["queuePolledAt"] = json!(0.0);
    let world = World::with_daemon(&Script::new(&[("status", Ok(Some(fleet.clone()))), ping(VERSION)]));
    let text = world.run(&["status"]).await;
    assert_eq!((text.code, text.stderr.as_str()), (0, ""));
    assert!(text.stdout.starts_with("engine:    running\n"), "{}", text.stdout);
    let document = world.run(&["status", "--json"]).await;
    assert_eq!(document.code, 0);
    let mut document = document.json();
    assert!(document["queueAgeSeconds"].as_i64().unwrap() > 700_000_000);
    document.as_object_mut().unwrap().remove("queueAgeSeconds");
    let expected = json!({
        "daemonRunning": true, "fleet": fleet, "running": true, "paused": false, "autoResume": true,
        "draining": false, "runningTasks": 0, "pollInterval": 20,
    });
    assert_eq!(document, expected);
    let quiet = world.run(&["status", "-q"]).await;
    assert_eq!((quiet.code, quiet.stdout.as_str()), (0, ""));

    // While it estimates, how long the queue takes.
    let estimates = json!({
        "enabled": true, "storeBuilt": true, "samples": 3, "runningJobEstimates": [],
        "queueClear": {
            "samples": 3, "typicalDurationSeconds": 60.0, "medianDurationSeconds": 60.0, "queueDepth": 1,
            "effectiveJobCapacity": 1, "estimatedClearSeconds": 60.1, "confidence": "low",
            "jobEstimates": [{"id": "1", "estimatedFinishSeconds": 60.1}],
        },
    });
    for (is_enabled, seconds) in [(true, Some(60.0)), (false, None)] {
        let mut answer = estimates.clone();
        answer["enabled"] = json!(is_enabled);
        let answers = [("status", Ok(Some(fleet.clone()))), ("eta_status", Ok(Some(answer)))];
        let world = World::with_daemon(&Script::new(&answers));
        let document = world.run(&["status", "--json"]).await.json();
        assert_eq!(document["eta"]["queueClear"]["estimatedClearSeconds"].as_f64(), seconds);
        assert_eq!(document.get("eta").is_some(), is_enabled);
    }

    // What an older daemon does not send is left out.
    let old = World::with_daemon(&Script::new(&[("status", Ok(Some(status(false, false))))]));
    let document = old.run(&["status", "--json"]).await.json();
    let expected = json!({"daemonRunning": true, "fleet": status(false, false), "running": false, "paused": false});
    assert_eq!(document, expected);
}

/// `DaemonRestartTests.testVersionMismatchNote`
#[tokio::test]
async fn a_daemon_of_another_version_is_worth_a_warning() {
    let fleet = || ("status", Ok(Some(status(true, false))));
    let cases = [
        (
            Ok(Some(json!({"pong": true, "version": "9.9.9"}))),
            "warning: the daemon runs 9.9.9, this kinhin is ",
        ),
        (Ok(None), "warning: the daemon runs an older build, this kinhin is "),
        (Err("no"), ""),
    ];
    for (ping, warning) in cases {
        let world = World::with_daemon(&Script::new(&[fleet(), ("ping", ping)]));
        let outcome = world.run(&["status"]).await;
        assert_eq!(outcome.code, 0);
        assert!(outcome.stderr.starts_with(warning), "{}", outcome.stderr);
        assert_eq!(outcome.stderr.is_empty(), warning.is_empty());
    }
}

#[tokio::test]
async fn a_daemon_that_refuses_is_a_failure() {
    let world = World::with_daemon(&Script::new(&[("status", Err("broken"))]));
    let outcome = world.run(&["status"]).await;
    let text = "kinhin: daemon rejected the request: broken\n";
    assert_eq!((outcome.code, outcome.stderr.as_str()), (4, text));
}

/// A clock no date can be made of.
pub struct FarFuture;

impl Clock for FarFuture {
    fn wall(&self) -> SystemTime {
        UNIX_EPOCH + Duration::from_secs(300_000_000_001)
    }

    fn awake(&self) -> Duration {
        Duration::ZERO
    }

    fn elapsed(&self) -> Duration {
        Duration::ZERO
    }
}

#[tokio::test]
async fn an_age_needs_a_date() {
    let mut world = World::new();
    world.clock = Arc::new(FarFuture);
    for command in ["status", "telemetry"] {
        let outcome = world.run(&[command]).await;
        assert_eq!(outcome.code, 1);
        assert!(
            outcome
                .stderr
                .starts_with("kinhin: the clock of this machine is wrong: "),
            "{outcome:?}"
        );
    }
}
