//! What the transcripts leave out: servers that misbehave, and an engine that starts, stops and pauses.

use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::{ForgeListener as _, ResourceUsage, RuntimeId};
use kinhin_forges::relay::{Disk, RelayError};
use serde_json::{Value, json};
use tokio_tungstenite::tungstenite::Message;

use crate::relay::{Machine, Options, Relay, Say, Welcome, mac};

fn run(route: &str) -> Value {
    json!({"type": "run", "routeId": route, "poolId": "tart", "jitConfig": format!("jit-{route}-0123456789abcdef")})
}

async fn connected(options: Options) -> (Relay, Machine) {
    let relay = Relay::start().await;
    let machine = Machine::new(&relay, options);
    machine.listener.start().await;
    machine.until(|snapshot| snapshot.is_connected).await;
    (relay, machine)
}

#[tokio::test]
async fn a_server_that_opens_no_socket_is_tried_again() {
    let relay = Relay::start().await;
    for answer in [
        "HTTP/1.1 503 Service Unavailable\r\ncontent-length: 0\r\n\r\n",
        "HTTP/1.1 101 Switching Protocols\r\nconnection: upgrade\r\nupgrade: websocket\r\n\r\n",
        "",
    ] {
        relay.welcome(Welcome::Raw(answer.to_owned()));
    }
    let machine = Machine::new(&relay, Options::default());
    machine.listener.start().await;
    let snapshot = machine.until(|snapshot| snapshot.is_connected).await;
    assert_eq!(snapshot.problem, None);
    assert_eq!(machine.rig.pauses(), [750, 1500, 3000].map(Duration::from_millis));
    assert!(machine.has_logged("disconnected (Kinhin Relay did not answer: HTTP 503); retrying in 0.8 s"));
    assert!(machine.has_logged("the server did not open a WebSocket"));
    machine.listener.stop().await;
}

#[tokio::test]
async fn a_refused_token_is_not_tried_again() {
    let relay = Relay::start().await;
    relay.refuse("tok-1");
    let machine = Machine::new(&relay, Options::default());
    machine.listener.start().await;
    let snapshot = machine.until(|snapshot| snapshot.problem.is_some()).await;
    assert_eq!(snapshot.problem, Some(RelayError::Revoked));
    assert_eq!(relay.tokens().len(), 1);
    assert!(
        machine.has_logged("error relay: account 'relay': Kinhin Relay no longer accepts"),
        "{:?}",
        machine.rig.log()
    );
}

#[tokio::test]
async fn a_fleet_without_pools_connects_when_it_has_one() {
    let relay = Relay::start().await;
    let options = Options {
        facts: mac(&[]),
        ..Options::default()
    };
    let machine = Machine::new(&relay, options);
    machine.listener.start().await;
    machine
        .until(|snapshot| snapshot.problem == Some(RelayError::NoPools))
        .await;
    assert_eq!(relay.tokens().len(), 0);
    *machine.facts.lock().unwrap() = mac(&[(RuntimeId::Docker, 1)]);
    let snapshot = machine.until(|snapshot| snapshot.is_connected).await;
    assert_eq!(snapshot.problem, None);
    machine.listener.stop().await;
}

#[tokio::test]
async fn the_reasons_of_a_server_that_closes_for_good_are_kept() {
    let refusal = |code: &str| {
        let error = json!({"_tag": "ProtocolError", "code": code, "message": "Too old."});
        json!({"_tag": "Exit", "requestId": "0", "exit": {"_tag": "Failure", "cause": [{"_tag": "Fail", "error": error}]}})
    };
    for (said, code, reason, expected) in [
        (
            Some(refusal("upgrade_required")),
            1008,
            "",
            "needs kinhin a newer version or later; this is 0.2.0",
        ),
        (Some(refusal("invalid_message")), 1008, "x", "connection: Too old."),
        (None, 1008, "bad frame", "connection: bad frame"),
        (None, 1008, "", "connection: protocol error"),
        (None, 4003, "", "needs kinhin a newer version or later"),
    ] {
        let (relay, machine) = connected(Options::default()).await;
        if let Some(said) = said {
            relay.send(&said);
        }
        relay.close(code, reason).await;
        let snapshot = machine.until(|snapshot| snapshot.problem.is_some()).await;
        let problem = snapshot.problem.unwrap().to_string();
        assert!(problem.contains(expected), "{problem}");
        assert!(!snapshot.is_connected);
    }
}

