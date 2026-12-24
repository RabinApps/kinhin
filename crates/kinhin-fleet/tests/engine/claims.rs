//! Runners that are made for one job. `JobAcquisitionEngineTests`, whose forge is Buildkite.

use std::sync::atomic::Ordering;

use kinhin_domain::{InstanceNaming, InstanceState, Redactor, VmPhase};
use kinhin_fleet::FleetStatus;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World};

scenarios!(
    a_strict_runner_registers_for_the_waiting_job,
    an_instance_without_a_job_waits_as_an_idle_one,
    an_instance_that_waited_goes_on_after_a_restart,
    a_claim_is_on_disk_before_its_runner_starts,
    jobs_that_cannot_be_taken_raise_an_alert_until_they_can,
    a_waiting_instance_that_nothing_wants_is_removed,
    a_job_that_arrives_during_a_stop_is_not_started,
    an_instance_that_is_deleted_while_it_asks_goes,
    no_job_is_taken_for_an_instance_that_is_deleted,
    no_job_is_taken_for_an_instance_that_is_gone,
    an_instance_that_cannot_be_asked_about_takes_no_job,
    a_shared_runner_takes_any_job,
);

const FLOOR: &str = "min_runners: 1\nmax_runners: 1";

/// A world whose forge names the job of a strict runner, not started yet.
fn built(mode: Mode, config: &'static str) -> World {
    let world = Setup::new(mode).config(config).build();
    world.forge().can.acquire_jobs.store(true, Ordering::SeqCst);
    world
}

async fn started(mode: Mode, config: &'static str) -> World {
    let world = built(mode, config);
    world.engine.start().await.unwrap();
    world
}

/// Waits until the one instance has no runner and waits for a job.
async fn until_waiting(world: &World) -> String {
    let is_waiting = |status: &FleetStatus| {
        let mut records = status.records.iter();
        records.any(|record| record.phase == VmPhase::Ready && record.awaiting_job == Some(true))
    };
    world.until_so("it waits for a job", is_waiting).await;
    world.until_one(VmPhase::Ready).await
}

async fn until_registered(world: &World) {
    world
        .until_so("a runner", |_| !world.forge().runner_names().is_empty())
        .await;
}

fn claim_alert(world: &World) -> Option<String> {
    let alerts = world.engine.status().alerts;
    let alert = alerts
        .into_iter()
        .find(|alert| alert.source.starts_with("queue:claim:"));
    alert.map(|alert| format!("{} {}", alert.source, alert.message))
}

/// `testAStrictRunnerRegistersForTheWaitingJobAndNeverSeesTheClusterToken`
async fn a_strict_runner_registers_for_the_waiting_job(mode: Mode) {
    let world = built(mode, "max_runners: 1");
    world.forge().can.offer("job-a");
    world.forge().queue(1);
    world.engine.start().await.unwrap();
    until_registered(&world).await;
    let name = world.until_one(VmPhase::Ready).await;
    let script = format!("register {name} x1 at https://main.example.com with token-for-job-a job-a");
    assert_eq!(world.docker().scripts(), [script]);
    assert_eq!(world.forge().control().count(ForgeOperation::MintToken), 0);
    let asked = world.forge().can.asked();
    assert_eq!(asked.len(), 1);
    assert_eq!(asked[0].0, name);
    assert!(asked[0].1.contains(&"kinhin-docker".to_owned()));
    assert!(!world.redactor().redact("it is token-for-job-a").contains("token-for"));

    world.forge().take_job(&name);
    world.until_one(VmPhase::Busy).await;
    world.forge().finish_job(&name, true);
    world.until_phase(VmPhase::Ready, 0).await;
    world.stop_clean().await;
}

