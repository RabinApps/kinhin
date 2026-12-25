//! A run beside a fleet, and beside another run.

use std::sync::atomic::Ordering;

use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_domain::RuntimeId::Docker;
use kinhin_domain::{InstanceId, InstanceState};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::runtime::RuntimeOperation;

use super::super::samples::Rig;
use super::super::{BenchError, FleetLoad};
use crate::tasks::samples::lines;

const BUSY: FleetLoad = FleetLoad {
    active: 3,
    busy: 2,
    running: true,
    paused: false,
};

fn rig() -> Rig {
    Rig::new(false).only(&["boot"], &[Docker])
}

fn id(name: &str) -> InstanceId {
    rig().bench.naming.instance_id(name).unwrap()
}

// BenchmarkFleetTests: pause, drain and resume.
#[tokio::test(start_paused = true)]
async fn the_fleet_ends_its_jobs_first_and_goes_on_afterwards() {
    let mut rig = rig();
    let fleet = rig.with_fleet(BUSY);
    rig.options.confirmed = false;
    let refused = rig.run().await.unwrap_err();
    assert_eq!(refused, BenchError::FleetBusy { active: 3, busy: 1 });
    assert!(fleet.asked.lock().unwrap().is_empty());
    rig.options.confirmed = true;
    fleet.busy.store(3, Ordering::Relaxed);
    rig.run().await.unwrap();
    assert_eq!(*fleet.asked.lock().unwrap(), [true, false]);
    assert_eq!(fleet.busy.load(Ordering::Relaxed), 0);
}

#[tokio::test(start_paused = true)]
async fn a_fleet_that_nobody_wants_to_wait_for_is_only_paused() {
    let mut rig = rig();
    let fleet = rig.with_fleet(BUSY);
    rig.options.force = true;
    fleet.busy.store(100, Ordering::Relaxed);
    rig.run().await.unwrap();
    assert_eq!(*fleet.asked.lock().unwrap(), [true, false]);
    assert!(fleet.busy.load(Ordering::Relaxed) > 90);
}

#[tokio::test(start_paused = true)]
async fn a_pause_of_somebody_else_stays() {
    let mut rig = rig();
    let fleet = rig.with_fleet(FleetLoad { paused: true, ..BUSY });
    rig.run().await.unwrap();
    assert!(fleet.asked.lock().unwrap().is_empty());
}

#[tokio::test(start_paused = true)]
async fn jobs_that_do_not_end_are_not_stopped() {
    let mut rig = rig();
    let fleet = rig.with_fleet(BUSY);
    fleet.busy.store(u32::MAX, Ordering::Relaxed);
    let refused = rig.run().await.unwrap_err().to_string();
    assert_eq!(
        refused,
        "1 busy VM(s) did not finish in time; re-run with --force to benchmark anyway"
    );
    assert_eq!(*fleet.asked.lock().unwrap(), [true, false]);
    assert!(rig.guests.docker.routes().is_empty() && rig.is_clean());
}

#[tokio::test(start_paused = true)]
async fn a_fleet_that_does_not_answer_ends_the_run() {
    let mut rig = rig();
    let fleet = rig.with_fleet(BUSY);
    *fleet.refuses.lock().unwrap() = Some(true);
    let refused = rig.run().await.unwrap_err();
    assert_eq!(refused, BenchError::Fleet("not now".to_owned()));
    // Nobody knows whether it is paused now.
    assert_eq!(*fleet.asked.lock().unwrap(), [true, false]);
    *fleet.refuses.lock().unwrap() = Some(false);
    rig.options.force = true;
    rig.run().await.unwrap();
    assert!(
        lines(&rig.bench.log)
            .iter()
            .any(|line| line.starts_with("resuming the fleet failed: not now"))
    );
    fleet.refuses_load.store(true, Ordering::Relaxed);
    assert_eq!(rig.bench.fleet_load().await, None);
    let refused = rig.run().await.unwrap_err();
    assert_eq!(refused, BenchError::Fleet("no answer".to_owned()));
    let hold = super::super::hold::Hold::none();
    hold.resume(&rig.bench).await;
    assert!(rig.bench.drained(&rig.cancel).await.is_err());
}