#[tokio::test]
async fn a_listener_that_gave_up_forgets_what_waits_and_can_start_again() {
    let (mut relay, machine) = connected(Options::default()).await;
    relay.stream(&json!([run("r1")]));
    relay.hear_next("Ack").await;
    assert_eq!(
        (machine.listener.snapshot().queued, *machine.wakes.lock().unwrap()),
        (1, 1)
    );
    relay.close(4002, "").await;
    let snapshot = machine
        .until(|snapshot| snapshot.problem == Some(RelayError::Replaced))
        .await;
    assert_eq!(snapshot.queued, 0);
    assert!(machine.listener.claim("vm-1", None).is_none());
    // The task can be on its last line still.
    while relay.tokens().len() < 2 {
        machine.listener.start().await;
        tokio::time::sleep(Duration::from_millis(5)).await;
    }
    machine
        .until(|snapshot| snapshot.is_connected && snapshot.problem.is_none())
        .await;
    machine.listener.stop().await;
}

#[tokio::test]
async fn what_the_server_says_wrong_does_not_end_the_connection() {
    let (mut relay, machine) = connected(Options::default()).await;
    relay.say(Say::Message(Message::text("not json")));
    relay.say(Say::Message(Message::Ping(Vec::new().into())));
    let binary =
        json!({"_tag": "Chunk", "requestId": "0", "values": [{"type": "paused"}, {"type": "paused", "paused": true}]});
    relay.say(Say::Message(Message::binary(binary.to_string())));
    for frame in [
        json!({"_tag": "Defect"}),
        json!({"_tag": "Chunk", "requestId": "7", "values": [run("other")]}),
        json!({"_tag": "Exit", "requestId": "0", "exit": {"_tag": "Success"}}),
        json!({"_tag": "Exit", "requestId": "1", "exit": {"_tag": "Success"}}),
    ] {
        relay.send(&frame);
    }
    relay.stream(&json!([{"type": "paused", "paused": false}, {"type": "news"}]));
    relay.hear_next("Ack").await;
    relay.hear_next("Ack").await;
    let snapshot = machine.listener.snapshot();
    assert_eq!(
        (snapshot.is_connected, snapshot.is_paused, snapshot.queued),
        (true, false, 0)
    );
    for text in [
        "a message that is not of the protocol",
        "skipped 1 of the server's items",
        "a 'Defect' message",
        "the server ended the job stream",
        "a 'news' item",
        "paused: no new jobs",
        "resumed",
    ] {
        assert!(machine.has_logged(text), "{text}: {:#?}", machine.rig.log());
    }
    machine.listener.stop().await;
}

#[tokio::test]
async fn a_connection_that_breaks_is_opened_again() {
    for goodbye in [
        Say::Cut,
        Say::Message(Message::Close(None)),
        Say::Message(Message::text("x".repeat((4 << 20) + 1))),
    ] {
        let (relay, machine) = connected(Options::default()).await;
        relay.say(goodbye);
        relay.ended().await;
        machine
            .until(|snapshot| relay.tokens().len() == 2 && snapshot.is_connected)
            .await;
        machine.listener.stop().await;
    }
}

#[tokio::test]
async fn a_server_that_falls_silent_is_left() {
    let options = Options {
        beat: Duration::from_millis(30),
        ..Options::default()
    };
    let (relay, machine) = connected(options).await;
    machine.until(|_| relay.tokens().len() > 1).await;
    assert!(machine.has_logged("disconnected (the server fell silent)"));
    machine.listener.stop().await;
}

