//! `reload_config`: `DaemonReloadTests` and `EngineHandOverTests`.

use std::sync::atomic::Ordering;

use kinhin_daemon::Error;
use kinhin_domain::Runtime;
use kinhin_schema::rpc::{FleetStatus, RpcMethod, VmPhase};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;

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

/// Not in Swift, whose status stays silent. The fleet would be gone after the next start.
#[tokio::test]
async fn the_status_says_that_the_file_is_not_in_use() {
    let world = World::new();
    let daemon = world.start().await;
    let problem = async || {
        let status = daemon.status().await;
        assert!(status.running);
        let alerts = status.alerts.unwrap_or_default();
        let messages = alerts.into_iter().map(|alert| {
            assert_eq!(alert.source, "config");
            alert.message
        });
        let messages: Vec<_> = messages.collect();
        assert_eq!(status.last_error.as_ref(), messages.last());
        messages
    };
    let assert_problem = async |part: &str| {
        let messages = problem().await;
        assert_eq!(messages.len(), 1, "{messages:?}");
        assert!(messages[0].starts_with("config.yaml is not in use: "), "{messages:?}");
        assert!(messages[0].contains(part), "{part}: {messages:?}");
    };
    assert_eq!(problem().await, <[&str; 0]>::default());
    // Without that anybody asked to load it.
    world.configure("accounts: [");
    assert_problem("not valid YAML").await;
    assert_problem("not valid YAML").await;
    world.configure("accounts: []\ndocker: {image: runner}\n");
    assert_problem("no forge ready").await;
    world.configure(&format!("{CONFIG}warm_pool: 1\n"));
    assert_problem("warm_pool").await;
    std::fs::remove_file(world.file("config.yaml")).unwrap();
    assert_problem("config not found").await;
    // One that is good only waits to be loaded.
    world.configure(&format!("{CONFIG}poll_interval: 30\n"));
    assert_eq!(problem().await, <[&str; 0]>::default());
    assert_eq!(daemon.status().await.config_changed, Some(true));

    // The file is good, but the forge refuses its account. Only the reload can know that.
    world.refuse("the token was refused");
    reload(&daemon).await.unwrap_err();
    assert_problem("restart failed: ").await;
    assert_problem("the token was refused").await;
    assert_eq!(daemon.status().await.config_changed, Some(true));
    reload(&daemon).await.unwrap();
    assert_eq!(problem().await, <[&str; 0]>::default());
    assert_eq!(daemon.status().await.config_changed, Some(false));

    // A status is there also when nobody can look at the file.
    world.configure(&format!("{CONFIG}poll_interval: 31\n"));
    world.outside.panics.store(true, Ordering::SeqCst);
    assert_eq!(problem().await, <[&str; 0]>::default());
    world.outside.panics.store(false, Ordering::SeqCst);
    daemon.end().await.unwrap();
}

/// As in Swift, the daemon does not take a file over by itself. A runner goes on when a client asks for it.
#[tokio::test]
async fn a_changed_file_waits_for_the_reload_which_ends_no_runner() {
    let world = World::new();
    world.wait_for_jobs(1);
    let daemon = world.start().await;
    let is_there = |status: &FleetStatus| status.records.iter().any(|record| record.phase == VmPhase::Ready);
    let status = daemon.until_status("a runner", is_there).await;
    assert_eq!(status.config_changed, Some(false));
    let instances = async || world.outside.runtime.existing_instance_ids().await.unwrap();
    let before = instances().await;
    world.configure(&format!("{CONFIG}poll_interval: 30\n"));
    let status = daemon.status().await;
    assert_eq!((status.config_changed, status.poll_interval), (Some(true), Some(20)));
    reload(&daemon).await.unwrap();
    let status = daemon.status().await;
    assert_eq!((status.config_changed, status.poll_interval), (Some(false), Some(30)));
    assert_eq!(instances().await, before);
    assert_eq!(world.outside.runtime.control().count(RuntimeOperation::Teardown), 0);
    daemon.end().await.unwrap();
}

/// A reload never ends a job: the new engine would remove the instances of an account that it does not know.
#[tokio::test]
async fn a_config_that_would_end_a_runner_is_refused() {
    let mut world = World::new();
    world
        .environment
        .push(("KINHIN_TOKEN_OTHER", "a-stored-token".to_owned()));
    world.wait_for_jobs(1);
    let daemon = world.start().await;
    let is_there = |status: &FleetStatus| status.records.iter().any(|record| record.phase == VmPhase::Ready);
    daemon.until_status("a runner", is_there).await;
    let teardowns = || world.outside.runtime.control().count(RuntimeOperation::Teardown);
    let changes = [
        ("name: gitea,", "name: other,"),
        ("scope: acme/api", "scope: acme/web"),
        ("https://git.example.com", "https://git.example.org"),
    ];
    for (from, to) in changes {
        assert!(CONFIG.contains(from), "{from}");
        world.configure(&CONFIG.replace(from, to));
        let why = reload(&daemon).await.unwrap_err();
        assert!(
            why.starts_with("not reloaded: ") && why.contains("gitea (1 instance)"),
            "{why}"
        );
        let status = daemon.status().await;
        assert!(status.running && is_there(&status), "{status:?}");
        assert_eq!((status.config_changed, teardowns()), (Some(true), 0));
    }
    daemon.end().await.unwrap();

    // Nor while the fleet waits to try its start again: the runner of the last daemon is still there.
    world.configure(CONFIG);
    world.refuse("the forge is down");
    let daemon = world.start().await;
    assert!(daemon.status().await.start_retry_at.is_some());
    world.configure(&CONFIG.replace("name: gitea,", "name: other,"));
    let why = reload(&daemon).await.unwrap_err();
    assert!(why.contains("gitea (1 instance)"), "{why}");
    assert_eq!(teardowns(), 0);
    daemon.end().await.unwrap();

    // Nor when nobody knows yet whose job is in it, because its record is lost.
    std::fs::remove_file(world.paths().state().join("fleet.json")).unwrap();
    world.configure(CONFIG);
    let forge = world.outside.forge.control();
    forge.fail_always(ForgeOperation::Runners, || FakeError::new("the forge is down").into());
    let daemon = world.start().await;
    let is_unknown = |status: &FleetStatus| status.records.iter().any(|record| record.platform.is_none());
    daemon.until_status("an instance without a record", is_unknown).await;
    world.configure(&CONFIG.replace("name: gitea,", "name: other,"));
    let why = reload(&daemon).await.unwrap_err();
    assert!(why.contains("account not known yet (1 instance)"), "{why}");
    assert_eq!(teardowns(), 0);
    // Who stops the fleet gives its instances up.
    tell(&daemon, RpcMethod::Stop).await;
    reload(&daemon).await.unwrap();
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
