//! A forge that hands out its jobs, as GitHub does with scale sets. `GitHubScaleSetForgeTests` and the engine's part of
//! `GitHubScaleSetListenerTests`.

use std::sync::Arc;
use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::{Redactor as _, Secret, VmPhase};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;
use tokio::time::Instant;

use crate::forge::TestForge;
use crate::scenarios;
use crate::world::{Mode, Setup, World};

scenarios!(
    a_job_that_was_handed_out_gets_a_runner_made_for_it,
    a_runner_that_is_not_made_leaves_no_instance,
    a_job_that_is_cancelled_first_takes_its_runner_along,
    no_job_is_asked_for_that_nothing_can_run,
    there_is_only_room_where_runners_can_start,
    a_new_token_listens_after_the_old_one_stopped,
    a_new_token_starts_a_fleet_that_waits_for_it,
    a_stop_does_not_wait_for_a_connection,
);

const TWO: &str = "max_runners: 2\nisolation: shared";

fn listening(forge: &TestForge) {
    forge.is_scale_set.store(true, Ordering::SeqCst);
    forge.deregisters.store(true, Ordering::SeqCst);
}

fn built(setup: Setup) -> World {
    let world = setup.build();
    listening(world.forge());
    world
}

async fn started(setup: Setup) -> World {
    let world = built(setup);
    world.engine.start().await.unwrap();
    world
}

async fn until_room(world: &World, room: [Option<usize>; 2]) {
    let what = format!("room for {room:?}");
    world.until_so(&what, |_| world.forge().scale_set.room() == room).await;
}

async fn a_job_that_was_handed_out_gets_a_runner_made_for_it(mode: Mode) {
    let world = started(Setup::new(mode).config("max_runners: 2\nisolation: shared\nlabels: [big]")).await;
    assert_eq!(world.forge().scale_set.log(), ["start main"]);
    until_room(&world, [Some(2), None]).await;

    world.forge().assign(1);
    let name = world.until_one(VmPhase::Ready).await;
    let status = world.engine.status();
    assert_eq!((status.queue_depth, status.queued_jobs.len()), (0, 0));
    let scripts = world.docker().scripts();
    let (_, config) = scripts[0]
        .split_once(" with  ")
        .expect("no shared token, and a config of its own");
    assert!(config.starts_with(&format!("jit-{name}-big+")), "{config}");
    let masked = world.redactor().redact(&format!("the server refused {config}"));
    assert!(!masked.contains(config), "{masked}");

    // The job stays in the list while it runs, and wants no second runner.
    world.forge().set_runner(&name, true, true);
    world.until_one(VmPhase::Busy).await;
    world.passes(3).await;
    assert_eq!(world.names(), [name.as_str()]);
    assert_eq!(world.forge().scale_set.room(), [Some(2), None]);

    world.forge().queue(0);
    // Whoever still had the job from the list, and then missed its runner, would make another one.
    world.passes(1).await;
    world.forge().remove_runner(&name);
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("jobs finished"));
    world.stop_clean().await;
    let log = world.forge().scale_set.log();
    assert_eq!(log, ["start main", "runner for main", "stop main"]);
}

async fn a_runner_that_is_not_made_leaves_no_instance(mode: Mode) {
    let world = built(Setup::new(mode).config(TWO));
    world.forge().scale_set.refuse_runner();
    world.engine.start().await.unwrap();
    world.forge().assign(1);
    // The job still waits, for this fleet alone, so it gets another one.
    world.until_one(VmPhase::Ready).await;
    assert!(world.logged("lifecycle failed: no runner"));
    world.forge().queue(0);
    world.stop_clean().await;
}

async fn a_job_that_is_cancelled_first_takes_its_runner_along(mode: Mode) {
    let world = started(Setup::new(mode).config(TWO)).await;
    world.forge().assign(1);
    let name = world.until_one(VmPhase::Ready).await;
    // The watch has to see it before it leaves.
    let lists = || world.forge().control().count(ForgeOperation::Runners);
    let before = lists();
    world.until_so("some lists", |_| lists() > before + 3).await;
    // Otherwise a look could remove it first, as a runner that nothing needs.
    world.engine.pause();
    world.forge().queue(0);
    world.forge().remove_runner(&name);
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("cancelled remotely"));
    assert!(!world.logged("vanished"));
    world.stop_clean().await;
}