#[tokio::test]
async fn what_a_server_did_not_take_goes_to_the_next_connection() {
    let relay = Relay::start().await;
    relay.welcome(Welcome::Deaf);
    let options = Options {
        beat: Duration::from_millis(200),
        ..Options::default()
    };
    let machine = Machine::new(&relay, options);
    let mut relay = relay;
    machine.listener.start().await;
    machine.until(|snapshot| snapshot.is_connected).await;
    relay.stream(&json!([run("r1")]));
    machine.until(|snapshot| snapshot.queued == 1).await;
    let first = machine.listener.claim("vm-1", None).unwrap();
    // More than the buffers of the two sockets hold, in several statuses: Windows can take a single one of any size, and
    // what follows it. Each has another version, because a status names only a new one.
    for version in ["w", "x", "y", "z"] {
        machine.facts.lock().unwrap().runner_version = version.repeat(16 << 20);
        machine.listener.beat();
    }
    machine.facts.lock().unwrap().runner_version = "2.330.0".to_owned();
    machine.listener.runner_ended(
        "vm-1",
        false,
        Some(format!("{}{}", first.jit_config.expose(), "é".repeat(5000))),
    );
    let update = relay.hear_next("JobUpdate").await;
    assert_eq!(
        (&update["payload"]["state"], &update["payload"]["routeId"]),
        (&json!("declined"), &json!("r1"))
    );
    assert_eq!(update["payload"]["message"], format!("[REDACTED]{}", "é".repeat(1990)));
    assert_eq!(relay.tokens().len(), 2);
    assert!(machine.has_logged("the server stopped reading"));
    machine.listener.stop().await;
}

#[tokio::test]
async fn a_token_that_cannot_be_saved_is_not_used() {
    let options = Options {
        save_token: Some(Arc::new(|_| panic!("no store"))),
        ..Options::default()
    };
    let (mut relay, machine) = connected(options).await;
    relay.stream(&json!([{"type": "token", "token": "new-0123456789abcdef"}]));
    relay.hear_next("Ack").await;
    assert!(machine.has_logged("could not save the machine's new token"));
    assert!(machine.rig.services.redactor.finds_known("new-0123456789abcdef"));
    relay.close(4000, "timeout").await;
    machine.until(|_| relay.tokens().len() == 2).await;
    assert_eq!(relay.tokens(), ["tok-1", "tok-1"]);
    machine.listener.stop().await;
}

#[tokio::test]
async fn a_status_names_the_runner_again_only_when_it_changed() {
    let mut facts = mac(&[(RuntimeId::Tart, 3)]);
    facts.disk = Some(Disk {
        free_mb: 5,
        total_mb: 9,
    });
    let options = Options {
        facts,
        ..Options::default()
    };
    let (mut relay, machine) = connected(options).await;
    let status = relay.hear_next("Status").await;
    assert_eq!(status["payload"]["disk"], json!({"freeMb": 5, "totalMb": 9}));
    assert_eq!(status["payload"].get("runnerVersion"), None);
    machine.facts.lock().unwrap().runner_version = "2.331.0".to_owned();
    machine.listener.beat();
    machine.listener.beat();
    assert_eq!(relay.hear_next("Status").await["payload"]["runnerVersion"], "2.331.0");
    assert_eq!(relay.hear_next("Status").await["payload"].get("runnerVersion"), None);
    machine.listener.stop().await;
}

