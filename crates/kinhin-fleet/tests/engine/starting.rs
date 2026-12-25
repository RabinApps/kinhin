//! Starting with accounts, files and a clock that do not work.

use std::io;
use std::sync::atomic::Ordering;
use std::time::{Duration, UNIX_EPOCH};

use kinhin_domain::{LinuxPlatform, VmPhase};
use kinhin_fleet::{StartError, Timings};
use kinhin_testkit::os::Call;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, NOW, Setup, World};

scenarios!(
    no_account_means_no_start,
    an_account_that_failed_is_tried_again,
    an_engine_that_breaks_down_says_so,
    a_store_that_cannot_be_written_is_told,
    an_unreadable_store_is_told,
    a_blocked_start_is_tried_again,
    a_start_that_is_stopped_is_not_tried_again,
    a_start_that_breaks_down_later_says_so,
);

const SHARED: &str = "isolation: shared\nmax_runners: 1";

/// `DualForgeTests.testFleetStillRefusesToStartWhenNoForgeWorks`
async fn no_account_means_no_start(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).build();
    world.connector.failures.lock().unwrap().insert("main", 1);
    let problem = "account 'main': the token was refused";
    assert_eq!(world.engine.start().await, Err(StartError::NoForge(problem.to_owned())));
    let status = world.engine.status();
    assert!(!status.running);
    assert_eq!(status.last_error(), Some(problem));
    assert_eq!(world.alert("startup").as_deref(), Some(problem));

    world.engine.start().await.unwrap();
    assert_eq!((world.alert("startup"), world.alert("account:main")), (None, None));
    world.engine.stop().await;
    world.connector.has_no_tokens.store(true, Ordering::SeqCst);
    let world = world.restarted();
    let problem = "account 'main' has no token stored — run: kinhin auth set --account main";
    assert_eq!(world.engine.start().await, Err(StartError::NoForge(problem.to_owned())));
    // Healing and the alert rules look for this source.
    assert_eq!(world.alert("credentials").as_deref(), Some(problem));
    assert_eq!(world.alert("account:main"), None);
    world.connector.has_no_tokens.store(false, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    assert_eq!(world.alert("credentials"), None);
    // A second start changes nothing.
    world.engine.start().await.unwrap();
    assert!(world.engine.status().running);
    world.engine.stop().await;
}

#[tokio::test(start_paused = true)]
async fn a_surprise_in_the_config_is_told_at_the_start() {
    let world = Setup::new(Mode::Paused)
        .config("isolation: shared\nimage: mine")
        .start()
        .await;
    assert!(world.logged("image: mine is not used: it is for macOS VMs"));
    world.stop_clean().await;
}

/// A config may have none yet.
#[tokio::test]
async fn an_engine_without_accounts_does_not_start() {
    let mut setup = Setup::new(Mode::Paused).accounts(&[]);
    setup.docker = ", platform: linux/arm64";
    let world = setup.build();
    let problem = "no forge configured — declare at least one accounts: entry";
    assert_eq!(world.engine.start().await, Err(StartError::NoForge(problem.to_owned())));
    assert!(world.logged(LinuxPlatform::EMULATION_NOTICE));
}

/// The year 11000 is in no format that `fleet.json` knows.
#[test]
fn an_engine_needs_a_sane_clock() {
    let world = tokio::runtime::Builder::new_current_thread()
        .build()
        .unwrap()
        .block_on(async { Setup::new(Mode::Paused).build() });
    let date = UNIX_EPOCH + Duration::from_hours(80_000_000);
    let error = world.engine_at(date).err().unwrap();
    assert!(
        error.to_string().starts_with("the clock of this machine is wrong: "),
        "{error}"
    );
}

/// `BackgroundWorkTests.testPassAttachesADetachedForgeInTheBackground`
async fn an_account_that_failed_is_tried_again(mode: Mode) {
    let world = Setup::new(mode)
        .accounts(&[("main", "acme/api"), ("other", "acme/web")])
        .config("isolation: shared\nmax_runners: 2")
        .build();
    world.connector.failures.lock().unwrap().insert("other", 3);
    let start = tokio::time::Instant::now();
    world.engine.start().await.unwrap();
    world.account("other").queue(1);
    let accounts = |world: &World| {
        let forges = world.engine.status().forges;
        forges.into_iter().map(|forge| forge.account).collect::<Vec<_>>()
    };
    if mode == Mode::Paused {
        // With threads the next attempts may be over by now.
        assert_eq!(accounts(&world), ["main"]);
        assert_eq!(
            world.alert("account:other").as_deref(),
            Some("account 'other': the token was refused")
        );
    }
    assert!(world.logged("account 'other': the token was refused"));
    let name = world.until_one(VmPhase::Ready).await;
    assert_eq!(accounts(&world), ["main", "other"]);
    world
        .until_so("no alert", |_| world.alert("account:other").is_none())
        .await;
    assert_eq!(world.account("other").runner_names(), [name]);
    if mode == Mode::Paused {
        // After 30, 60 and 120 seconds, each at the next pass.
        assert!(start.elapsed() >= Duration::from_secs(210), "{:?}", start.elapsed());
    }
    world.stop_clean().await;
}

