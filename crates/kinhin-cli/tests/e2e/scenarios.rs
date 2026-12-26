//! What a user and a service manager do with it. `Tests/Contract/lifecycle.test.mjs` has the same for the Swift daemon.

use rustix::process::Signal;
use serde_json::{Value, json};

use crate::host::TestHost;

fn phase(fleet: &Value) -> &str {
    fleet["records"][0]["phase"].as_str().unwrap_or_default()
}

/// Waits until an instance runs the job that waits, and returns its name.
async fn until_busy(host: &TestHost) -> String {
    host.until("a runner", async || !host.runners().is_empty()).await;
    let runner = host.runners().remove(0);
    host.take_job(&runner);
    host.until("the job runs", async || phase(&host.fleet().await) == "busy")
        .await;
    assert_eq!(host.containers(), std::slice::from_ref(&runner));
    runner
}

#[tokio::test(flavor = "multi_thread")]
async fn a_job_gets_an_instance_that_survives_the_daemon() {
    let host = TestHost::new().await;
    host.queue(1);
    let first = host.daemon(true).await;
    let runner = until_busy(&host).await;
    let report = String::from_utf8(host.run(&["status"]).await.stdout).unwrap();
    assert!(report.starts_with("engine:    running\n"), "{report}");
    assert!(report.contains(&format!("  {runner}  busy [main]")), "{report}");

    let second = host.run(&["daemon"]).await;
    assert_eq!(second.status.code(), Some(4));
    let stderr = String::from_utf8(second.stderr).unwrap();
    assert!(stderr.contains("kinhin: a daemon is already running"), "{stderr}");

    assert_eq!(first.end(Signal::TERM).await.0.code(), Some(0));
    assert_eq!(host.code(&["status"]).await, 1);
    assert_eq!(host.containers(), std::slice::from_ref(&runner));

    let next = host.daemon(true).await;
    host.until("it is adopted", async || phase(&host.fleet().await) == "busy")
        .await;
    assert_eq!(host.fleet().await["records"][0]["id"], runner.as_str());
    host.finish_job(&runner);
    let is_gone = async || host.containers().is_empty() && host.fleet().await["records"] == json!([]);
    host.until("the instance is gone", is_gone).await;

    for (action, running, paused) in [
        ("pause", true, true),
        ("resume", true, false),
        ("stop", false, false),
        ("start", true, false),
    ] {
        assert_eq!(host.code(&[action]).await, 0, "{action}");
        let fleet = host.fleet().await;
        let state = (fleet["running"].as_bool(), fleet["paused"].as_bool());
        assert_eq!(state, (Some(running), Some(paused)), "{action}");
    }
    assert_eq!(next.end(Signal::INT).await.0.code(), Some(0));
    for action in ["status", "pause", "resume", "stop"] {
        assert_eq!(host.code(&[action]).await, 1, "{action}");
    }
    let logs = String::from_utf8(host.run(&["logs", "-n", "500"]).await.stdout).unwrap();
    assert!(
        logs.contains("serving RPC on ") && !logs.contains("the-token"),
        "{logs}"
    );
}

#[tokio::test(flavor = "multi_thread")]
async fn without_a_config_or_a_token_the_daemon_waits_for_one() {
    let host = TestHost::new().await;
    let config = host.config();
    host.configure("nonsense: 1\n");
    let daemon = host.daemon(false).await;
    let error = async || host.fleet().await["lastError"].as_str().unwrap_or_default().to_owned();
    assert!(error().await.contains("nonsense"));

    host.configure(&config);
    let start = host.run(&["start"]).await;
    assert_eq!(start.status.code(), Some(4));
    let stderr = String::from_utf8(start.stderr).unwrap();
    assert!(stderr.starts_with("kinhin: no account has a token in "), "{stderr}");
    assert!(error().await.starts_with("no account has a token in "));
    assert_eq!(daemon.end(Signal::TERM).await.0.code(), Some(0));
}

/// The daemon stays, and starts the fleet when the config is right.
#[tokio::test(flavor = "multi_thread")]
async fn windows_containers_do_not_start_on_another_system() {
    let host = TestHost::new().await;
    let config = host.config();
    host.configure(&config.replace("image: runner", "image: runner, platform: windows/amd64"));
    host.queue(1);
    let start = host.run(&["start"]).await;
    let stderr = String::from_utf8(start.stderr).unwrap();
    let daemon = host.daemon(true).await;
    let shown = host.fleet().await["lastError"].as_str().unwrap_or_default().to_owned();
    for said in [stderr, shown] {
        for reason in [
            "docker.platform: windows/amd64, which only runs on Windows",
            "account 'main' (forge: gitea, with docker.platform: windows/amd64)",
        ] {
            assert!(said.contains(reason), "{said}");
        }
    }
    assert_eq!(start.status.code(), Some(3));
    assert_eq!((host.containers(), host.runners()), (Vec::new(), Vec::new()));

    host.configure(&config);
    assert_eq!(host.code(&["start"]).await, 0);
    host.until("a runner", async || !host.runners().is_empty()).await;
    assert_eq!(daemon.end(Signal::TERM).await.0.code(), Some(0));
}

#[tokio::test(flavor = "multi_thread")]
async fn a_fleet_in_the_terminal_takes_its_instances_with_it() {
    let host = TestHost::new().await;
    host.queue(1);
    let fleet = host.spawn("start", true);
    host.until("a runner", async || !host.runners().is_empty()).await;
    let (status, printed) = fleet.end(Signal::INT).await;
    assert_eq!(status.code(), Some(0));
    assert_eq!(
        printed,
        "fleet running for gitea: acme/api — Ctrl-C to stop\n\nstopping…\n"
    );
    assert_eq!((host.containers(), host.runners()), (Vec::new(), Vec::new()));
}
