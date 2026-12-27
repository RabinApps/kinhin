//! When the work of an instance counts as done, and when it counts as lost. `WatchdogTests`,
//! `ForgeRunnerRecordLifecycleTests`, `UnlistedRunnerWatchTests`.

use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::{InstanceNaming, InstanceState, VmPhase};
use kinhin_fleet::FleetStatus;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;
use tokio::time::{Instant, sleep};

use crate::scenarios;
use crate::world::{Mode, Setup, World};

scenarios!(
    a_shared_runner_is_done_after_a_while_without_a_job,
    a_forge_that_goes_down_removes_nothing,
    an_instance_that_dies_is_removed,
    an_instance_nobody_can_ask_about_stays,
    a_server_without_a_runner_list_shows_when_nothing_runs,
    a_runner_the_forge_takes_away_is_done,
    a_runner_that_deregisters_is_done,
    a_job_that_ended_is_not_shown_any_more,
    a_late_answer_does_not_show_an_ended_job_again,
    a_late_answer_does_not_show_the_job_of_an_instance_that_goes,
    a_forge_that_does_not_answer_changes_nothing_about_its_jobs,
);

const SHARED: &str = "isolation: shared\nmax_runners: 1";

fn failure() -> FakeError {
    FakeError::new("down")
}

async fn started(setup: Setup) -> (World, String) {
    let world = setup.start().await;
    world.forge().queue(1);
    world.engine.poll_now();
    let name = world.until_one(VmPhase::Ready).await;
    (world, name)
}

async fn a_shared_runner_is_done_after_a_while_without_a_job(mode: Mode) {
    let setup = Setup::new(mode).config(SHARED);
    let (world, name) = started(setup.with_idle_runners_done()).await;
    world.forge().take_job(&name);
    world.until_one(VmPhase::Busy).await;
    // Nobody but the watch removes it.
    world.engine.pause();
    let finished = Instant::now();
    world.forge().finish_job(&name, false);
    world.until_phase(VmPhase::Ready, 0).await;
    if mode == Mode::Paused {
        assert!(finished.elapsed() >= Duration::from_secs(30));
    }
    assert!(world.logged("deleting instance (jobs finished)"));
    world.stop_clean().await;
}

/// `DeregisteredSlotWatchTests` and `GitHubRunnersFinishedTests`: a runner seen at work, one whose job only the
/// forge knows, one nobody saw at all, and one that vanished.
async fn a_runner_that_deregisters_is_done(mode: Mode) {
    for (is_busy, is_reported, is_seen, reason) in [
        (true, false, true, "jobs finished"),
        (false, true, true, "jobs finished"),
        (false, true, false, "jobs finished"),
        (false, false, true, "runners vanished"),
    ] {
        let world = Setup::new(mode).config(SHARED).build();
        world.forge().deregisters.store(true, Ordering::SeqCst);
        world.runtime.registers.store(is_seen, Ordering::SeqCst);
        world.engine.start().await.unwrap();
        world.forge().queue(1);
        world.engine.poll_now();
        let name = world.until_one(VmPhase::Ready).await;
        // The watch has to see it before it leaves.
        let lists = || world.forge().control().count(ForgeOperation::Runners);
        let before = lists();
        world.until_so("some lists", |_| lists() > before + 3).await;
        if is_busy {
            world.forge().take_job(&name);
            world.until_one(VmPhase::Busy).await;
        }
        world.engine.pause();
        if is_reported {
            world.forge().fake().report_finished(&name);
        }
        world.forge().finish_job(&name, true);
        world.until_phase(VmPhase::Ready, 0).await;
        assert!(world.logged(&format!("deleting instance ({reason})")), "{reason}");
        world.stop_clean().await;
    }
}

async fn a_forge_that_goes_down_removes_nothing(mode: Mode) {
    let setup = Setup::new(mode).config(SHARED);
    let (world, name) = started(setup.with_idle_runners_done()).await;
    let control = world.forge().control();
    // The usual list still comes, but nothing confirms it.
    control.fail_always(ForgeOperation::Runners, || failure().into());
    world
        .until_so("a failure", |_| {
            world.logged("Gitea runner list failed; retrying: down")
        })
        .await;
    world.forge().queue(0);
    world.passes(3).await;
    assert!(world.logged("holding scale-down: the runner list failed (down)"));
    assert_eq!(world.names(), [name]);
    control.fail_after(ForgeOperation::Runners, usize::MAX, || failure().into());
    world.until_phase(VmPhase::Ready, 0).await;
    world.stop_clean().await;
}

