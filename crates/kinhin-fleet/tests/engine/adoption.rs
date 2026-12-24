//! What a new engine does with the instances of an earlier one. `FleetRecoveryTests` and
//! `StrictAdoptionTests`. The rules themselves are a table in `adopt/decide/tests.rs`.

use kinhin_domain::{InstanceNaming, InstanceState, VmPhase};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World, old};

scenarios!(
    an_instance_goes_on_from_every_phase,
    a_forge_that_does_not_answer_holds_its_instances,
    an_account_that_is_not_attached_holds_its_instances,
    an_idle_instance_of_an_unattached_account_is_no_surplus,
    a_forge_that_does_not_say_what_runs_holds_its_instances,
    an_instance_that_had_failed_is_removed,
    a_listing_that_fails_keeps_the_records,
    an_instance_that_is_gone_loses_its_record,
    an_instance_without_a_record_is_removed,
    an_instance_without_a_record_may_have_been_built_with_no_isolation,
    a_job_outlives_the_loss_of_its_record,
    an_instance_of_a_removed_account_is_removed,
    an_instance_that_is_built_with_too_little_is_removed_once_idle,
);

const SHARED: &str = "isolation: shared\nmax_runners: 1";

fn failure() -> FakeError {
    FakeError::new("down")
}

/// An engine that finds [`OLD`] in `phase`, not started yet.
fn found(setup: Setup, phase: VmPhase) -> World {
    let world = setup.build();
    world.leave(phase, |_| {});
    world.restarted()
}

async fn an_instance_goes_on_from_every_phase(mode: Mode) {
    use VmPhase::{Booting, Busy, Cloning, Ready, Registering, Warm};
    for (phase, has_runner, is_registered_again) in [
        (Cloning, false, true),
        (Booting, false, true),
        (Warm, false, true),
        (Registering, false, true),
        (Registering, true, false),
        (Ready, true, false),
        (Busy, true, false),
    ] {
        let world = found(Setup::new(mode).config(SHARED), phase);
        world.forge().queue(1);
        if has_runner {
            world.forge().take_job(OLD);
        }
        world.engine.start().await.unwrap();
        let expected = if has_runner { Busy } else { Ready };
        assert_eq!(world.until_one(expected).await, OLD, "{phase:?}");
        assert_eq!(
            world.docker().scripts().len(),
            usize::from(is_registered_again),
            "{phase:?}"
        );
        assert_eq!(world.alert("adoption"), None);
        world.stop_clean().await;
    }
}

async fn a_forge_that_does_not_answer_holds_its_instances(mode: Mode) {
    let world = found(Setup::new(mode).config(SHARED), VmPhase::Registering);
    let control = world.forge().control();
    control.fail_always(ForgeOperation::Runners, || failure().into());
    world.engine.start().await.unwrap();
    let alert = world.until_alert("adoption").await;
    let expected = format!("holding 1 recovered instance(s) until their forge answers, not registering them: {OLD}");
    assert_eq!(alert, expected);
    world.passes(2).await;
    assert_eq!(world.engine.status().records[0].phase, VmPhase::Registering);
    assert!(world.logged("could not read the runners of account 'main' for recovery: down"));

    control.fail_after(ForgeOperation::Runners, usize::MAX, || failure().into());
    world.forge().queue(1);
    assert_eq!(world.until_one(VmPhase::Ready).await, OLD);
    world.until_so("no alert", |_| world.alert("adoption").is_none()).await;
    world.stop_clean().await;
}

async fn an_account_that_is_not_attached_holds_its_instances(mode: Mode) {
    let setup = Setup::new(mode)
        .accounts(&[("main", "acme/api"), ("other", "acme/web")])
        .config(SHARED)
        .with_idle_runners_done();
    let world = found(setup, VmPhase::Busy);
    world.connector.failures.lock().unwrap().insert("main", 2);
    world.forge().queue(1);
    world.forge().take_job(OLD);
    world.engine.start().await.unwrap();
    world.until_alert("adoption").await;
    // Its runner cannot be asked, so nothing removes it.
    assert_eq!(world.until_one(VmPhase::Busy).await, OLD);
    world.until_so("attached", |status| status.forges.len() == 2).await;
    world.until_so("no alert", |_| world.alert("adoption").is_none()).await;
    world.forge().finish_job(OLD, false);
    world.until_phase(VmPhase::Ready, 0).await;
    world.stop_clean().await;
}

