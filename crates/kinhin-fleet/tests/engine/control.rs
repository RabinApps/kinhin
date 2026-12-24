//! Starting, stopping and handing over at any moment. `BackgroundWorkTests` and
//! `DaemonRebuildTests`.

use std::future::{Future, poll_fn, ready};
use std::pin::Pin;
use std::sync::Arc;
use std::sync::atomic::Ordering;
use std::task::Poll;
use std::time::Duration;

use kinhin_domain::VmPhase;
use kinhin_fleet::StartError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, Setup, World};

scenarios!(
    a_stop_at_any_step_leaves_nothing,
    a_detach_at_any_step_leaves_the_instance_to_the_next_engine,
    a_stop_during_a_start_ends_it,
    a_stop_removes_busy_instances_too,
    a_stop_before_a_start_removes_what_is_recorded,
    a_stop_during_a_pass_starts_nothing_more,
    a_stop_ends_an_instance_that_waits_for_its_turn,
);

const SHARED: &str = "isolation: shared\nmax_runners: 1";

pub type Ending = Pin<Box<dyn Future<Output = ()>>>;

/// Begins to end the engine: the runs of it are cancelled when this returns. Await the answer for the rest, which may wait
/// for what the scenario holds.
pub async fn end(world: &World, removes: bool) -> Ending {
    let engine = Arc::clone(&world.engine);
    let mut ending: Ending = Box::pin(async move {
        if removes {
            engine.stop().await;
        } else {
            engine.detach().await;
        }
    });
    match poll_fn(|context| Poll::Ready(ending.as_mut().poll(context))).await {
        Poll::Pending => ending,
        // Other threads may have done all of it by now.
        Poll::Ready(()) => Box::pin(ready(())),
    }
}

/// Every call of a lifecycle in which it can be cancelled, with the phase its record has then.
const RUNTIME_STEPS: [(RuntimeOperation, VmPhase); 4] = [
    (RuntimeOperation::Provision, VmPhase::Cloning),
    (RuntimeOperation::AwaitReady, VmPhase::Booting),
    (RuntimeOperation::RegistrationScript, VmPhase::Registering),
    (RuntimeOperation::ExecRegistration, VmPhase::Registering),
];

async fn a_stop_at_any_step_leaves_nothing(mode: Mode) {
    for (operation, phase) in RUNTIME_STEPS {
        let world = Setup::new(mode).config(SHARED).start().await;
        let mut call = world.docker().control().park_next(operation);
        world.forge().queue(1);
        world.engine.poll_now();
        call.reached().await;
        assert_eq!(world.engine.status().records[0].phase, phase);
        let stopped = end(&world, true).await;
        if operation == RuntimeOperation::RegistrationScript {
            // This one takes no token: it is waited for.
            call.release();
        }
        stopped.await;
        assert!(world.logged("lifecycle cancelled"), "{operation:?}");
        world.assert_nothing_left().await;
    }
    let world = Setup::new(mode).config(SHARED).start().await;
    let mut call = world.forge().control().park_next(ForgeOperation::MintToken);
    world.forge().queue(1);
    world.engine.poll_now();
    call.reached().await;
    let stopped = end(&world, true).await;
    call.release();
    stopped.await;
    assert_eq!(world.docker().scripts(), [""; 0], "nothing was registered");
    world.assert_nothing_left().await;
}

/// `DaemonRebuildTests.testDetachKeepsRecordsAndInstances`
async fn a_detach_at_any_step_leaves_the_instance_to_the_next_engine(mode: Mode) {
    for (operation, phase) in RUNTIME_STEPS {
        let world = Setup::new(mode).config(SHARED).start().await;
        let mut call = world.docker().control().park_next(operation);
        world.forge().queue(1);
        world.engine.poll_now();
        call.reached().await;
        let detached = end(&world, false).await;
        if operation == RuntimeOperation::RegistrationScript {
            call.release();
        }
        detached.await;
        let stored = world.stored();
        assert_eq!(stored[0].phase, phase, "{operation:?}");
        assert_eq!(world.docker().control().count(RuntimeOperation::Teardown), 0);
        let has_instance = !world.containers().await.is_empty();
        assert_eq!(has_instance, operation != RuntimeOperation::Provision);

        let world = world.restarted();
        world.engine.start().await.unwrap();
        let name = world.until_one(VmPhase::Ready).await;
        assert_eq!(name == stored[0].id, has_instance, "{operation:?}");
        world.stop_clean().await;
    }
}

async fn a_stop_during_a_start_ends_it(mode: Mode) {
    let world = Setup::new(mode)
        .accounts(&[("main", "acme/api"), ("other", "acme/web")])
        .config(SHARED)
        .build();
    world.connector.is_held.store(true, Ordering::SeqCst);
    let engine = Arc::clone(&world.engine);
    let start = tokio::spawn(async move { engine.start().await });
    world.connector.reached.notified().await;
    let stopped = end(&world, true).await;
    world.connector.release.notify_one();
    assert_eq!(start.await.unwrap(), Err(StartError::Stopped));
    stopped.await;
    assert!(!world.engine.status().running);
    assert!(
        world.engine.status().forges.len() < 2,
        "the second account was not tried"
    );
}

async fn a_stop_removes_busy_instances_too(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    world.forge().take_job(&name);
    world.until_one(VmPhase::Busy).await;
    world.stop_clean().await;
    // The same engine can start again.
    world.forge().queue(1);
    world.engine.start().await.unwrap();
    world.until_one(VmPhase::Ready).await;
    world.stop_clean().await;
}

async fn a_stop_before_a_start_removes_what_is_recorded(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).build();
    world.leave(VmPhase::Busy, |_| {});
    let world = world.restarted();
    world.stop_clean().await;
}

async fn a_stop_during_a_pass_starts_nothing_more(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    world.passes(1).await;
    let mut call = world.forge().control().park_next(ForgeOperation::RunningJobs);
    world.forge().queue(1);
    world.engine.poll_now();
    call.reached().await;
    let stopped = end(&world, true).await;
    call.release();
    stopped.await;
    assert_eq!(world.docker().control().count(RuntimeOperation::Provision), 0);
}

/// `SpawnPacer` holds the second instance back for longer than the test may take.
async fn a_stop_ends_an_instance_that_waits_for_its_turn(mode: Mode) {
    let world = Setup::new(mode)
        .config("isolation: shared\nmax_runners: 2")
        .quick(|timings| timings.spawn = Duration::from_hours(1))
        .start()
        .await;
    world.forge().queue(2);
    world.engine.poll_now();
    world
        .until_so("one instance is ready and one waits", |status| {
            let has = |phase| status.records.iter().any(|record| record.phase == phase);
            has(VmPhase::Ready) && has(VmPhase::Cloning)
        })
        .await;
    world.engine.stop().await;
    assert_eq!(world.docker().control().count(RuntimeOperation::Provision), 1);
    world.assert_nothing_left().await;
}
