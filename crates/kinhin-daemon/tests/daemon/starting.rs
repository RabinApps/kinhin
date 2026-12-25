//! How a daemon starts: `DaemonRestartTests`, `DaemonHandlerTests` and `docs/plans/rust-flutter/06-fleet-engine.md`.

use std::fs;
use std::io::ErrorKind;
use std::sync::Arc;
use std::sync::atomic::Ordering;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use kinhin_daemon::{DaemonLock, Error, lock_path};
use kinhin_schema::SecretText;
use kinhin_schema::rpc::{AccountTokenReplaceRequest, RpcMethod};
use kinhin_testkit::os::Call;
use serde_json::json;

use crate::world::{CONFIG, FarFuture, World};

/// Seconds since 2001, as Swift writes dates.
fn reference_seconds() -> f64 {
    SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_secs_f64() - 978_307_200.0
}

fn handoff(paused: bool, stopped: bool, age: f64) -> String {
    json!({"paused": paused, "stopped": stopped, "writtenAt": reference_seconds() - age}).to_string()
}

#[tokio::test]
async fn it_starts_the_fleet_and_answers() {
    let world = World::new();
    let daemon = world.start().await;
    let ping = daemon.client.ping().await.unwrap();
    assert_eq!(ping.version.as_deref(), Some("1.2.3"));
    let status = daemon.status().await;
    assert!(status.running && !status.paused);
    assert_eq!(status.runtime.as_deref(), Some("docker"));
    assert!(daemon.logged("starting engine for gitea"));
    daemon.end().await.unwrap();
    let file = world.log_file();
    assert!(
        file.contains("serving RPC on ") && file.contains("asked to end"),
        "{file}"
    );
}

/// `DaemonRestartTests.testAStartingDaemonFollowsTheHandoffThenAutostartOrTheRunStamp`
#[tokio::test]
async fn the_handoff_then_autostart_or_the_run_stamp_decide_whether_the_fleet_starts() {
    let off = "the fleet was stopped before the restart";
    let waits = "autostart is off";
    let cases = [
        // A handoff, `autostart`, the boot in the run stamp; then running, paused, and what the log says.
        (None, true, None, true, false, "starting engine"),
        (None, false, None, false, false, waits),
        (None, false, Some("this boot"), true, false, "starting engine"),
        (None, false, Some("another boot"), false, false, waits),
        (
            Some(handoff(false, true, 5.0)),
            true,
            Some("this boot"),
            false,
            false,
            off,
        ),
        (
            Some(handoff(false, false, 5.0)),
            false,
            None,
            true,
            false,
            "starting engine",
        ),
        (
            Some(handoff(true, false, 5.0)),
            true,
            None,
            true,
            true,
            "starting engine",
        ),
        // The restart that this one was for never happened.
        (
            Some(handoff(true, true, 301.0)),
            true,
            None,
            true,
            false,
            "starting engine",
        ),
        (
            Some("{}".to_owned()),
            true,
            None,
            true,
            false,
            "ignoring an unreadable restart handoff",
        ),
    ];
    for (handoff, autostart, stamp, running, paused, logged) in cases {
        let case = format!("{handoff:?} {autostart} {stamp:?}");
        let world = World::new();
        world.configure(&format!("{CONFIG}autostart: {autostart}\n"));
        if let Some(handoff) = &handoff {
            world.write("restart-handoff.json", handoff);
        }
        if let Some(stamp) = stamp {
            world.write("fleet-running", stamp);
        }
        let daemon = world.start().await;
        let status = daemon.status().await;
        assert_eq!((status.running, status.paused), (running, paused), "{case}");
        assert!(daemon.logged(logged), "{case}");
        assert!(!world.file("restart-handoff.json").exists(), "{case}");
        daemon.end().await.unwrap();
    }
}

#[tokio::test]
async fn a_handoff_that_cannot_be_read_or_removed_is_in_the_log() {
    let world = World::new();
    fs::create_dir(world.file("restart-handoff.json")).unwrap();
    let daemon = world.start().await;
    assert!(daemon.logged("ignoring an unreadable restart handoff: "));
    assert!(daemon.logged("could not remove the restart handoff: "));
    daemon.end().await.unwrap();
}

/// `DaemonLockTests`, and the contract's "a second daemon refuses to start".
#[tokio::test]
async fn a_second_daemon_is_refused() {
    let world = World::new();
    let first = world.start().await;
    let second = world.launch();
    let log = second.log.clone();
    assert!(matches!(second.ended().await, Err(Error::AlreadyRunning)));
    let refusal = "not starting: a daemon is already running";
    assert!(log.recent(9).iter().any(|entry| entry.message == refusal));
    assert!(first.status().await.running);

    // One from before there was a lock.
    let mut other = World::new();
    other.door = world.door.clone();
    assert!(matches!(other.launch().ended().await, Err(Error::AlreadyServing(_))));
    first.end().await.unwrap();
}

#[tokio::test]
async fn a_daemon_that_cannot_serve_lets_go_of_the_fleet() {
    let world = World::new();
    world.door.is_blocked.store(true, Ordering::SeqCst);
    let daemon = world.launch();
    let log = daemon.log.clone();
    assert!(matches!(daemon.ended().await, Err(Error::SocketPathTooLong)));
    let messages: Vec<_> = log.recent(50).iter().map(|entry| entry.message.clone()).collect();
    assert!(messages.contains(&"not serving: socket path too long".to_owned()));
    assert!(messages.contains(&"detaching from the fleet".to_owned()));
    // The lock is free again.
    DaemonLock::acquire(&*world.os, &lock_path(&world.paths())).unwrap();
}

