//! Runners whose own log says whether they have worked. The engine's part of `BitbucketGuestJobsTests`.

use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::{GuestJobs, JobOutcome, JobResult, ShellResult, Timestamp, VmPhase};
use kinhin_fleet::FleetStatus;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;
use tokio::time::sleep;

use crate::capabilities::READ;
use crate::scenarios;
use crate::world::{Mode, NOW, Setup, World};

scenarios!(
    an_unused_runner_that_the_floor_needs_stays,
    an_unused_runner_that_nothing_needs_goes,
    a_worked_runner_without_room_for_another_goes_first,
    a_worked_runner_stays_until_its_replacement_is_online,
    a_worked_runner_that_no_floor_needs_goes_at_once,
    a_worked_runner_goes_at_once_during_a_pause,
    a_log_that_cannot_be_read_counts_as_a_job,
    a_runner_that_gets_another_job_stays,
    a_list_that_fails_keeps_a_worked_runner,
    an_engine_can_stop_while_a_log_is_read,
    the_log_says_how_the_job_went,
);

const ALONE: &str = "isolation: shared\nmin_runners: 1\nmax_runners: 1";
const ROOM: &str = "isolation: shared\nmin_runners: 1\nmax_runners: 2";
const DONE: &str = "deleting instance (jobs finished)";

const fn unused() -> GuestJobs {
    GuestJobs {
        ran_job: false,
        last_outcome: None,
    }
}

/// Its log tells no more of the job, and nothing records it.
const fn worked() -> GuestJobs {
    GuestJobs {
        ran_job: true,
        last_outcome: Some(JobOutcome {
            result: None,
            started_at: None,
            completed_at: None,
            steps: Vec::new(),
        }),
    }
}

/// A world whose runners are idle, not started yet.
fn built(mode: Mode, config: &'static str, log: Option<GuestJobs>) -> World {
    let world = Setup::new(mode).config(config).with_idle_runners_done().build();
    world.forge().can.read_guests.store(true, Ordering::SeqCst);
    world.forge().can.log(log);
    world
}

/// The same, started, with its first instance.
async fn started(mode: Mode, config: &'static str, log: Option<GuestJobs>) -> (World, String) {
    let world = built(mode, config, log);
    world.engine.start().await.unwrap();
    let name = world.until_one(VmPhase::Ready).await;
    (world, name)
}

fn reads(world: &World) -> usize {
    let scripts = world.docker().scripts();
    scripts.iter().filter(|script| script.starts_with(READ)).count()
}

async fn until_gone(world: &World, name: &str) {
    let is_gone = |status: &FleetStatus| status.records.iter().all(|record| record.id != name);
    world.until_so("it is gone", is_gone).await;
}

/// `testAnUnusedRunnerTheFloorNeedsStays`
async fn an_unused_runner_that_the_floor_needs_stays(mode: Mode) {
    let (world, name) = started(mode, ALONE, Some(unused())).await;
    world.until_so("three reads", |_| reads(&world) >= 3).await;
    assert!(world.docker().scripts().contains(&format!("{READ} {name}")));
    assert_eq!(world.until_one(VmPhase::Ready).await, name);
    assert_eq!(world.engine.status().records[0].retiring, None);
    world.stop_clean().await;
}

/// `testAnUnusedRunnerNothingNeedsGoes`. A job waits that it does not get, so no scale-down removes it.
async fn an_unused_runner_that_nothing_needs_goes(mode: Mode) {
    let world = built(mode, "isolation: shared\nmax_runners: 1", Some(unused()));
    world.forge().queue(1);
    world.engine.start().await.unwrap();
    let gone = "deleting instance (scale down: idle and never used)";
    world.until_so("it goes", |_| world.logged(gone)).await;
    world.engine.stop().await;
    world.assert_nothing_left().await;
}

/// `testWithNoRoomForAReplacementTheWorkedRunnerGoesFirst`
async fn a_worked_runner_without_room_for_another_goes_first(mode: Mode) {
    let (world, name) = started(mode, ALONE, Some(worked())).await;
    until_gone(&world, &name).await;
    assert!(world.logged(DONE));
    world.engine.stop().await;
    world.assert_nothing_left().await;
}

