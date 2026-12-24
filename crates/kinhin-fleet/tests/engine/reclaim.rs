//! An idle fleet gives its instances back. The reclaim of `FleetEngineHealingTests`.
//!
//! The grace period is a minute at least, so all of it runs with the clock that jumps ahead.

use std::time::Duration;

use kinhin_domain::VmPhase;
use kinhin_fleet::healing::{Event, Outcome, RemediationKind, SignalKind};
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::healing::{failure, setup};
use crate::world::{Mode, World};

const IDLE: SignalKind = SignalKind::FleetIdle;
const APPROVED: &str = "enabled: true, idle_grace: 60, idle_reclaim: approval";
const AUTOMATIC: &str = "enabled: true, idle_grace: 60";

/// A fleet with `count` ready instances and no job. It drains, which keeps the engine from removing them by itself.
async fn idle_fleet(healing: &'static str, config: &'static str, count: usize) -> World {
    let mut setup = setup(Mode::Paused).config(config);
    setup.healing = healing;
    let world = setup.start().await;
    world.forge().queue(count);
    world.until_phase(VmPhase::Ready, count).await;
    world.engine.drain(Duration::from_hours(9));
    world.forge().queue(0);
    world
}

fn removed(world: &World) -> Vec<String> {
    world.docker().control().subjects(RuntimeOperation::Teardown)
}

/// Lets healing look a few times more.
async fn wait() {
    tokio::time::sleep(Duration::from_mins(3)).await;
}

#[tokio::test(start_paused = true)]
async fn the_spare_instances_go_and_the_floor_stays() {
    let world = idle_fleet(AUTOMATIC, "isolation: shared\nmax_runners: 3\nmin_runners: 1", 3).await;
    let names = world.names();
    let event = world.until_event(IDLE, Outcome::Succeeded).await;
    assert_eq!(event.remediation.unwrap().kind, RemediationKind::ReclaimIdleInstances);
    assert_eq!(
        event.signal.detail,
        "the fleet has been idle for 1 minute(s); idle instances can be reclaimed"
    );
    assert_eq!(
        event.detail,
        format!("reclaimed 2 idle instance(s): {}", names[..2].join(", "))
    );
    assert!(world.logged("deleting instance (healing: the fleet stayed idle past healing.idle_grace)"));
    assert_eq!(world.names(), names[2..]);
    assert_eq!(world.forge().runner_names(), names[2..]);
    wait().await;
    assert_eq!(world.events().len(), 1, "there is nothing left to spare");
    world.stop_clean().await;
}

#[tokio::test(start_paused = true)]
async fn nothing_goes_when_it_is_switched_off() {
    let off = "enabled: true, idle_grace: 60, idle_reclaim: 'off'";
    let world = idle_fleet(off, "isolation: shared\nmax_runners: 1", 1).await;
    wait().await;
    assert!(world.events().is_empty());
    assert_eq!(world.names().len(), 1);
    world.stop_clean().await;
}

#[tokio::test(start_paused = true)]
async fn what_cannot_be_known_counts_as_work() {
    let config = "isolation: shared\nmax_runners: 1";
    let world = idle_fleet(AUTOMATIC, config, 1).await;
    let control = world.forge().control();
    control.fail_always(ForgeOperation::QueuedJobs, || failure().into());
    wait().await;
    control.fail_after(ForgeOperation::QueuedJobs, usize::MAX, || failure().into());
    let is_idle = |event: &Event| event.signal.kind == IDLE;
    assert!(!world.events().iter().any(is_idle));
    assert_eq!(world.names().len(), 1);
    world.until_event(IDLE, Outcome::Succeeded).await;
    world.stop_clean().await;
}

/// `testABusyRegistrationStopsTheReclaimBeforeTeardown`: the forge is asked, whatever the record says.
#[tokio::test(start_paused = true)]
async fn an_instance_with_a_job_is_never_removed() {
    let world = idle_fleet(APPROVED, "isolation: shared\nmax_runners: 1", 1).await;
    let event = world.until_event(IDLE, Outcome::Pending).await;
    let name = world.names().remove(0);
    world.forge().start_job(&name);
    world.engine.approve_healing(&event.id).await.unwrap();
    let event = world.until_event(IDLE, Outcome::Expired).await;
    assert_eq!(
        event.detail,
        "deferred: a runner took a job during the reclaim; nothing reclaimed"
    );
    world.until_one(VmPhase::Busy).await;
    wait().await;
    assert!(removed(&world).is_empty());
    assert_eq!(world.forge().runner_names(), [name]);
    world.engine.stop().await;
}

/// The queue filled up between the look and the approval.
#[tokio::test(start_paused = true)]
async fn a_fleet_with_work_keeps_its_instances() {
    let world = idle_fleet(APPROVED, "isolation: shared\nmax_runners: 1", 1).await;
    let event = world.until_event(IDLE, Outcome::Pending).await;
    world.forge().queue(1);
    world.engine.poll_now();
    let has_job = |status: &kinhin_fleet::FleetStatus| !status.queued_jobs.is_empty();
    world.until_so("the job is seen", has_job).await;
    world.engine.approve_healing(&event.id).await.unwrap();
    let reason = "reclaim idle instances (only if the fleet is idle) deferred: the fleet is busy; nothing reclaimed \
                  (retried after the cooldown)";
    world.until_so("it is put off", |_| world.logged(reason)).await;
    assert!(removed(&world).is_empty());
    world.engine.stop().await;
}