/// `testWithNoJobTheInstanceWaitsAsAnIdleRunnerAndTakesTheNextOne`
async fn an_instance_without_a_job_waits_as_an_idle_one(mode: Mode) {
    let world = started(mode, FLOOR).await;
    let name = until_waiting(&world).await;
    world
        .until_so("more questions", |_| world.forge().can.asked().len() > 2)
        .await;
    assert_eq!(world.docker().scripts(), [""; 0]);
    world.forge().can.offer("job-b");
    until_registered(&world).await;
    assert_eq!(world.until_one(VmPhase::Ready).await, name);
    assert_eq!(world.engine.status().records[0].awaiting_job, None);
    assert!(world.logged("waiting for a Gitea job to register for"));
    assert!(world.logged("registering for job job-b"));
    world.stop_clean().await;
}

async fn an_instance_that_waited_goes_on_after_a_restart(mode: Mode) {
    let world = built(mode, FLOOR);
    world.leave(VmPhase::Ready, |record| {
        record.isolation = Some("strict".to_owned());
        record.runner_sudo = Some(false);
        record.awaiting_job = Some(true);
    });
    let world = world.restarted();
    world.forge().can.offer("job-c");
    world.engine.start().await.unwrap();
    until_registered(&world).await;
    assert_eq!(world.until_one(VmPhase::Ready).await, OLD);
    assert_eq!(world.forge().runner_names(), [OLD]);
    world.stop_clean().await;
}

/// An engine that crashes from here on leaves an instance that the next one removes: its job may have run.
async fn a_claim_is_on_disk_before_its_runner_starts(mode: Mode) {
    let world = built(mode, FLOOR);
    let mut parked = world.docker().control().park_next(RuntimeOperation::RegistrationScript);
    world.engine.start().await.unwrap();
    until_waiting(&world).await;
    world.forge().can.offer("job-d");
    parked.reached().await;
    let is_stored = || {
        let records = world.stored();
        let mut records = records.iter();
        records.any(|record| record.phase == VmPhase::Registering && record.awaiting_job.is_none())
    };
    world.until_so("it is stored", |_| is_stored()).await;
    parked.release();
    until_registered(&world).await;
    world.stop_clean().await;
}

/// `testJobsThatCannotBeTakenRaiseAnAlertUntilTheyCan`
async fn jobs_that_cannot_be_taken_raise_an_alert_until_they_can(mode: Mode) {
    let world = built(mode, FLOOR);
    let can = &world.forge().can;
    can.are_down.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    until_waiting(&world).await;
    world.until_so("an alert", |_| claim_alert(&world).is_some()).await;
    let alert = claim_alert(&world).unwrap();
    assert!(alert.starts_with("queue:claim:main:"), "{alert}");
    assert!(
        alert.ends_with(" cannot take Gitea jobs for main, so they wait: down"),
        "{alert}"
    );
    assert!(can.asked().len() >= 3);
    assert!(world.logged("could not take a Gitea job; retrying: down"));
    can.are_down.store(false, Ordering::SeqCst);
    world.until_so("no alert", |_| claim_alert(&world).is_none()).await;
    until_waiting(&world).await;

    // An alert goes with its instance.
    can.are_down.store(true, Ordering::SeqCst);
    world.until_so("an alert", |_| claim_alert(&world).is_some()).await;
    world.engine.stop().await;
    assert_eq!(claim_alert(&world), None);
    world.assert_nothing_left().await;
}

/// `testAWaitingInstanceNothingWantsIsScaledDown`
async fn a_waiting_instance_that_nothing_wants_is_removed(mode: Mode) {
    let world = started(mode, "max_runners: 1").await;
    world.forge().queue(1);
    until_waiting(&world).await;
    world.forge().queue(0);
    world.until_phase(VmPhase::Ready, 0).await;
    assert_eq!(world.docker().scripts(), [""; 0]);
    world.stop_clean().await;
}

async fn a_job_that_arrives_during_a_stop_is_not_started(mode: Mode) {
    let world = built(mode, FLOOR);
    let can = &world.forge().can;
    can.is_held.store(true, Ordering::SeqCst);
    can.offer("job-e");
    world.engine.start().await.unwrap();
    can.reached.notified().await;
    let answer = async {
        world
            .until_so("the stop", |_| world.logged("stopping fleet engine"))
            .await;
        can.release.notify_one();
    };
    tokio::join!(world.engine.stop(), answer);
    assert_eq!(world.docker().scripts(), [""; 0]);
    assert_eq!(can.asked().len(), 1);
    world.assert_nothing_left().await;
}