/// `testARunnerThatWorkedStaysUntilItsReplacementIsOnline`, `testAWorkedRunnerWaitsWhileItsReplacementIsStillOffline`
async fn a_worked_runner_stays_until_its_replacement_is_online(mode: Mode) {
    let world = built(mode, ROOM, Some(unused()));
    world.engine.start().await.unwrap();
    let name = world.until_one(VmPhase::Ready).await;
    world
        .until_so("online", |_| world.forge().runner_names().contains(&name))
        .await;
    // The runner of the next one does not come online by itself.
    world.runtime.registers.store(false, Ordering::SeqCst);
    world.forge().can.log(Some(worked()));
    let is_ready = |status: &FleetStatus| {
        let is_other = |record: &&kinhin_domain::VmRecord| record.id != name && record.phase == VmPhase::Ready;
        status.records.len() == 2 && status.records.iter().any(|record| is_other(&record))
    };
    world.until_so("a replacement", is_ready).await;
    let records = world.engine.status().records;
    let retiring = records.iter().find(|record| record.id == name).unwrap();
    assert_eq!(retiring.retiring, Some(true));
    world.passes(2).await;
    assert!(world.names().contains(&name));
    // One look at the log is enough.
    let count = |name: &str| {
        let scripts = world.docker().scripts();
        let read = format!("{READ} {name}");
        scripts.iter().filter(|script| **script == read).count()
    };
    let before = count(&name);

    let names = world.names();
    let other = names.iter().find(|other| **other != name).unwrap();
    world.forge().can.log(Some(unused()));
    world.forge().set_runner(other, true, false);
    until_gone(&world, &name).await;
    assert_eq!(count(&name), before);
    assert!(world.logged(DONE));
    assert_eq!(world.names(), [other.as_str()]);
    world.stop_clean().await;
}

/// `testAWorkedRunnerNoFloorNeedsGoesAtOnce`
async fn a_worked_runner_that_no_floor_needs_goes_at_once(mode: Mode) {
    let world = built(mode, "isolation: shared\nmax_runners: 2", Some(worked()));
    world.forge().queue(1);
    world.engine.start().await.unwrap();
    world.until_so("it goes", |_| world.logged(DONE)).await;
    world.engine.stop().await;
    world.assert_nothing_left().await;
}

async fn a_worked_runner_goes_at_once_during_a_pause(mode: Mode) {
    let (world, name) = started(mode, ROOM, Some(unused())).await;
    world.engine.pause();
    world.forge().can.log(Some(worked()));
    until_gone(&world, &name).await;
    assert_eq!(world.names(), [""; 0]);
    world.stop_clean().await;
}

/// `testAnUnreadableLogCountsAsFinished`: a guest that cannot be read must not hold its place for good.
async fn a_log_that_cannot_be_read_counts_as_a_job(mode: Mode) {
    let failed = ShellResult {
        exit_code: 1,
        ..ShellResult::default()
    };
    let missing = "no runner log to read; treating its job as done";
    for (log, answer, warning) in [
        (None, None, missing),
        (Some(unused()), Some(failed), missing),
        (
            Some(unused()),
            None,
            "could not read the runner's log; treating its job as done: no route",
        ),
    ] {
        let world = built(mode, ALONE, log);
        let is_cut_off = warning != missing;
        if let Some(answer) = answer {
            world.docker().respond_to(READ, answer);
        }
        world.engine.start().await.unwrap();
        world
            .until_so("a runner", |_| !world.forge().runner_names().is_empty())
            .await;
        if is_cut_off {
            let control = world.docker().control();
            control.fail_always(RuntimeOperation::ExecRegistration, || FakeError::new("no route").into());
        }
        world.until_so("it goes", |_| world.logged(DONE)).await;
        assert!(world.logged(warning));
        world.engine.stop().await;
        world.assert_nothing_left().await;
    }
}