async fn an_engine_that_breaks_down_says_so(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).build();
    world.connector.panics.store(true, Ordering::SeqCst);
    let error = world.engine.start().await.unwrap_err();
    assert!(error.to_string().contains("panicked"), "{error}");
    *world.runtime.panics.lock().unwrap() = Some(RuntimeOperation::List);
    assert_eq!(world.engine.start().await, Err(StartError::Failed));
    let alert = world.until_alert("startup").await;
    assert!(alert.starts_with("the engine failed: "), "{alert}");
    assert!(!world.engine.status().running);
    world.engine.start().await.unwrap();
    assert_eq!(world.alert("startup"), None);
    world.stop_clean().await;
}

/// Swift only logs it.
async fn a_store_that_cannot_be_written_is_told(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    for nth in 1..200 {
        world.os.fail(Call::Rename, nth, io::ErrorKind::StorageFull);
    }
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    let alert = world.alert("store").unwrap();
    assert!(alert.starts_with("persisting 1 VM record failed: "), "{alert}");
    assert_eq!(world.engine.status().last_error(), Some(alert.as_str()));
    world.forge().take_job(&name);
    world.until_one(VmPhase::Busy).await;
    world.engine.stop().await;
    assert_eq!(world.names(), [""; 0]);
    assert_eq!(world.containers().await, [""; 0]);
}

/// `FleetRecoveryTests.testCorruptStateFilesRaiseStatusAlerts`
async fn an_unreadable_store_is_told(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).build();
    std::fs::write(world.file(), "{").unwrap();
    let world = world.restarted();
    let alert = world.alert("store:fleet").unwrap();
    assert!(alert.starts_with("fleet.json was unreadable"), "{alert}");
    // It breaks once more before the start reads it again.
    std::fs::write(world.file(), "[").unwrap();
    world.engine.start().await.unwrap();
    assert_ne!(world.alert("store:fleet"), Some(alert));
    world.stop_clean().await;
}

/// Swift gives up: `FleetEngine+Control.swift`, `prepareStart`.
async fn a_blocked_start_is_tried_again(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).build();
    world.connector.failures.lock().unwrap().insert("main", 4);
    let begin = tokio::time::Instant::now();
    let problem = "account 'main': the token was refused";
    assert_eq!(
        world.engine.start_or_keep_trying().await,
        Err(StartError::NoForge(problem.to_owned()))
    );
    if mode == Mode::Paused {
        // With threads the next attempts may be over by now.
        let status = world.engine.status();
        assert!(!status.running);
        let next = status.start_retry_at.unwrap();
        assert!((next.unix_seconds() - NOW - 30.0).abs() < 1.0, "{next:?}");
        assert_eq!(world.alert("startup").as_deref(), Some(problem));
    }
    world.forge().queue(1);
    world.until_one(VmPhase::Ready).await;
    let status = world.engine.status();
    assert!(status.running);
    assert_eq!((status.start_retry_at, world.alert("startup")), (None, None));
    assert!(world.logged("the fleet did not start; trying again in "));
    if mode == Mode::Paused {
        // After 30, 60, 120 and 240 seconds.
        let elapsed = begin.elapsed();
        assert!(
            elapsed >= Duration::from_secs(450) && elapsed < Duration::from_mins(8),
            "{elapsed:?}"
        );
    }
    world.stop_clean().await;
}

/// Otherwise the next attempt can come before the scenario goes on. `poll_now` still brings it.
fn no_retry_by_itself(timings: &mut Timings) {
    timings.retry = Duration::from_hours(1);
}

/// Whoever stops the fleet, or starts it again, ends the attempts.
async fn a_start_that_is_stopped_is_not_tried_again(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).quick(no_retry_by_itself).build();
    world.connector.failures.lock().unwrap().insert("main", 2);
    world.engine.start_or_keep_trying().await.unwrap_err();
    world.engine.stop().await;
    let status = world.engine.status();
    assert_eq!((status.running, status.start_retry_at), (false, None));
    // Only one attempt was made: the second one fails now.
    world.engine.start_or_keep_trying().await.unwrap_err();
    // An attempt at once instead of in half a minute.
    world.engine.poll_now();
    world.until_so("a fleet that runs", |status| status.running).await;
    world.stop_clean().await;
}

async fn a_start_that_breaks_down_later_says_so(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).quick(no_retry_by_itself).build();
    world.connector.failures.lock().unwrap().insert("main", 1);
    world.engine.start_or_keep_trying().await.unwrap_err();
    *world.runtime.panics.lock().unwrap() = Some(RuntimeOperation::List);
    world.engine.poll_now();
    world
        .until_so("no more attempts", |status| {
            !status.running && status.start_retry_at.is_none()
        })
        .await;
    let alert = world.until_alert("startup").await;
    assert!(alert.starts_with("the engine failed: "), "{alert}");
    world.engine.start().await.unwrap();
    world.stop_clean().await;
}