/// `WatchdogTests.testVanishedInstanceIsCleanedUpInsteadOfWaitingForTheDeadline`, `testStoppedInstanceIsCleanedUp`, while it waits and while it works.
async fn an_instance_that_dies_is_removed(mode: Mode) {
    for (state, reason) in [(InstanceState::Stopped, "stopped"), (InstanceState::Gone, "gone")] {
        for is_busy in [false, true] {
            let (world, name) = started(Setup::new(mode).config(SHARED)).await;
            if is_busy {
                world.forge().take_job(&name);
                world.until_one(VmPhase::Busy).await;
            } else {
                world.engine.pause();
            }
            let id = InstanceNaming::default().existing_instance_id(&name).unwrap();
            world.docker().set_state(&id, state);
            world.until_phase(VmPhase::Ready, 0).await;
            assert!(
                world.logged(&format!("deleting instance (instance {reason})")),
                "{state:?} {is_busy}"
            );
            world.stop_clean().await;
        }
    }
}

/// `WatchdogTests.testAnUnanswerableRuntimeDoesNotReadAsGone`
async fn an_instance_nobody_can_ask_about_stays(mode: Mode) {
    let (world, name) = started(Setup::new(mode).config(SHARED)).await;
    world.engine.pause();
    let control = world.docker().control();
    let asked = control.count(RuntimeOperation::List);
    world
        .until_so("a good answer", |_| control.count(RuntimeOperation::List) > asked + 2)
        .await;
    control.fail_always(RuntimeOperation::List, || failure().into());
    let asked = control.count(RuntimeOperation::List);
    world
        .until_so("many failures", |_| control.count(RuntimeOperation::List) > asked + 5)
        .await;
    assert!(world.logged("could not check whether the instance is alive: down"));
    assert_eq!(world.names(), [name]);
    world.engine.stop().await;
    assert_eq!(world.names(), [""; 0]);
}

/// `UnlistedRunnerWatchTests`: the runner counts as busy while anything runs in the scope.
async fn a_server_without_a_runner_list_shows_when_nothing_runs(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).with_idle_runners_done().build();
    world.forge().hide_runners();
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    world.engine.poll_now();
    let name = world.until_one(VmPhase::Ready).await;
    world.forge().take_job("somebody-else");
    world.until_one(VmPhase::Busy).await;
    world.forge().finish_job("somebody-else", true);
    world.until_phase(VmPhase::Ready, 0).await;
    world.forge().remove_runner(&name);
    world.stop_clean().await;
}

async fn a_runner_the_forge_takes_away_is_done(mode: Mode) {
    let (world, name) = started(Setup::new(mode).config("max_runners: 1")).await;
    world.engine.pause();
    world.forge().retire(&name);
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("deleting instance (jobs finished)"));
    world.stop_clean().await;
}

/// Swift shows it until the running jobs are read again.
async fn a_job_that_ended_is_not_shown_any_more(mode: Mode) {
    for is_one_job in [false, true] {
        let config = if is_one_job { "max_runners: 1" } else { SHARED };
        let world = Setup::new(mode).config(config).start().await;
        let name = world.until_busy().await;
        // Another job waits, so the instance is not removed for want of work.
        world.forge().queue(usize::from(!is_one_job));
        // A pass that still saw an empty queue must not decide after the end of the job.
        world.passes(1).await;
        // Nobody says any more what runs.
        world
            .forge()
            .control()
            .fail_always(ForgeOperation::RunningJobs, || failure().into());
        world.runtime.teardowns.are_held.store(true, Ordering::SeqCst);
        world.forge().finish_job(&name, is_one_job);
        let phase = if is_one_job { VmPhase::Deleting } else { VmPhase::Ready };
        world.until_one(phase).await;
        let record = world.engine.status().records.remove(0);
        assert_eq!((record.job, record.running_jobs), (None, None), "{is_one_job}");
        assert_eq!(record.unattributed_reason, None);
        world.runtime.teardowns.are_held.store(false, Ordering::SeqCst);
        world.runtime.teardowns.release.notify_one();
        world.stop_clean().await;
    }
}