/// Deletes the instance `name`, and calls `then` once that has begun.
async fn delete(world: &World, name: &str, then: impl FnOnce()) {
    let is_going = |status: &FleetStatus| status.records.iter().any(|record| record.phase == VmPhase::Deleting);
    let then = async {
        world.until_so("the teardown", is_going).await;
        then();
    };
    let (deleted, ()) = tokio::join!(world.engine.delete_vm(name), then);
    deleted.unwrap();
}

async fn an_instance_that_is_deleted_while_it_asks_goes(mode: Mode) {
    let world = built(mode, FLOOR);
    let can = &world.forge().can;
    can.is_held.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    can.reached.notified().await;
    world.engine.pause();
    delete(&world, &world.names()[0], || can.release.notify_one()).await;
    assert_eq!(world.names(), [""; 0]);
    assert!(!world.logged("lifecycle failed"));
    world.stop_clean().await;
}

async fn no_job_is_taken_for_an_instance_that_is_deleted(mode: Mode) {
    let world = started(mode, FLOOR).await;
    let name = until_waiting(&world).await;
    world.engine.pause();
    // Others ask Docker too; this waits for the question that comes before the one for a job.
    let control = world.docker().control();
    let parked = loop {
        let mut parked = control.park_next(RuntimeOperation::List);
        parked.reached().await;
        if control.subjects(RuntimeOperation::List).last() == Some(&name) {
            break parked;
        }
        parked.release();
    };
    world.forge().can.offer("job-h");
    let asked = world.forge().can.asked().len();
    delete(&world, &name, || parked.release()).await;
    assert_eq!(world.forge().can.asked().len(), asked);
    assert_eq!(world.names(), [""; 0]);
    world.stop_clean().await;
}

async fn no_job_is_taken_for_an_instance_that_is_gone(mode: Mode) {
    let world = started(mode, "max_runners: 1").await;
    world.forge().queue(1);
    let name = until_waiting(&world).await;
    let id = InstanceNaming::default().existing_instance_id(&name).unwrap();
    // Only this one: no other takes its place, and the job.
    world.engine.pause();
    world.docker().set_state(&id, InstanceState::Stopped);
    let problem = "the instance stopped while waiting";
    world.until_so("it is lost", |_| world.logged(problem)).await;
    world.forge().can.offer("job-f");
    world.until_phase(VmPhase::Ready, 0).await;
    assert_eq!(world.docker().scripts(), [""; 0]);
    assert!(!world.logged("registering for job"));
    world.stop_clean().await;
}

async fn an_instance_that_cannot_be_asked_about_takes_no_job(mode: Mode) {
    let world = started(mode, FLOOR).await;
    let name = until_waiting(&world).await;
    let control = world.docker().control();
    control.fail_always(RuntimeOperation::List, || FakeError::new("no answer").into());
    let warning = "could not check whether the instance is alive: no answer";
    world.until_so("a warning", |_| world.logged(warning)).await;
    world.forge().can.offer("job-g");
    world.passes(2).await;
    assert_eq!(world.docker().scripts(), [""; 0]);
    control.fail_after(RuntimeOperation::List, usize::MAX, || FakeError::new("").into());
    until_registered(&world).await;
    assert_eq!(world.until_one(VmPhase::Ready).await, name);
    world.stop_clean().await;
}

async fn a_shared_runner_takes_any_job(mode: Mode) {
    let world = started(mode, "isolation: shared\nmin_runners: 1\nmax_runners: 1").await;
    until_registered(&world).await;
    assert_eq!(world.forge().can.asked(), []);
    assert_eq!(world.forge().control().count(ForgeOperation::MintToken), 1);
    world.stop_clean().await;
}
