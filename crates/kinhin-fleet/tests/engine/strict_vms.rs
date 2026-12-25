//! Several strict runners in one macOS VM: `StrictSharedGuestTests`.

use std::time::Duration;

use kinhin_domain::{HostOs, InstanceState, RuntimeId, ShellResult, VmPhase};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::runtime::REMOVES;
use crate::scenarios;
use crate::world::{Mode, OLD, Setup, World, old};

scenarios!(
    a_finished_runner_goes_while_the_other_works,
    a_vm_goes_when_a_finished_runner_cannot,
    an_engine_that_stops_meanwhile_counts_no_failure,
    an_old_list_removes_nobody,
    a_runner_that_finished_before_a_restart_goes_too,
    a_linux_vm_gets_one_runner,
    a_vm_that_is_shared_by_too_many_is_retired,
);

const TART: &str = "runtimes: {default: tart}\nimage: base\nrunners_per_vm: 2\nmax_runners: 1";

fn setup(mode: Mode) -> Setup {
    Setup::new(mode)
        .tart(TART)
        .quick(|timings| timings.unlisted = Duration::from_millis(100))
}

/// A VM whose two runners have a job each.
async fn both_busy(mode: Mode) -> (World, [String; 2]) {
    let world = setup(mode).build();
    world.forge().fake().set_limited_to_one_job(Some(true));
    world.engine.start().await.unwrap();
    world.forge().queue(2);
    let name = world.until_one(VmPhase::Ready).await;
    let runners = [1, 2].map(|index| format!("{name}-r{index}"));
    for runner in &runners {
        world.forge().take_job(runner);
    }
    world.until_one(VmPhase::Busy).await;
    // Nothing else is to start or to end one.
    world.engine.pause();
    (world, runners)
}

/// The numbers of the runners that were to be removed.
fn removals(world: &World) -> Vec<String> {
    let scripts = world.tart().fake.scripts();
    let numbers = scripts.iter().filter_map(|script| script.strip_prefix(REMOVES));
    numbers.map(str::to_owned).collect()
}

async fn until_removals(world: &World, count: usize) {
    world.until_so("removals", |_| removals(world).len() >= count).await;
}

/// Waits until the forge was asked for its runners this many more times.
async fn until_lists(world: &World, count: usize) {
    let lists = || world.forge().control().count(ForgeOperation::Runners);
    let before = lists();
    world.until_so("more lists", |_| lists() > before + count).await;
}

// testAFinishedRunnersUserIsRemovedWhileTheSiblingKeepsWorking
async fn a_finished_runner_goes_while_the_other_works(mode: Mode) {
    let (world, [first, second]) = both_busy(mode).await;
    let status = world.engine.status();
    let record = &status.records[0];
    assert_eq!((record.runners, record.isolation.as_deref()), (Some(2), Some("strict")));
    // One VM, and its two runners.
    assert_eq!((status.capacity_cap, status.job_capacity), (1, 2));
    assert_eq!(removals(&world), [""; 0]);
    world.forge().finish_job(&second, true);
    let removed = format!("removed the user of finished runner {second}");
    world.until_so("a removal", |_| world.logged(&removed)).await;
    until_lists(&world, 3).await;
    assert_eq!(removals(&world), ["2"]);
    assert_eq!(world.until_one(VmPhase::Busy).await, record.id);
    // With the last one goes the VM, so nobody removes its user.
    world.forge().finish_job(&first, true);
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("deleting instance (jobs finished)"));
    assert_eq!(removals(&world).len(), 1);
    world.stop_clean().await;
}

// testAUserThatCannotBeRemovedDeletesTheVM
async fn a_vm_goes_when_a_finished_runner_cannot(mode: Mode) {
    let (world, [first, _]) = both_busy(mode).await;
    let vm = &world.tart().fake;
    let failed = ShellResult {
        exit_code: 1,
        stderr: "it lives".to_owned(),
        ..ShellResult::default()
    };
    vm.respond_to(REMOVES, failed);
    let control = vm.control();
    control.fail_next(RuntimeOperation::ExecRegistration, || FakeError::new("no ssh").into());
    world.forge().finish_job(&first, true);
    world.until_phase(VmPhase::Ready, 0).await;
    let warned = |why: &str| world.logged(&format!("could not remove the user of {first}: {why}"));
    assert!(warned("no ssh") && warned("exit 1: it lives"));
    // The first try did not reach the VM.
    assert_eq!(removals(&world).len(), 2);
    assert!(world.logged(&format!("the user of {first} cannot be removed; deleting the VM")));
    assert!(world.logged("deleting instance (a finished runner's user could not be removed)"));
    world.stop_clean().await;
}