#[tokio::test(start_paused = true)]
async fn videos_leave_the_fleet_alone() {
    let mut rig = Rig::new(false).only(&["video"], &[Docker]);
    let fleet = rig.with_fleet(BUSY);
    rig.options.confirmed = false;
    rig.run().await.unwrap();
    assert!(fleet.asked.lock().unwrap().is_empty());
}

#[tokio::test(start_paused = true)]
async fn one_machine_measures_once_at_a_time() {
    let rig = rig();
    std::fs::create_dir_all(rig.bench.lock.parent().unwrap()).unwrap();
    let held = FileLock::acquire(&*rig.os, &rig.bench.lock, IfHeld::Fail).unwrap();
    let refused = rig.run().await.unwrap_err().to_string();
    assert_eq!(
        refused,
        "a benchmark is already running (started by another kinhin on this machine)"
    );
    drop(held);
    rig.run().await.unwrap();
}

// BenchmarkRunnerTests: strays of a crashed run are removed, and nothing of the fleet is.
#[tokio::test(start_paused = true)]
async fn what_a_crash_left_behind_is_removed_and_nothing_else() {
    let rig = rig();
    let (first, second, runner) = (
        id("kinhin-bench-beef-1"),
        id("kinhin-bench-beef-2"),
        id("kinhin-a1b2c3"),
    );
    let docker = &rig.guests.docker;
    for id in [&first, &second, &runner] {
        docker.set_state(id, InstanceState::Running);
    }
    let refuse = || FakeError::new("stuck").into();
    docker.control().fail_next(RuntimeOperation::Teardown, refuse);
    rig.run().await.unwrap();
    let removed = docker.control().subjects(RuntimeOperation::Teardown);
    assert_eq!(removed, [first.as_str(), second.as_str(), "kinhin-bench-a3f1-1"]);
    let logged = lines(&rig.bench.log);
    assert!(
        logged.contains(&"removing leftover benchmark instance failed: stuck".to_owned()),
        "{logged:?}"
    );
}

/// A VM of a killed benchmark kept one of the two places of a real Mac until the next one.
#[tokio::test(start_paused = true)]
async fn a_daemon_that_starts_removes_only_what_its_own_runs_left() {
    let rig = rig();
    let docker = &rig.guests.docker;
    let (own, foreign) = (id("kinhin-bench-beef-1"), id("kinhin-bench-cafe-1"));
    for id in [&own, &foreign] {
        docker.set_state(id, InstanceState::Running);
    }
    let removed = || docker.control().subjects(RuntimeOperation::Teardown);
    rig.bench.clear_up().await;
    assert_eq!(removed(), [""; 0], "no run of this kinhin is unfinished");

    let killed = rig.bench.folder.join("bench-20261225-180000-beef");
    let kept = rig.bench.folder.join("bench-20261225-170000-0001");
    for folder in [&killed, &kept] {
        std::fs::create_dir_all(folder).unwrap();
    }
    std::fs::create_dir_all(rig.bench.lock.parent().unwrap()).unwrap();
    let held = FileLock::acquire(&*rig.os, &rig.bench.lock, IfHeld::Fail).unwrap();
    rig.bench.clear_up().await;
    assert_eq!(removed(), [""; 0], "one goes on");

    drop(held);
    rig.bench.clear_up().await;
    assert_eq!(removed(), [own.as_str()]);
    assert!(!killed.exists() && kept.exists());
}

#[tokio::test(start_paused = true)]
async fn waiting_for_the_fleet_can_be_cancelled() {
    let mut rig = rig();
    let fleet = rig.with_fleet(BUSY);
    fleet.busy.store(u32::MAX, Ordering::Relaxed);
    let ending = async { rig.cancel.cancel() };
    let (ended, ()) = tokio::join!(rig.run(), ending);
    assert_eq!(ended, Err(BenchError::Cancelled));
    assert_eq!(*fleet.asked.lock().unwrap(), [true, false]);
}
