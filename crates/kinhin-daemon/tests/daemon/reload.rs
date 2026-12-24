//! `reload_config`: `DaemonReloadTests` and `EngineHandOverTests`.

use kinhin_daemon::Error;
use kinhin_schema::rpc::RpcMethod;

use crate::world::{CONFIG, Running, World};

async fn reload(daemon: &Running) -> Result<(), String> {
    match daemon.client.command(RpcMethod::ReloadConfig, None).await {
        Ok(_) => Ok(()),
        Err(Error::Rejected(why)) => Err(why),
        Err(error) => panic!("{error}"),
    }
}

async fn tell(daemon: &Running, method: RpcMethod) {
    daemon.client.command(method, None).await.unwrap();
}

#[tokio::test]
async fn the_new_engine_goes_on_as_the_old_one_was() {
    let world = World::new();
    let daemon = world.start().await;
    let changed = |interval: u32| format!("{CONFIG}poll_interval: {interval}\n");
    let cases: [(&[RpcMethod], _, _); 4] = [
        (&[], (true, false, false), "running: true, paused: false"),
        (&[RpcMethod::Pause], (true, true, false), "running: true, paused: true"),
        (
            &[RpcMethod::Resume, RpcMethod::Drain],
            (true, false, true),
            "running: true, paused: false",
        ),
        (
            &[RpcMethod::Stop],
            (false, false, false),
            "running: false, paused: false",
        ),
    ];
    for ((methods, expected, logged), interval) in cases.into_iter().zip(30..) {
        for method in methods {
            tell(&daemon, method.clone()).await;
        }
        world.configure(&changed(interval));
        reload(&daemon).await.unwrap();
        let status = daemon.status().await;
        assert_eq!((status.running, status.paused, status.draining.unwrap()), expected);
        assert_eq!(status.poll_interval, Some(i64::from(interval)));
        let newest = daemon.log.recent(1)[0].message.clone();
        let logs = format!("config change required a restart — engine rebuilt ({logged})");
        assert!(newest == logs || daemon.logged(&logs), "{newest}");
    }
    daemon.end().await.unwrap();
}

#[tokio::test]
async fn an_edit_that_changes_nothing_for_the_engine_leaves_it_alone() {
    let world = World::new();
    let daemon = world.start().await;
    world.configure(&format!("# a comment\n{CONFIG}autostart: false\n"));
    reload(&daemon).await.unwrap();
    assert!(!daemon.logged("engine rebuilt"));
    // The next edit is compared with this one.
    reload(&daemon).await.unwrap();
    assert!(daemon.status().await.running);
    daemon.end().await.unwrap();
}

/// `DaemonReloadTests.testABrokenConfigKeepsTheRunningFleet`
#[tokio::test]
async fn a_wrong_config_changes_nothing() {
    let world = World::new();
    let daemon = world.start().await;
    world.configure("accounts: [");
    assert!(
        reload(&daemon)
            .await
            .unwrap_err()
            .starts_with("reload failed: config: ")
    );
    world.configure(&format!("{CONFIG}warm_pool: 1\n"));
    assert!(reload(&daemon).await.unwrap_err().contains("warm_pool"));
    assert!(daemon.status().await.running);
    daemon.end().await.unwrap();
}

/// `EngineHandOverTests.testARejectedReplacementLeavesTheOldEngineRunning`
#[tokio::test]
async fn an_engine_that_reaches_no_forge_does_not_take_over() {
    let world = World::new();
    let daemon = world.start().await;
    // First before the old engine lets go, then, after a check that went well, when the new one starts.
    for (interval, answers_first) in [(30, false), (31, true)] {
        world.configure(&format!("{CONFIG}poll_interval: {interval}\n"));
        if answers_first {
            world.accept_once();
        }
        world.refuse("the token was refused");
        let why = reload(&daemon).await.unwrap_err();
        assert!(
            why.starts_with("restart failed: ") && why.contains("the token was refused"),
            "{why}"
        );
        assert!(daemon.logged("keeping the previous engine"));
        let status = daemon.status().await;
        assert!(status.running, "{status:?}");
        assert_ne!(status.poll_interval, Some(interval));
    }
    daemon.end().await.unwrap();
}