/// `FleetRecoveryTests.testHeldInstanceOfAnUnattachedAccountIsTornDownAfterTheHoldLimit`
#[tokio::test(start_paused = true)]
async fn an_instance_is_not_held_for_ever() {
    let setup = Setup::new(Mode::Paused)
        .accounts(&[("main", "acme/api"), ("other", "acme/web")])
        .config(SHARED);
    let world = found(setup, VmPhase::Booting);
    world.connector.failures.lock().unwrap().insert("main", usize::MAX);
    let start = tokio::time::Instant::now();
    world.engine.start().await.unwrap();
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(start.elapsed().as_secs() >= 3_600);
    assert!(world.logged("deleting instance (no main forge attached for 60 minute(s))"));
    world.stop_clean().await;
}

/// `FleetRecoveryTests.testRecordsSurviveAFailedListing`
async fn an_idle_instance_of_an_unattached_account_is_no_surplus(mode: Mode) {
    let setup = Setup::new(mode)
        .accounts(&[("main", "acme/api"), ("other", "acme/web")])
        .config(SHARED);
    let world = found(setup, VmPhase::Ready);
    world.connector.failures.lock().unwrap().insert("main", usize::MAX);
    world.engine.start().await.unwrap();
    // Nothing waits, but nobody can say whether its runner works.
    world.until_alert("adoption").await;
    let polls = || world.account("other").control().count(ForgeOperation::QueuedJobs);
    world.until_so("three passes", |_| polls() > 3).await;
    assert_eq!(world.until_one(VmPhase::Ready).await, OLD);
    world.engine.stop().await;
    assert_eq!(world.names(), [""; 0]);
}

/// A server without a runner list has to say whether anything runs.
async fn a_forge_that_does_not_say_what_runs_holds_its_instances(mode: Mode) {
    let world = found(Setup::new(mode).config(SHARED), VmPhase::Registering);
    world.forge().queue(1);
    world.forge().hide_runners();
    world.forge().hide_activity(true);
    world.engine.start().await.unwrap();
    world.until_alert("adoption").await;
    assert!(world.logged("could not read the runners of account 'main' for recovery: no activity"));
    world.forge().hide_activity(false);
    assert_eq!(world.until_one(VmPhase::Ready).await, OLD);
    // The watch goes on through the same.
    world.forge().hide_activity(true);
    world
        .until_so("a warning", |_| {
            world.logged("Gitea runner list failed; retrying: no activity")
        })
        .await;
    assert_eq!(world.names(), [OLD]);
    world.forge().hide_activity(false);
    world.engine.stop().await;
    assert_eq!(world.names(), [""; 0]);
}

async fn an_instance_that_had_failed_is_removed(mode: Mode) {
    let world = found(Setup::new(mode).config(SHARED), VmPhase::Failed);
    world.engine.start().await.unwrap();
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("deleting instance (failed: unknown)"));
    world.stop_clean().await;
}

async fn a_listing_that_fails_keeps_the_records(mode: Mode) {
    let world = found(Setup::new(mode).config(SHARED), VmPhase::Busy);
    world
        .docker()
        .control()
        .fail_next(RuntimeOperation::List, || failure().into());
    world.forge().queue(1);
    world.forge().take_job(OLD);
    world.engine.start().await.unwrap();
    assert!(world.logged("could not list docker instances (down); keeping their records"));
    assert_eq!(world.until_one(VmPhase::Busy).await, OLD);
    world.stop_clean().await;
}

async fn an_instance_that_is_gone_loses_its_record(mode: Mode) {
    let world = found(Setup::new(mode).config(SHARED), VmPhase::Ready);
    world.docker().set_state(&old(), InstanceState::Gone);
    world.engine.start().await.unwrap();
    assert_eq!(world.names(), [""; 0]);
    assert_eq!(world.docker().control().count(RuntimeOperation::Teardown), 0);
    world.stop_clean().await;
}