// testACancelledReapDoesNotCountAsAFailureAndDeleteTheVM
async fn an_engine_that_stops_meanwhile_counts_no_failure(mode: Mode) {
    let (world, [first, second]) = both_busy(mode).await;
    let mut parked = world
        .tart()
        .fake
        .control()
        .park_next(RuntimeOperation::ExecRegistration);
    world.forge().finish_job(&first, true);
    parked.reached().await;
    world.engine.stop().await;
    assert!(!world.logged("could not remove the user"));
    drop(parked);
    world.forge().remove_runner(&second);
}

// testAStaleListNeverRemovesARunnersUser
async fn an_old_list_removes_nobody(mode: Mode) {
    let (world, [first, _]) = both_busy(mode).await;
    // The usual list lacks a runner, and the forge does not answer when it is asked about that.
    let control = world.forge().control();
    control.fail_after(ForgeOperation::Runners, 1, || FakeError::new("down").into());
    world.forge().finish_job(&first, true);
    until_lists(&world, 3).await;
    assert_eq!(removals(&world), [""; 0]);
    // It was there all the time.
    world.forge().set_runner(&first, true, true);
    control.fail_after(ForgeOperation::Runners, usize::MAX, || FakeError::new("never").into());
    until_lists(&world, 3).await;
    assert_eq!(removals(&world), [""; 0]);
    world.engine.stop().await;
}

/// Leaves a busy VM of an earlier engine with this many runners, of which the first is at work.
fn leave_shared(world: &World, runners: i64, phase: VmPhase) {
    world.tart().fake.set_state(&old(), InstanceState::Running);
    world.leave(phase, |record| {
        record.set_runtime_id(Some(RuntimeId::Tart));
        record.isolation = Some("strict".to_owned());
        record.softnet = Some(true);
        record.runners = Some(runners);
    });
    world.docker().set_state(&old(), InstanceState::Gone);
    world.forge().fake().set_limited_to_one_job(Some(true));
    world
        .forge()
        .set_runner(&format!("{OLD}-r1"), true, phase == VmPhase::Busy);
}

// testAfterARestartTheUserOfARunnerThatFinishedMeanwhileIsRemoved, testARunnerNoListEverShowedIsReapedOnceItsGraceIsOver
async fn a_runner_that_finished_before_a_restart_goes_too(mode: Mode) {
    let world = setup(mode).build();
    leave_shared(&world, 2, VmPhase::Busy);
    let world = world.restarted();
    let began = tokio::time::Instant::now();
    world.engine.start().await.unwrap();
    until_removals(&world, 1).await;
    if mode == Mode::Paused {
        assert!(began.elapsed() >= Duration::from_mins(1));
    }
    assert_eq!(removals(&world), ["2"]);
    assert_eq!(world.until_one(VmPhase::Busy).await, OLD);
    world.engine.pause();
    world.forge().finish_job(&format!("{OLD}-r1"), true);
    world.until_phase(VmPhase::Ready, 0).await;
    world.stop_clean().await;
}

// testOnlyAMacOSTartVMIsShared, testASharedLinuxVMIsRetiredUnderStrict
async fn a_linux_vm_gets_one_runner(mode: Mode) {
    for (guest, is_told) in [(Some(HostOs::Linux), true), (None, false)] {
        let world = setup(mode).build();
        *world.tart().guest.lock().unwrap() = guest;
        world.forge().fake().set_limited_to_one_job(Some(true));
        world.engine.start().await.unwrap();
        world.forge().queue(2);
        world.until_one(VmPhase::Ready).await;
        world.passes(3).await;
        let status = world.engine.status();
        assert_eq!((status.records[0].runners, status.job_capacity), (Some(1), 1));
        let note = "base is a Linux image: strict keeps one runner in each of its VMs";
        let log = world.log.recent(5_000);
        let count = log.iter().filter(|entry| entry.message == note).count();
        assert_eq!(count, usize::from(is_told));
        world.forge().queue(0);
        world.stop_clean().await;
    }
}

// testAnInstanceBuiltWithMoreRunnersThanTheKeyNowAllowsIsRetired
async fn a_vm_that_is_shared_by_too_many_is_retired(mode: Mode) {
    let world = setup(mode).build();
    leave_shared(&world, 3, VmPhase::Ready);
    let world = world.restarted();
    world.engine.start().await.unwrap();
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("deleting instance (isolation: built with less than its jobs need)"));
    world.stop_clean().await;
}
