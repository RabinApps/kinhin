//! `kinhin start` without a daemon: `RunCommands.start`.

use std::sync::atomic::Ordering;
use std::sync::{Arc, Mutex};

use kinhin_core::paths::Platform;
use kinhin_daemon::TerminalError;
use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_testkit::runtime::RuntimeOperation;

use crate::world::{FarFuture, World};

#[tokio::test]
async fn the_fleet_runs_until_it_is_told_to_end_and_takes_its_instances_with_it() {
    let world = World::new();
    world.wait_for_jobs(1);
    let mut provisioned = world.outside.runtime.control().park_next(RuntimeOperation::AwaitReady);
    let said = Mutex::new(Vec::new());
    let ended = async {
        provisioned.reached().await;
        provisioned.release();
    };
    let terminal = world.terminal();
    let run = terminal.run(ended, |text| said.lock().unwrap().push(text.to_owned()));
    Box::pin(run).await.unwrap();
    let said = said.into_inner().unwrap();
    assert_eq!(
        said,
        ["fleet running for gitea: acme/api — Ctrl-C to stop", "\nstopping…"]
    );
    assert_eq!(world.outside.runtime.control().count(RuntimeOperation::Teardown), 1);
    assert!(!world.file("fleet-running").exists());
    assert!(world.log_file().contains("stopping fleet engine"));
}

#[tokio::test]
async fn it_can_end_before_the_fleet_has_started() {
    let world = World::new();
    world.terminal().run(async {}, |_| {}).await.unwrap();
}

#[tokio::test]
async fn why_it_does_not_run_has_the_exit_code_of_swift() {
    let run = async |world: &World| {
        let result = world
            .terminal()
            .run(std::future::pending(), |text| panic!("{text}"))
            .await;
        let error = result.unwrap_err();
        (error.category(), error.to_string())
    };
    let world = World::empty();
    let (category, text) = run(&world).await;
    assert_eq!(category, ErrorCategory::Config);
    assert!(text.contains("config not found"));

    let no_connector = World::new();
    no_connector.outside.has_no_connector.store(true, Ordering::SeqCst);
    let broken = World::new();
    broken.outside.panics.store(true, Ordering::SeqCst);
    let mut undated = World::new();
    undated.clock = Arc::new(FarFuture);
    let mut without_store = World::new();
    without_store.environment.clear();
    without_store.platform = Platform::MacOs;
    let mut without_token = World::new();
    without_token.environment.pop();
    for (world, expected, part) in [
        (no_connector, ErrorCategory::Runtime, "no certificates"),
        (broken, ErrorCategory::Runtime, "the config could not be applied"),
        (undated, ErrorCategory::Runtime, "the clock of this machine is wrong"),
        (without_store, ErrorCategory::Other, "cannot keep tokens"),
        (without_token, ErrorCategory::Auth, "no account has a token"),
    ] {
        let (category, text) = run(&world).await;
        assert_eq!(category, expected, "{text}");
        assert!(text.contains(part), "{text}");
    }

    let world = World::new();
    world.refuse("the token was refused");
    let (category, text) = run(&world).await;
    assert_eq!(category, ErrorCategory::Runtime);
    assert!(
        text.starts_with("the fleet did not start: ") && text.contains("the token was refused"),
        "{text}"
    );

    let world = World::new();
    let daemon = world.start().await;
    let (category, text) = run(&world).await;
    assert_eq!(
        (category, text.as_str()),
        (ErrorCategory::Runtime, "a daemon is already running")
    );
    daemon.end().await.unwrap();
    let error = TerminalError::NotTheOnlyOne(kinhin_daemon::Error::AlreadyRunning);
    assert!(std::error::Error::source(&error).is_none());
}