async fn an_instance_without_a_record_is_removed(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).build();
    let mine = InstanceNaming::default().existing_instance_id("kinhin-mine").unwrap();
    world.docker().set_state(&old(), InstanceState::Running);
    world.docker().set_state(&mine, InstanceState::Running);
    world.forge().set_runner(OLD, true, false);
    world.engine.start().await.unwrap();
    world
        .until_so("it is gone", |_| {
            world.forge().runner_names().is_empty() && world.logged("instance deleted")
        })
        .await;
    // A person gave the other one its name.
    assert_eq!(world.containers().await, ["kinhin-mine"]);
    world.engine.stop().await;
}

/// Nobody knows how it was built, so it only serves an account that asks for nothing better.
async fn an_instance_without_a_record_may_have_been_built_with_no_isolation(mode: Mode) {
    let world = Setup::new(mode).config("isolation: none").build();
    world.docker().set_state(&old(), InstanceState::Running);
    world.forge().set_runner(OLD, true, true);
    world.engine.start().await.unwrap();
    world.passes(2).await;
    assert_eq!(world.names(), [OLD]);
    assert_eq!(world.engine.status().records[0].isolation.as_deref(), Some("none"));
    world.forge().finish_job(OLD, true);
    world.until_so("it is gone", |status| status.records.is_empty()).await;
    world.stop_clean().await;
}

/// Swift gives it to its first account, and removes it when that is another one's.
async fn a_job_outlives_the_loss_of_its_record(mode: Mode) {
    let setup = Setup::new(mode)
        .accounts(&[("main", "acme/api"), ("other", "acme/web")])
        .config(SHARED);
    let world = found(setup, VmPhase::Busy);
    std::fs::write(world.file(), "[{").unwrap();
    let world = world.restarted();
    let forge = world.account("other");
    forge.queue(1);
    forge.take_job(OLD);
    // Until its forge answers nobody knows.
    let control = forge.control();
    control.fail_always(ForgeOperation::Runners, || failure().into());
    world.engine.start().await.unwrap();
    let kept_at = world.alert("store:fleet").unwrap();
    assert!(kept_at.contains("fleet.json was unreadable"), "{kept_at}");
    world.until_alert("adoption").await;
    world.passes(2).await;
    assert_eq!(world.names(), [OLD]);

    control.fail_after(ForgeOperation::Runners, usize::MAX, || failure().into());
    assert_eq!(world.until_one(VmPhase::Busy).await, OLD);
    assert_eq!(world.engine.status().records[0].platform.as_deref(), Some("other"));
    world.passes(2).await;
    assert_eq!(world.containers().await, [OLD]);
    // Nobody knows how it was built, so it gets no second job.
    forge.finish_job(OLD, false);
    world.until_phase(VmPhase::Ready, 0).await;
    world.stop_clean().await;
}

async fn an_instance_of_a_removed_account_is_removed(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).build();
    world.leave(VmPhase::Ready, |record| record.platform = Some("gone".to_owned()));
    let world = world.restarted();
    world.engine.start().await.unwrap();
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("deleting instance (account gone is no longer configured)"));
    world.stop_clean().await;
}

/// `IsolationEngineTests.testWeakerIdleInstancesAreRetiredAndABusyOneIsLeft`
async fn an_instance_that_is_built_with_too_little_is_removed_once_idle(mode: Mode) {
    let world = found(Setup::new(mode).config("max_runners: 1"), VmPhase::Ready);
    world.forge().queue(1);
    world.forge().take_job(OLD);
    world.engine.start().await.unwrap();
    world.until_one(VmPhase::Busy).await;
    world.passes(2).await;
    assert_eq!(world.names(), [OLD]);
    // Nothing is scaled down during a pause.
    world.engine.pause();
    world.forge().finish_job(OLD, false);
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("deleting instance (isolation: built with less than its jobs need)"));
    world.stop_clean().await;
}