#[tokio::test(start_paused = true)]
async fn an_instance_that_is_gone_by_then_is_no_problem() {
    let world = idle_fleet(APPROVED, "isolation: shared\nmax_runners: 1", 1).await;
    let event = world.until_event(IDLE, Outcome::Pending).await;
    world.engine.delete_vm(&world.names()[0]).await.unwrap();
    world.engine.approve_healing(&event.id).await.unwrap();
    let event = world.until_event(IDLE, Outcome::Succeeded).await;
    assert_eq!(event.detail, "no idle instances to reclaim");
    world.stop_clean().await;
}

/// The first instance is on its way out when the second one gets a job.
#[tokio::test(start_paused = true)]
async fn work_that_returns_saves_the_rest() {
    let world = idle_fleet(AUTOMATIC, "isolation: shared\nmax_runners: 2", 2).await;
    let names = world.names();
    let mut teardown = world.docker().control().park_next(RuntimeOperation::Teardown);
    teardown.reached().await;
    world.forge().start_job(&names[1]);
    teardown.release();
    let event = world.until_event(IDLE, Outcome::Succeeded).await;
    let expected = format!(
        "reclaimed 1 idle instance(s): {}; the fleet has work again, so the rest was left in place",
        names[0]
    );
    assert_eq!(event.detail, expected);
    assert_eq!(removed(&world), names[..1]);
    assert_eq!(world.forge().runner_names(), names[1..]);
    world.engine.stop().await;
}

/// The engine stops while the first instance is on its way out: the reclaim touches no other.
#[tokio::test(start_paused = true)]
async fn a_stop_ends_the_reclaim() {
    let world = idle_fleet(AUTOMATIC, "isolation: shared\nmax_runners: 2", 2).await;
    let names = world.names();
    let mut teardown = world.docker().control().park_next(RuntimeOperation::Teardown);
    teardown.reached().await;
    let ending = crate::control::end(&world, false).await;
    teardown.release();
    ending.await;
    assert_eq!(world.names(), names[1..]);
    assert_eq!(removed(&world), names[..1]);
}

/// Without its runner off the forge, a job could still reach the instance.
#[tokio::test(start_paused = true)]
async fn an_instance_whose_runner_cannot_be_removed_is_kept() {
    let world = idle_fleet(AUTOMATIC, "isolation: shared\nmax_runners: 1", 1).await;
    let id = world.names().remove(0);
    let control = world.forge().control();
    control.fail_next(ForgeOperation::DeleteRunner, || failure().into());
    let event = world.until_event(IDLE, Outcome::Failed).await;
    assert_eq!(
        event.detail,
        format!("could not remove {id}; removed 0 idle instance(s)")
    );
    assert!(world.logged("keeping: could not clear its runner registrations (down)"));
    assert!(removed(&world).is_empty());
    world.until_event(IDLE, Outcome::Succeeded).await;
    world.stop_clean().await;
}

/// The forge answers once, and not when it is asked again right before the removal.
#[tokio::test(start_paused = true)]
async fn an_instance_the_forge_cannot_speak_for_is_kept() {
    let world = idle_fleet(APPROVED, "isolation: shared\nmax_runners: 1", 1).await;
    let event = world.until_event(IDLE, Outcome::Pending).await;
    let id = world.names().remove(0);
    let control = world.forge().control();
    control.fail_after(ForgeOperation::Runners, 1, || failure().into());
    world.engine.approve_healing(&event.id).await.unwrap();
    let event = world.until_event(IDLE, Outcome::Failed).await;
    assert_eq!(
        event.detail,
        format!("could not remove {id}; removed 0 idle instance(s)")
    );
    assert!(removed(&world).is_empty());
    assert_eq!(world.forge().runner_names(), [id]);
    world.engine.stop().await;
}

/// `testAPartlyClearedInstanceIsRemovedNotRestored`
#[tokio::test(start_paused = true)]
async fn an_instance_that_lost_a_runner_goes_whatever_happens_to_the_others() {
    let config = "isolation: shared\nmax_runners: 1\nrunners_per_vm: 2";
    let world = idle_fleet(AUTOMATIC, config, 1).await;
    let control = world.forge().control();
    control.fail_after(ForgeOperation::DeleteRunner, 1, || failure().into());
    world.until_event(IDLE, Outcome::Succeeded).await;
    assert!(world.logged("removing: a runner registration could not be cleared (down)"));
    assert!(world.names().is_empty());
    world.engine.stop().await;
}

/// `testAFailedTeardownDoesNotBlockTheReclaim`: neither the one that failed here nor an earlier one.
#[tokio::test(start_paused = true)]
async fn an_instance_that_stays_is_reported_and_does_not_block_the_next_reclaim() {
    let world = idle_fleet(AUTOMATIC, "isolation: shared\nmax_runners: 2", 2).await;
    let names = world.names();
    let control = world.docker().control();
    control.fail_always(RuntimeOperation::Teardown, || failure().into());
    let event = world.until_event(IDLE, Outcome::Failed).await;
    let expected = format!("could not remove {}; removed 0 idle instance(s)", names[0]);
    assert_eq!(event.detail, expected);
    let is_tried = || removed(&world).contains(&names[1]);
    world.until_so("the other one is next", |_| is_tried()).await;
    world.engine.stop().await;
}