async fn a_late_answer_does_not_show_an_ended_job_again(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    let name = world.until_busy().await;
    // Another job waits, so the instance stays.
    world.forge().queue(1);
    let mut call = world.forge().control().park_next(ForgeOperation::RunningJobs);
    world.engine.poll_now();
    call.reached().await;
    // The server had read its jobs before this one ended.
    world.forge().set_runner(&name, true, false);
    world.until_one(VmPhase::Ready).await;
    // The look is over when the next one asks.
    let mut next = world.forge().control().park_next(ForgeOperation::RunningJobs);
    call.release();
    world.engine.poll_now();
    next.reached().await;
    let job = world
        .engine
        .status()
        .records
        .iter()
        .find_map(|record| record.job.clone());
    assert_eq!(job, None);
    next.release();
    world.engine.stop().await;
}

/// The answer comes when the job is just gone from the record, and the instance is about to be removed.
async fn a_late_answer_does_not_show_the_job_of_an_instance_that_goes(mode: Mode) {
    let world = Setup::new(mode).config("max_runners: 1").start().await;
    let name = world.until_busy().await;
    let mut call = world.forge().control().park_next(ForgeOperation::RunningJobs);
    world.engine.poll_now();
    call.reached().await;
    world.runtime.teardowns.are_held.store(true, Ordering::SeqCst);
    // The server had read its jobs before this one ended.
    world.forge().remove_runner(&name);
    let shows_none = |status: &FleetStatus| status.records.iter().all(|record| record.job.is_none());
    world.until_so("no job", shows_none).await;
    // Only this answer comes. The next looks get none.
    world
        .forge()
        .control()
        .fail_after(ForgeOperation::RunningJobs, 1, || failure().into());
    call.release();
    world.until_one(VmPhase::Deleting).await;
    // By then the look is over.
    world.passes(1).await;
    assert!(shows_none(&world.engine.status()));
    world.runtime.teardowns.are_held.store(false, Ordering::SeqCst);
    world.runtime.teardowns.release.notify_one();
    world.stop_clean().await;
}

