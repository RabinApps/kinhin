//! A job that its runner holds until no other can follow it. `HeldJobTests`, whose forge is Azure DevOps.

use std::sync::atomic::Ordering;

use kinhin_domain::{HeldJobState, ShellResult, VmPhase};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::capabilities::{NOT_HELD, RELEASE};
use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World};

scenarios!(
    a_held_job_runs_once_its_runner_is_closed,
    a_held_job_of_an_earlier_engine_runs,
    a_runner_that_cannot_let_its_job_go_is_removed,
    a_job_waits_while_its_script_fails,
    a_shared_runner_holds_no_job,
    an_engine_can_stop_while_a_runner_is_closed,
    a_runner_with_a_reserved_job_is_not_scaled_down,
);

const STRICT: &str = "max_runners: 1";

/// A world whose forge holds jobs, not started yet.
fn built(mode: Mode, config: &'static str) -> World {
    let world = Setup::new(mode).config(config).build();
    world.forge().can.hold_jobs.store(true, Ordering::SeqCst);
    world
}

fn releases(world: &World) -> usize {
    let scripts = world.docker().scripts();
    scripts.iter().filter(|script| script.as_str() == RELEASE).count()
}

/// Its runner gets a job. Returns the name of the instance.
async fn take_job(world: &World) -> String {
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    world.forge().take_job(&name);
    name
}

/// Waits until the engine has read the runners `count` more times.
async fn looks(world: &World, count: usize) {
    let reads = || world.forge().control().count(ForgeOperation::Runners);
    let before = reads();
    world.until_so("more looks", |_| reads() > before + count).await;
}

/// `testTheJobIsReleasedOnceAfterItsAgentIsDisabled`, `testAJobStaysHeldWhileTheAgentIsNotConfirmedDisabled`
async fn a_held_job_runs_once_its_runner_is_closed(mode: Mode) {
    let world = built(mode, STRICT);
    let can = &world.forge().can;
    can.are_down.store(true, Ordering::SeqCst);
    let name = take_job(&world).await;
    world
        .until_so("a warning", |_| {
            world.logged("could not release the held job; retrying: down")
        })
        .await;
    can.are_down.store(false, Ordering::SeqCst);
    let before = can.closed().len();
    world
        .until_so("not confirmed", |_| can.closed().len() > before + 2)
        .await;
    assert_eq!(releases(&world), 0);
    assert_eq!(world.until_one(VmPhase::Busy).await, name);

    // The first script does not get through.
    let control = world.docker().control();
    control.fail_next(RuntimeOperation::ExecRegistration, || FakeError::new("no route").into());
    can.close_as(HeldJobState::Closed);
    world
        .until_so("released", |_| {
            world.logged("runner closed to other jobs; its job may run")
        })
        .await;
    assert!(world.logged("could not release the held job; retrying: no route"));
    assert!(can.closed().iter().all(|closed| *closed == name));
    let closed = can.closed().len();
    looks(&world, 3).await;
    assert_eq!((releases(&world), can.closed().len()), (1, closed));
    assert_eq!(world.until_one(VmPhase::Busy).await, name);
    world.stop_clean().await;
}

/// `testAnAdoptedInstanceIsReleased`
async fn a_held_job_of_an_earlier_engine_runs(mode: Mode) {
    let world = built(mode, STRICT);
    world.leave(VmPhase::Busy, |record| record.isolation = Some("strict".to_owned()));
    let world = world.restarted();
    world.forge().can.close_as(HeldJobState::Closed);
    world.forge().queue(1);
    world.forge().take_job(OLD);
    world.engine.start().await.unwrap();
    world.until_so("released", |_| releases(&world) == 1).await;
    assert_eq!(world.until_one(VmPhase::Busy).await, OLD);
    world.stop_clean().await;
}

/// `testAnAgentThatDoesNotHoldItsJobCostsTheInstance`, `testASecondJobIsNeverReleased`
async fn a_runner_that_cannot_let_its_job_go_is_removed(mode: Mode) {
    for (state, reason) in [
        (HeldJobState::Closed, "its runner did not hold the job"),
        (HeldJobState::SecondJob, "its runner was given a second job"),
    ] {
        let world = built(mode, STRICT);
        let exit = ShellResult {
            exit_code: NOT_HELD,
            ..ShellResult::default()
        };
        world.docker().respond_to(RELEASE, exit);
        world.forge().can.close_as(state);
        take_job(&world).await;
        world.until_phase(VmPhase::Busy, 0).await;
        assert!(world.logged(&format!("{reason}; deleting the instance")));
        assert_eq!(releases(&world), usize::from(state == HeldJobState::Closed));
        world.stop_clean().await;
    }
}

async fn a_job_waits_while_its_script_fails(mode: Mode) {
    let world = built(mode, STRICT);
    let exit = ShellResult {
        exit_code: 1,
        stderr: "no such file".to_owned(),
        ..ShellResult::default()
    };
    world.docker().respond_to(RELEASE, exit);
    world.forge().can.close_as(HeldJobState::Closed);
    let name = take_job(&world).await;
    world.until_so("more scripts", |_| releases(&world) > 2).await;
    assert!(world.logged("could not release the held job: exit 1: no such file"));
    assert_eq!(world.until_one(VmPhase::Busy).await, name);
    world.stop_clean().await;
}

/// `testASharedInstanceIsNotTouched`
async fn a_shared_runner_holds_no_job(mode: Mode) {
    let world = built(mode, "isolation: shared\nmax_runners: 1");
    take_job(&world).await;
    world.until_one(VmPhase::Busy).await;
    looks(&world, 3).await;
    assert_eq!(world.forge().can.closed(), [""; 0]);
    assert_eq!(releases(&world), 0);
    world.stop_clean().await;
}

async fn an_engine_can_stop_while_a_runner_is_closed(mode: Mode) {
    let world = built(mode, STRICT);
    let can = &world.forge().can;
    can.is_held.store(true, Ordering::SeqCst);
    can.close_as(HeldJobState::Closed);
    take_job(&world).await;
    can.reached.notified().await;
    let release = async {
        world
            .until_so("the stop", |_| world.logged("stopping fleet engine"))
            .await;
        can.release.notify_one();
    };
    tokio::join!(world.engine.stop(), release);
    assert_eq!(releases(&world), 0);
    world.assert_nothing_left().await;
}

/// `testAnAgentWithAReservedJobIsNotScaledDown`: the job was no demand any more, and its agent still looked idle.
async fn a_runner_with_a_reserved_job_is_not_scaled_down(mode: Mode) {
    let world = built(mode, STRICT);
    world.forge().can.refuse_removal.store(true, Ordering::SeqCst);
    let control = world.forge().control();
    control.fail_always(ForgeOperation::DeleteRunner, || FakeError::new("it has a job").into());
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    world.forge().queue(0);
    let refused = "keeping: Gitea did not remove its runner (it has a job)";
    world.until_so("a refusal", |_| world.logged(refused)).await;
    world.passes(2).await;
    assert_eq!(world.names(), [name.as_str()]);

    control.fail_after(ForgeOperation::DeleteRunner, usize::MAX, || FakeError::new("").into());
    world.until_phase(VmPhase::Ready, 0).await;
    world.stop_clean().await;
}