/// It got one while its replacement was on the way.
async fn a_runner_that_gets_another_job_stays(mode: Mode) {
    let (world, name) = started(mode, ROOM, Some(unused())).await;
    world.runtime.registers.store(false, Ordering::SeqCst);
    world.forge().can.log(Some(worked()));
    let is_retiring = |status: &FleetStatus| status.records.iter().any(|record| record.retiring == Some(true));
    world.until_so("it retires", is_retiring).await;
    world.forge().set_runner(&name, true, true);
    let is_busy = |status: &FleetStatus| {
        let mut records = status.records.iter();
        records.any(|record| record.id == name && record.phase == VmPhase::Busy)
    };
    world.until_so("it works", is_busy).await;
    world.passes(2).await;
    assert!(world.names().contains(&name));
    // The log is read again after that job.
    let before = reads(&world);
    world.forge().set_runner(&name, true, false);
    world.until_so("another read", |_| reads(&world) > before).await;
    world.stop_clean().await;
}

/// Another runner is there already, but the forge does not say so.
async fn a_list_that_fails_keeps_a_worked_runner(mode: Mode) {
    let world = built(
        mode,
        "isolation: shared\nmin_runners: 2\nmax_runners: 2",
        Some(worked()),
    );
    let control = world.docker().control();
    world.engine.start().await.unwrap();
    world.until_phase(VmPhase::Ready, 2).await;
    let mut parked = control.park_next(RuntimeOperation::ExecRegistration);
    parked.reached().await;
    // No list is so new any more that it would be used again.
    let runners = world.forge().control();
    runners.fail_always(ForgeOperation::Runners, || FakeError::new("down").into());
    sleep(Duration::from_secs(if mode == Mode::Paused { 10 } else { 0 }) + Duration::from_millis(5)).await;
    parked.release();
    let is_retiring = |status: &FleetStatus| status.records.iter().any(|record| record.retiring == Some(true));
    world.until_so("it retires", is_retiring).await;
    world
        .until_so("a warning", |_| {
            world.logged("Gitea runner list failed; retrying: down")
        })
        .await;
    runners.fail_after(ForgeOperation::Runners, usize::MAX, || FakeError::new("").into());
    world.until_so("it goes", |_| world.logged(DONE)).await;
    world.engine.stop().await;
    // An instance that went while no list could be read left its runner to the sweep.
    assert_eq!(world.names(), [""; 0]);
}

async fn an_engine_can_stop_while_a_log_is_read(mode: Mode) {
    let (world, _) = started(mode, ALONE, Some(worked())).await;
    world
        .until_so("a runner", |_| !world.forge().runner_names().is_empty())
        .await;
    let mut parked = world.docker().control().park_next(RuntimeOperation::ExecRegistration);
    parked.reached().await;
    world.engine.stop().await;
    assert!(!world.logged(DONE));
    world.assert_nothing_left().await;
}

async fn the_log_says_how_the_job_went(mode: Mode) {
    let config = "isolation: shared\nmin_runners: 1\nmax_runners: 1\neta: {enabled: true, min_samples: 1}";
    let world = built(mode, config, Some(unused()));
    world.engine.start().await.unwrap();
    let name = world.until_one(VmPhase::Ready).await;
    world.forge().queue(1);
    world.forge().take_job(&name);
    world.until_one(VmPhase::Busy).await;
    let at = |seconds: f64| Some(Timestamp::from_unix_seconds(NOW + seconds).unwrap());
    world.forge().can.log(Some(GuestJobs {
        ran_job: true,
        last_outcome: Some(JobOutcome {
            result: Some(JobResult::Success),
            started_at: at(-60.0),
            completed_at: at(0.0),
            steps: Vec::new(),
        }),
    }));
    world.engine.pause();
    world.forge().finish_job(&name, false);
    world.until_so("it goes", |_| world.logged(DONE)).await;
    world.engine.stop().await;
    assert_eq!(world.forge().control().count(ForgeOperation::JobOutcome), 0);
    let estimate = world.engine.eta_status().await.estimate.unwrap();
    assert!((estimate.mean_seconds - 60.0).abs() < 0.01);
}

/// With the clock that jumps: the replacement never comes online. `awaitsReplacement`'s time limit.
#[tokio::test(start_paused = true)]
async fn a_worked_runner_does_not_wait_for_ever() {
    let (world, name) = started(Mode::Paused, ROOM, Some(unused())).await;
    world.runtime.registers.store(false, Ordering::SeqCst);
    world.forge().can.log(Some(worked()));
    until_gone(&world, &name).await;
    assert!(world.logged("no replacement came online in "));
    world.engine.stop().await;
    world.assert_nothing_left().await;
}
