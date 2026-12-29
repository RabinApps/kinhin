//! How calls run: the slow handler of `RPCWireTests`, and of `Tests/Contract` the order of changes and the timeout.

use std::time::Duration;

use kinhin_daemon::{Call, Limits};
use kinhin_schema::method_spec;
use kinhin_schema::rpc::RpcMethod;
use serde_json::json;
use tokio::io::AsyncWriteExt;
use tokio::time::Instant;

use crate::support::{Daemon, Setup, lines, refused, shown};

/// The contract suite's "mutations run one at a time in arrival order; reads do not wait".
#[tokio::test(start_paused = true)]
async fn changes_run_one_after_another_and_nothing_else_waits_for_them() {
    let daemon = Daemon::start();
    let mut stopping = daemon.engine.hold(Call::Stop);
    let stop = daemon.call(RpcMethod::Stop, None);
    stopping.started().await;
    let mut waiting = Vec::new();
    for vm in ["a", "b", "c"] {
        waiting.push(daemon.call(RpcMethod::DeleteVm, Some(json!({"id": vm}))));
        // Lets this one get in line before the next.
        tokio::time::sleep(Duration::from_millis(1)).await;
    }
    for method in RpcMethod::KNOWN {
        let own_turn = method_spec(method).unwrap().gated;
        let needs_parameters = matches!(
            method,
            RpcMethod::PipelineDetail
                | RpcMethod::PipelineLog
                | RpcMethod::ForgeProbe
                | RpcMethod::PinImage
                | RpcMethod::TaskDetail
                | RpcMethod::TaskPreview
                | RpcMethod::TaskLog
                | RpcMethod::TaskRun
                | RpcMethod::TaskCancel
                | RpcMethod::TaskAnalyze
                | RpcMethod::WorkflowRead
                | RpcMethod::VideoProjects
                | RpcMethod::VideoCreate
                | RpcMethod::VideoMusicSearch
                | RpcMethod::VideoMusicAdd
                | RpcMethod::LibraryImage
                | RpcMethod::LibraryDelete
                | RpcMethod::LibrarySavePlan
                | RpcMethod::LibraryUsePlan
                | RpcMethod::TaskCheck
                | RpcMethod::TaskCheckReport
                | RpcMethod::JobStart
                | RpcMethod::JobCancel
                | RpcMethod::AlertsTest
                | RpcMethod::BenchReport
        );
        if !own_turn && !needs_parameters {
            assert!(daemon.call(method.clone(), None).await.unwrap().ok, "{method:?}");
        }
    }
    let changes = |events: Vec<String>| -> Vec<String> {
        let mine = |event: &String| event.contains("Stop") || event.contains("DeleteVm");
        events.into_iter().filter(mine).collect()
    };
    assert_eq!(changes(daemon.engine.events()), ["+Stop"]);

    stopping.release();
    assert!(stop.await.unwrap().ok);
    for call in waiting {
        assert!(call.await.unwrap().ok);
    }
    let expected: Vec<String> = [
        "Stop",
        "DeleteVm { id: \"a\" }",
        "DeleteVm { id: \"b\" }",
        "DeleteVm { id: \"c\" }",
    ]
    .iter()
    .flat_map(|call| [format!("+{call}"), format!("-{call}")])
    .collect();
    assert_eq!(changes(daemon.engine.events()), expected);
}

/// `testSlowHandlerGetsOneTimeoutReplyAndNothingAfterClose` and `Tests/Contract/timeout.test.mjs`.
#[tokio::test(start_paused = true)]
async fn a_slow_call_is_answered_with_a_timeout_and_still_finishes() {
    for (method, call) in [
        (RpcMethod::Stop, Call::Stop),
        (RpcMethod::HealingStatus, Call::HealingStatus),
    ] {
        let daemon = Daemon::start();
        let held = daemon.engine.hold(call.clone());
        let start = Instant::now();
        let name = method.as_str();
        let request = format!("{{\"id\":7,\"method\":\"{name}\"}}\n");
        assert_eq!(
            daemon.exchange(request.as_bytes()).await,
            format!("{{\"error\":\"daemon timed out handling {name}\",\"id\":7,\"ok\":false}}\n")
        );
        assert_eq!(start.elapsed(), Duration::from_mins(2));
        assert_eq!(daemon.engine.events(), [format!("+{call:?}")], "it still runs");

        held.release();
        while lines(&daemon.log).len() < 2 {
            tokio::task::yield_now().await;
        }
        assert_eq!(daemon.engine.events().len(), 2, "it ran to its end");
        assert_eq!(
            lines(&daemon.log),
            [
                format!("{name} did not finish within 120s; answered with a timeout"),
                format!("dropping late {name} response (client already got a timeout)"),
            ]
        );
    }
}