#[tokio::test]
async fn runs_beyond_the_slots_and_calls_for_unknown_runners_change_nothing() {
    let options = Options {
        facts: mac(&[(RuntimeId::Tart, 2)]),
        ..Options::default()
    };
    let (mut relay, machine) = connected(options).await;
    relay.stream(&json!([run("r1"), run("r2"), run("r3")]));
    let declined = relay.hear_next("JobUpdate").await;
    assert_eq!(declined["payload"]["message"], "The pool is already running 2 jobs.");
    relay.hear_next("Ack").await;
    let listener = &machine.listener;
    let first = listener.claim("vm-1", None).unwrap();
    assert_eq!(listener.claim("vm-1", None), Some(first.clone()));
    assert!(machine.rig.services.redactor.finds_known(first.jit_config.expose()));
    // Relay sends it again after a reconnect.
    relay.stream(&json!([run("r1")]));
    relay.hear_next("Ack").await;
    assert_eq!((listener.snapshot().queued, listener.snapshot().running), (1, 1));
    listener.runner_started("vm-1", 4, 8192);
    listener.runner_started("vm-1", 4, 8192);
    listener.runner_started("nobody", 4, 8192);
    listener.record_usage("nobody", &ResourceUsage::default());
    listener.runner_ended("nobody", true, None);
    listener.runner_ended("vm-1", true, None);
    let states = [relay.hear_next("JobUpdate").await, relay.hear_next("JobUpdate").await];
    assert_eq!(
        states.map(|update| update["payload"]["state"].clone()),
        ["started", "finished"]
    );
    listener.stop().await;
    assert!(!relay.rest().iter().any(|frame| frame["tag"] == "JobUpdate"));
}

#[tokio::test]
async fn only_the_last_ended_jobs_are_remembered() {
    let (mut relay, machine) = connected(Options::default()).await;
    let ended = |number: i64| json!({"type": "job_finished", "routeId": "r", "jobId": number, "conclusion": "success"});
    relay.stream(&(0..60).map(ended).collect());
    relay.hear_next("Ack").await;
    let finished = machine.listener.snapshot().finished;
    assert_eq!((finished.len(), finished[0].job_id), (50, Some(10)));
    machine.listener.stop().await;
}

#[tokio::test]
async fn a_listener_that_stops_says_what_is_left_to_say() {
    let (mut relay, machine) = connected(Options::default()).await;
    machine.listener.start().await;
    relay.stream(&json!([run("r1")]));
    relay.hear_next("Ack").await;
    machine.listener.set_draining(true);
    machine.listener.stop().await;
    let update = relay.hear_next("JobUpdate").await;
    assert_eq!(
        update["payload"]["message"],
        "This Mac is quitting once its running jobs end."
    );
    relay.ended().await;
    assert_eq!(relay.tokens().len(), 1);
    assert!(!machine.listener.snapshot().is_connected);
    // There is nothing to stop any more, and to say nothing without a connection is no mistake.
    machine.listener.stop().await;
    machine.listener.set_draining(false);
    machine.listener.beat();
}

#[tokio::test]
async fn a_listener_that_breaks_is_logged() {
    let (relay, machine) = connected(Options::default()).await;
    let facts = Arc::clone(&machine.facts);
    let poisoned = std::thread::spawn(move || {
        let _facts = facts.lock().unwrap();
        panic!("poisons the facts");
    });
    poisoned.join().unwrap_err();
    relay.stream(&json!([run("r1")]));
    relay.ended().await;
    machine.listener.stop().await;
    assert!(
        machine.has_logged("error relay: the listener failed"),
        "{:?}",
        machine.rig.log()
    );
}

#[tokio::test]
async fn a_listener_stops_while_the_server_does_not_answer() {
    for hangs_at_once in [true, false] {
        let relay = Relay::start().await;
        if hangs_at_once {
            relay.hang();
        } else {
            relay.welcome(Welcome::Hang);
        }
        let machine = Machine::new(&relay, Options::default());
        machine.listener.start().await;
        machine.until(|_| relay.hanging() == 1).await;
        let stopped = tokio::time::timeout(Duration::from_secs(5), machine.listener.stop());
        stopped.await.expect("it waits for the server");
        assert!(!machine.listener.snapshot().is_connected);
    }
}