/// `SpawnBackoffEngineTests.testRegistrationTimeoutsCountTowardTheBackoff`
#[tokio::test(start_paused = true)]
async fn a_runner_that_never_comes_online_ends_its_instance() {
    let world = Setup::new(Mode::Paused).config(SHARED).build();
    world.runtime.registers.store(false, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let first = world.until_one(VmPhase::Ready).await;
    let start = Instant::now();
    world
        .until_so("another one", |status| {
            status.records.iter().any(|record| record.id != first)
        })
        .await;
    // The boot timeout is longer than the two minutes a registration may take.
    assert!(start.elapsed() >= Duration::from_mins(5), "{:?}", start.elapsed());
    assert!(world.logged("deleting instance (registration timeout)"));
    let alert = world.until_alert("spawn-backoff").await;
    assert!(alert.ends_with("runner did not register within timeout"), "{alert}");
    // One that does is all it takes.
    world.runtime.registers.store(true, Ordering::SeqCst);
    world
        .until_so("no alert", |_| world.alert("spawn-backoff").is_none())
        .await;
    world.stop_clean().await;
}

/// An instance on a forge that removes its runners after a job and needs `search_seconds` to search for finished ones.
/// No list shows its runner yet.
async fn unlisted(search_seconds: u64) -> (World, String) {
    let world = Setup::new(Mode::Paused).config(SHARED).build();
    world.forge().deregisters.store(true, Ordering::SeqCst);
    world.forge().search_seconds.store(search_seconds, Ordering::SeqCst);
    world.runtime.registers.store(false, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    world.engine.pause();
    (world, name)
}

/// `FinishedLookupPaceTests.testARunnerThatNeverRegistersIsSearchedForAFewTimes`. GitHub's budget is gone after some
/// hundred searches.
#[tokio::test(start_paused = true)]
async fn a_runner_that_never_comes_is_searched_for_a_few_times() {
    let (world, _) = unlisted(1).await;
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("deleting instance (registration timeout)"));
    assert_eq!(world.forge().searches.load(Ordering::SeqCst), 7);
    world.stop_clean().await;
}

/// `FinishedLookupPaceTests.testALookupDoesNotHideAShortJob`
#[tokio::test(start_paused = true)]
async fn a_search_does_not_hide_a_short_job() {
    let (world, name) = unlisted(30).await;
    let start = Instant::now();
    sleep(Duration::from_secs(3)).await;
    world.forge().start_job(&name);
    sleep(Duration::from_secs(20)).await;
    world.forge().finish_job(&name, true);
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(world.logged("deleting instance (jobs finished)"));
    assert!(start.elapsed() < Duration::from_mins(1), "{:?}", start.elapsed());
    world.stop_clean().await;
}

/// `ForgeRunnerRecordLifecycleTests.testASlotListedButNeverOnlineDoesNotTearDownTheVMForTheSlotsThatDid`
#[tokio::test(start_paused = true)]
async fn an_instance_goes_on_without_a_runner_that_never_came() {
    let world = Setup::new(Mode::Paused)
        .config("isolation: shared\nmax_runners: 1\nrunners_per_vm: 2")
        .start()
        .await;
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    world.forge().take_job(&format!("{name}-r1"));
    world.forge().set_runner(&format!("{name}-r2"), false, false);
    // Watched again from here on, `-r2` has never been online.
    world.engine.detach().await;
    let world = world.restarted();
    world.engine.start().await.unwrap();
    let text = "1 runner never came online; keeping the instance for the other 1";
    world.until_so("a warning", |_| world.logged(text)).await;
    assert_eq!(world.until_one(VmPhase::Busy).await, name);
    world.forge().finish_job(&format!("{name}-r1"), false);
    world.until_phase(VmPhase::Ready, 0).await;
    world.stop_clean().await;
}

#[tokio::test(start_paused = true)]
async fn no_instance_is_watched_for_ever() {
    let (world, name) = started(Setup::new(Mode::Paused).config(SHARED)).await;
    world.forge().take_job(&name);
    let start = Instant::now();
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(start.elapsed() >= Duration::from_hours(5));
    assert!(world.logged("deleting instance (timeout)"));
    world.stop_clean().await;
}

/// The engine asks the forge once more before it acts on an old list; when that fails, the idle time starts again.
#[tokio::test(start_paused = true)]
async fn an_unanswered_question_is_asked_again() {
    let mut setup = Setup::new(Mode::Paused).config(SHARED).with_idle_runners_done();
    setup.timings.runner_list = Duration::from_secs(20);
    let (world, name) = started(setup).await;
    world.engine.pause();
    let control = world.forge().control();
    // The watch reads the list at 0, 20 and 40 s, sees the idle runner from 20 s on, and asks at 50 s.
    sleep(Duration::from_secs(45)).await;
    control.fail_next(ForgeOperation::Runners, || failure().into());
    let start = Instant::now();
    world.until_phase(VmPhase::Ready, 0).await;
    assert!(start.elapsed() >= Duration::from_secs(30), "{:?}", start.elapsed());
    assert!(world.logged("Gitea runner list failed; retrying: down"));
    assert_eq!(world.docker().control().subjects(RuntimeOperation::Teardown), [name]);
    world.stop_clean().await;
}

/// A list that comes when the instance is being removed already does not bring it back.
#[tokio::test(start_paused = true)]
async fn a_late_list_changes_nothing() {
    let (world, name) = started(Setup::new(Mode::Paused).config(SHARED)).await;
    sleep(Duration::from_secs(1)).await;
    // The next to ask is the watch.
    let mut call = world.forge().control().park_next(ForgeOperation::Runners);
    call.reached().await;
    world.forge().queue(0);
    world.engine.poll_now();
    world.until_one(VmPhase::Deleting).await;
    call.release();
    world.until_phase(VmPhase::Ready, 0).await;
    let phases = |world: &World| world.docker().control().subjects(RuntimeOperation::Teardown);
    assert_eq!(phases(&world), [name]);
    world.stop_clean().await;
}

/// The answer of one account says nothing about the jobs of another.
async fn a_forge_that_does_not_answer_changes_nothing_about_its_jobs(mode: Mode) {
    let setup = Setup::new(mode).accounts(&[("main", "acme/api"), ("other", "acme/web")]);
    let world = setup.config(SHARED).start().await;
    let name = world.until_busy().await;
    let control = world.account("main").control();
    control.fail_always(ForgeOperation::RunningJobs, || failure().into());
    world.passes(3).await;
    assert!(control.count(ForgeOperation::RunningJobs) > 1);
    let record = world.engine.status().records.remove(0);
    assert_eq!((record.id, record.job.as_deref()), (name, Some("job 0")));
    world.stop_clean().await;
}