/// A job that was handed out waits for this fleet alone.
async fn no_job_is_asked_for_that_nothing_can_run(mode: Mode) {
    let world = started(Setup::new(mode).config(TWO)).await;
    let (full, none) = ([Some(2), None], [None, None]);
    until_room(&world, full).await;
    world.engine.pause();
    // At once, not with the next look.
    assert_eq!(world.forge().scale_set.room(), none);
    world.engine.resume();
    until_room(&world, full).await;
    world.engine.drain(Duration::from_mins(5));
    assert_eq!(world.forge().scale_set.room(), none);
    world.engine.undrain();
    until_room(&world, full).await;

    world.disk_gb.store(0, Ordering::SeqCst);
    until_room(&world, [Some(0), None]).await;
    world.disk_gb.store(1_000, Ordering::SeqCst);
    until_room(&world, full).await;
    world.stop_clean().await;
}

async fn there_is_only_room_where_runners_can_start(mode: Mode) {
    let config =
        "max_runners: 3\nisolation: none\nruntimes: {routes: [{pattern: acme/api, runtime: host, consent: true}]}";
    let accounts = [("main", "acme/web"), ("other", "acme/ci")];
    let world = started(Setup::new(mode).accounts(&accounts).config(config)).await;
    until_room(&world, [Some(3), Some(3)]).await;
    // An instance of another account takes a place, one of its own does not.
    world.runtime.forges["other"].queue(1);
    until_room(&world, [Some(2), Some(2)]).await;
    world.forge().assign(1);
    world.until_phase(VmPhase::Ready, 2).await;
    until_room(&world, [Some(2), Some(1)]).await;
    world.runtime.forges["other"].queue(0);
    world.forge().queue(0);
    world.stop_clean().await;

    let strict = Setup::new(mode).private().config("max_runners: 3\nisolation: strict");
    let world = started(strict).await;
    world.passes(1).await;
    assert_eq!(world.forge().scale_set.room(), [None, None]);
    world.stop_clean().await;

    // Starts that fail again and again are held for a while.
    let world = started(Setup::new(mode).config(TWO)).await;
    let step = RuntimeOperation::ExecRegistration;
    for _ in 0..3 {
        world
            .docker()
            .control()
            .fail_next(step, || FakeError::new("it broke").into());
    }
    world.forge().assign(1);
    until_room(&world, [None, None]).await;
    world.stop_clean().await;
}

async fn a_new_token_listens_after_the_old_one_stopped(mode: Mode) {
    let world = started(Setup::new(mode).config(TWO)).await;
    let renewed = Arc::new(TestForge::new("main", "acme/api"));
    listening(&renewed);
    renewed.scale_set.share_log(&world.forge().scale_set);
    let renew = || {
        world
            .connector
            .renewed
            .lock()
            .unwrap()
            .insert("main", Arc::clone(&renewed))
    };
    renew();
    let token = || Secret::new("fresh".to_owned());
    world.engine.replace_token("main", token()).await.unwrap();
    assert_eq!(renewed.scale_set.log(), ["start main", "stop main", "start main"]);

    // An engine that does not run listens to nothing.
    world.engine.stop().await;
    world.engine.replace_token("main", token()).await.unwrap();
    let log = renewed.scale_set.log();
    assert_eq!(log[3..], ["stop main", "stop main"]);
    world.assert_nothing_left().await;
}

/// It listens once: the start takes the forge that the new token attached.
async fn a_new_token_starts_a_fleet_that_waits_for_it(mode: Mode) {
    // An attempt before the token came would listen with the old one.
    let setup = Setup::new(mode).quick(|timings| timings.retry = Duration::from_hours(1));
    let world = built(setup.config(TWO));
    world.connector.failures.lock().unwrap().insert("main", 1);
    world.engine.start_or_keep_trying().await.unwrap_err();
    let token = Secret::new("fresh".to_owned());
    world.engine.replace_token("main", token).await.unwrap();
    world.until_so("a fleet that runs", |status| status.running).await;
    until_room(&world, [Some(2), None]).await;
    assert_eq!(world.forge().scale_set.log(), ["start main"]);
    world.stop_clean().await;
}

async fn a_stop_does_not_wait_for_a_connection(mode: Mode) {
    let world = built(Setup::new(mode).config(TWO));
    world.forge().scale_set.hold();
    let engine = Arc::clone(&world.engine);
    let start = tokio::spawn(async move { engine.start().await });
    world.forge().scale_set.reached().await;
    world.engine.stop().await;
    start.await.unwrap().unwrap_err();
    assert_eq!(world.forge().scale_set.log(), ["start main", "stop main"]);
}

/// The next look would be 20 seconds later.
#[tokio::test(start_paused = true)]
async fn a_job_that_is_handed_out_is_looked_at_at_once() {
    let world = started(Setup::new(Mode::Paused).config(TWO)).await;
    world.passes(2).await;
    let began = Instant::now();
    world.forge().assign(1);
    world.until_so("an instance", |status| !status.records.is_empty()).await;
    assert!(began.elapsed() < Duration::from_secs(5));
    world.stop_clean().await;
}