/// A change that hangs keeps the changes behind it waiting, as in Swift, but each client gets its answer.
#[tokio::test(start_paused = true)]
async fn a_change_that_hangs_leaves_everything_else_answering() {
    let daemon = Daemon::start();
    let mut hanging = daemon.engine.hold(Call::ReloadConfig);
    let first = daemon.call(RpcMethod::ReloadConfig, None);
    hanging.started().await;
    let second = daemon.call(RpcMethod::Pause, None);
    assert_eq!(
        shown(&first.await.unwrap()),
        refused("daemon timed out handling reload_config")
    );
    assert_eq!(
        shown(&second.await.unwrap()),
        refused("daemon timed out handling pause")
    );
    assert!(daemon.is_alive().await);
    assert!(daemon.call(RpcMethod::HealingStatus, None).await.unwrap().ok);

    hanging.release();
    daemon.until("-Pause").await;
    assert!(daemon.call(RpcMethod::Resume, None).await.unwrap().ok);
}

#[tokio::test]
async fn a_panic_fails_only_its_own_call() {
    let daemon = Daemon::start();
    for (method, call) in [
        (RpcMethod::Stop, Call::Stop),
        (RpcMethod::HealingStatus, Call::HealingStatus),
    ] {
        daemon.engine.panic(call);
        let broken = daemon.call(method.clone(), None).await.unwrap();
        let name = method.as_str();
        assert_eq!(
            shown(&broken),
            refused(&format!("the daemon failed while handling {name}"))
        );
        let logged = lines(&daemon.log).pop().unwrap();
        assert!(logged.starts_with(&format!("{name} failed: ")), "{logged}");
        assert!(logged.contains("the engine is broken"), "{logged}");
        assert!(daemon.call(method, None).await.unwrap().ok, "the next one works");
    }
}

/// `Tests/Contract` cannot see this one: a client that leaves does not stop what it started.
#[tokio::test]
async fn a_change_finishes_when_its_client_leaves() {
    let daemon = Daemon::start();
    let mut held = daemon.engine.hold(Call::Stop);
    let mut stream = daemon.memory.open().await;
    stream.write_all(b"{\"id\":1,\"method\":\"stop\"}\n").await.unwrap();
    held.started().await;
    drop(stream);
    held.release();
    daemon.until("-Stop").await;
    while lines(&daemon.log).is_empty() {
        tokio::task::yield_now().await;
    }
    assert!(lines(&daemon.log)[0].starts_with("could not write response: "));
}

#[tokio::test(start_paused = true)]
async fn a_full_line_of_changes_and_too_many_running_calls_are_refused() {
    const BUSY: &str = "the daemon is busy: too many calls have not finished";
    let limits = Limits {
        waiting_changes: 1,
        running_calls: 1,
        ..Limits::default()
    };
    let daemon = Setup {
        limits,
        ..Setup::default()
    }
    .start();
    let mut stopping = daemon.engine.hold(Call::Stop);
    let running = daemon.call(RpcMethod::Stop, None);
    stopping.started().await;
    let waiting = daemon.call(RpcMethod::Pause, None);
    tokio::time::sleep(Duration::from_millis(1)).await;
    let too_many = daemon.call(RpcMethod::Resume, None).await.unwrap();
    assert_eq!(shown(&too_many), refused(BUSY));

    let mut reading = daemon.engine.hold(Call::HealingStatus);
    let read = daemon.call(RpcMethod::HealingStatus, None);
    reading.started().await;
    let too_many = daemon.call(RpcMethod::TelemetryStatus, None).await.unwrap();
    assert_eq!(shown(&too_many), refused(BUSY));
    assert!(daemon.is_alive().await, "a ping never waits for the engine");

    // A client that gave up does not make room; the end of its call does.
    assert!(!read.await.unwrap().ok);
    assert!(!daemon.call(RpcMethod::TelemetryStatus, None).await.unwrap().ok);
    reading.release();
    stopping.release();
    daemon.until("-Pause").await;
    assert!(!running.await.unwrap().ok);
    assert!(!waiting.await.unwrap().ok);
    assert!(daemon.call(RpcMethod::TelemetryStatus, None).await.unwrap().ok);
    assert!(daemon.call(RpcMethod::Resume, None).await.unwrap().ok);
    assert_eq!(
        lines(&daemon.log)[0],
        "refused resume: too many calls have not finished"
    );
}