#[tokio::test]
async fn a_forge_that_refuses_is_in_the_status() {
    let world = World::new();
    world.refuse("the token was refused");
    let daemon = world.start().await;
    let status = daemon.status().await;
    assert!(!status.running);
    assert!(status.last_error.unwrap().contains("the token was refused"));
    assert!(daemon.logged("engine did not start: "));

    // Swift answers yes to a start that came to nothing.
    world.refuse("refused again");
    let start = async || daemon.client.command(RpcMethod::Start, None).await;
    let why = start().await.unwrap_err().to_string();
    assert!(why.contains("the fleet did not start: "), "{why}");
    assert!(
        why.contains("refused again") && why.contains("tries again by itself"),
        "{why}"
    );
    let status = daemon.status().await;
    assert!(status.last_error.unwrap().contains("refused again"));
    // Within half a minute, the first pause.
    let wait = status
        .start_retry_at
        .unwrap()
        .timestamp()
        .seconds_since(SystemTime::now().into());
    assert!(wait > 0.0 && wait <= 30.0, "{wait}");
    start().await.unwrap();
    let status = daemon.status().await;
    assert!(status.running);
    assert_eq!(status.start_retry_at, None);
    daemon.end().await.unwrap();
}

/// Swift gives up after the first attempt, and the machine that started before its forge never runs a job.
#[tokio::test]
async fn a_fleet_whose_forge_comes_back_starts_by_itself() {
    let mut world = World::new();
    world.retry = Duration::from_millis(5);
    for _ in 0..4 {
        world.refuse("Gitea did not answer");
    }
    let daemon = world.start().await;
    daemon.until_status("the fleet runs", |status| status.running).await;
    assert!(daemon.logged("the fleet did not start; trying again in "));
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_fleet_that_is_stopped_is_not_started_again() {
    let world = World::new();
    world.refuse("the token was refused");
    let daemon = world.start().await;
    assert!(daemon.status().await.start_retry_at.is_some());
    daemon.client.command(RpcMethod::Stop, None).await.unwrap();
    let status = daemon.status().await;
    assert_eq!((status.running, status.start_retry_at), (false, None));
    daemon.end().await.unwrap();
}

/// The attempts with the old config end, and the new one is tried at once.
#[tokio::test]
async fn a_changed_config_is_tried_at_once_by_a_fleet_that_waits() {
    let world = World::new();
    world.refuse("the token was refused");
    let daemon = world.start().await;
    // Also one that asks nothing else of the engine.
    for (config, refusals) in [
        ("poll_interval: 31\n", 1),
        ("poll_interval: 32\n", 1),
        ("poll_interval: 32\ntelemetry: {enabled: false}\n", 0),
    ] {
        world.configure(&format!("{CONFIG}{config}"));
        for _ in 0..refusals {
            world.refuse("refused again");
        }
        daemon.client.command(RpcMethod::ReloadConfig, None).await.unwrap();
        let status = daemon.status().await;
        if refusals > 0 {
            assert!(!status.running && status.start_retry_at.is_some(), "{status:?}");
            assert!(status.last_error.unwrap().contains("refused again"));
        }
    }
    daemon.until_status("the fleet runs", |status| status.running).await;
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn a_new_token_starts_a_fleet_that_waits_for_it() {
    let world = World::new();
    world.refuse("the token was refused");
    let daemon = world.start().await;
    let token = AccountTokenReplaceRequest {
        account: "gitea".to_owned(),
        token: SecretText::new("a-new-token".to_owned()),
    };
    daemon
        .client
        .command_with(RpcMethod::ReplaceAccountToken, &token)
        .await
        .unwrap();
    daemon.until_status("the fleet runs", |status| status.running).await;
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn what_is_wrong_with_the_folders_is_in_the_log() {
    let world = World::new();
    world.os.fail(Call::SetMode, 1, ErrorKind::PermissionDenied);
    let daemon = world.start().await;
    assert!(daemon.logged("securing "));
    daemon.end().await.unwrap();
}

/// The support folder from before kinhin had its name. Windows had no such version, so this is Linux's layout everywhere.
#[tokio::test]
async fn the_folder_of_an_old_version_is_moved() {
    use kinhin_core::paths::{Paths, Platform, Surroundings};
    use kinhin_daemon::Daemon;

    use crate::world::Door;

    for is_broken in [false, true] {
        let world = World::new();
        let surroundings = Surroundings {
            home: world.folder.path().join("home"),
            ..Surroundings::default()
        };
        let paths = Paths::new(Platform::Linux, &surroundings);
        let legacy = paths.legacy_support().unwrap();
        fs::create_dir_all(legacy.parent().unwrap()).unwrap();
        fs::rename(world.paths().support(), legacy).unwrap();
        if is_broken {
            world.os.fail(Call::Rename, 1, ErrorKind::PermissionDenied);
        }
        let (mut workshop, writer) = world.workshop();
        workshop.paths = paths;
        let log = workshop.log.clone();
        let daemon = Daemon {
            workshop,
            writer,
            doorway: Arc::new(Door(world.door.clone())),
            version: "1.2.3".to_owned(),
        };
        daemon.run(async {}).await.unwrap();
        let text = if is_broken {
            "could not move the support directory of an older version: "
        } else {
            "moved the support directory of an older version to its new name"
        };
        assert!(
            log.recent(50).iter().any(|entry| entry.message.starts_with(text)),
            "{text}"
        );
    }
}

#[tokio::test]
async fn a_machine_with_an_impossible_date_gets_no_fleet() {
    let mut world = World::new();
    world.clock = Arc::new(FarFuture);
    let daemon = world.start().await;
    assert!(daemon.logged("no fleet yet: the clock of this machine is wrong: "));
    let refused = daemon.client.status(false).await.unwrap_err();
    assert!(matches!(refused, Error::Rejected(_)), "{refused}");
    daemon.end().await.unwrap();
}
