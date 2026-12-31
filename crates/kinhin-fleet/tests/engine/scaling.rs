//! Instances follow the queue. `FleetEdgeTests`, `FleetEngineTests`, `QueueAttributionTests`.

use std::collections::BTreeMap;
use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::{ForgeRateLimit, Timestamp, VmPhase};
use kinhin_plan::cadence::Slowdown;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;

use crate::scenarios;
use crate::world::{Mode, NOW, Setup};

const SHARED: &str = "isolation: shared\nmax_runners: 4";

scenarios!(
    every_job_gets_an_instance_and_leaves_none,
    an_idle_instance_is_removed_when_its_job_is_gone,
    a_runner_that_took_the_job_is_kept,
    a_pause_starts_nothing_and_a_resume_does,
    a_pause_ends_by_itself_when_nothing_waits,
    a_pause_without_instances_goes_on_while_jobs_wait,
    a_queue_that_cannot_be_read_removes_nothing,
    a_full_disk_holds_new_instances_back,
    a_refused_account_gets_nothing_and_shows_its_jobs,
    the_status_shows_the_jobs_of_an_organization,
    a_floor_of_idle_runners_is_kept,
);

/// Strict instances: one job each, and the server removes the runner.
async fn every_job_gets_an_instance_and_leaves_none(mode: Mode) {
    let world = Setup::new(mode).config("max_runners: 2").start().await;
    assert_eq!(world.engine.status().forges.len(), 1);
    world.forge().queue(3);
    world.engine.poll_now();
    let names = world.until_phase(VmPhase::Ready, 2).await;
    let status = world.engine.status();
    assert_eq!((status.desired, status.capacity_cap, status.job_capacity), (2, 2, 2));
    let record = &status.records[0];
    assert_eq!(record.isolation.as_deref(), Some("strict"));
    assert_eq!(
        (record.sandbox, record.runner_sudo, record.softnet),
        (Some(false), Some(false), Some(false))
    );
    assert!(record.cpus.is_some() && record.memory_gb.is_some());
    world
        .until_so("the same file", |status| world.stored() == status.records)
        .await;

    for name in &names {
        world.forge().take_job(name);
    }
    world.until_phase(VmPhase::Busy, 2).await;
    world.forge().finish_job(&names[0], true);
    // Its place goes to the third job.
    world
        .until_so("a new instance", |status| {
            let is_new = |id: &String| !names.contains(id);
            status.records.len() == 2
                && status
                    .records
                    .iter()
                    .any(|record| is_new(&record.id) && record.phase == VmPhase::Ready)
        })
        .await;
    let last = world.names().into_iter().find(|name| !names.contains(name)).unwrap();
    world.forge().take_job(&last);
    // A pass that read the queue before that would start an instance for this job too, if the job were over by the time it
    // plans. While both instances are busy there is no room for one.
    world.passes(1).await;
    for name in [&names[1], &last] {
        world.forge().finish_job(name, true);
    }
    world.until_phase(VmPhase::Ready, 0).await;
    world.assert_nothing_left().await;
    world.stop_clean().await;
}

async fn an_idle_instance_is_removed_when_its_job_is_gone(mode: Mode) {
    let world = Setup::new(mode).config("isolation: shared\nvm: {}").start().await;
    world.forge().queue(1);
    world.engine.poll_now();
    let name = world.until_one(VmPhase::Ready).await;
    // Registered by hand, its name begins like that of a runner of this instance.
    world.forge().set_runner(&format!("{name}-mine"), true, false);
    world.forge().queue(0);
    world.until_phase(VmPhase::Ready, 0).await;
    assert_eq!(world.forge().runner_names(), [format!("{name}-mine")]);
    assert_eq!(world.docker().control().subjects(RuntimeOperation::Teardown), [name]);
    world.engine.stop().await;
}

async fn a_runner_that_took_the_job_is_kept(mode: Mode) {
    // The watch reads an old list for so long that only the scale-down can see the job.
    let mut setup = Setup::new(mode).config(SHARED);
    setup.timings.runner_list = Duration::from_hours(100);
    let world = setup.start().await;
    world.forge().queue(1);
    world.engine.poll_now();
    let name = world.until_one(VmPhase::Ready).await;
    world.forge().take_job(&name);
    world.engine.poll_now();
    world.until_one(VmPhase::Busy).await;
    world.passes(2).await;
    assert_eq!(world.names(), [name]);
    world.stop_clean().await;
}

async fn a_pause_starts_nothing_and_a_resume_does(mode: Mode) {
    let world = Setup::new(mode)
        .config("isolation: shared\nmax_runners: 1\nauto_resume: false")
        .start()
        .await;
    world.engine.pause();
    world.forge().queue(1);
    let polls = world.forge().control().count(ForgeOperation::QueuedJobs);
    let updated = world.engine.status().updated_at;
    world
        .until_so("a pass", |status| {
            status.updated_at > updated && status.current_poll_interval.is_some()
        })
        .await;
    let status = world.engine.status();
    assert!(status.paused && status.records.is_empty());
    assert!(
        world.forge().control().count(ForgeOperation::QueuedJobs) <= polls + 1,
        "nobody looks"
    );

    world.engine.resume();
    let name = world.until_one(VmPhase::Ready).await;
    world.forge().take_job(&name);
    world.until_so("a job", |status| status.records[0].job.is_some()).await;
    // A pause leaves the job alone, but does not show what it is.
    world.engine.pause();
    world.engine.poll_now();
    world.until_so("no job", |status| status.records[0].job.is_none()).await;
    assert_eq!(world.names(), [name]);
    world.stop_clean().await;
}

/// `FleetEdgeTests.testAutoResumeReleasesOnlyWhenTheQueueDrains`, `testAutoResumeNeverReleasesOnAForgeOutage`
async fn a_pause_ends_by_itself_when_nothing_waits(mode: Mode) {
    let world = Setup::new(mode)
        .config("isolation: shared\nmax_runners: 1\nauto_resume: true")
        .start()
        .await;
    let forge = world.forge();
    forge.queue(1);
    world.engine.poll_now();
    let name = world.until_one(VmPhase::Ready).await;
    forge.take_job(&name);
    world.until_one(VmPhase::Busy).await;
    forge.queue(2);
    world.engine.pause();
    world.passes(2).await;
    let status = world.engine.status();
    assert!(status.paused);
    assert_eq!(status.queue_by_forge, BTreeMap::from([("main".to_owned(), 2)]));
    assert_eq!(status.records.len(), 1);
    assert_eq!(status.records[0].job.as_deref(), Some("job 0"));

    // An outage is not an empty queue.
    forge
        .control()
        .fail_always(ForgeOperation::QueuedJobs, || FakeError::new("down").into());
    world.until_alert("queue:main").await;
    forge.queue(0);
    world.passes(1).await;
    assert!(world.engine.status().paused);
    forge
        .control()
        .fail_after(ForgeOperation::QueuedJobs, usize::MAX, || FakeError::new("down").into());
    world.until_so("resumed", |status| !status.paused).await;
    world.stop_clean().await;
}

async fn a_pause_without_instances_goes_on_while_jobs_wait(mode: Mode) {
    let world = Setup::new(mode).config("auto_resume: true").build();
    world.engine.pause();
    world.forge().queue(1);
    world.engine.start().await.unwrap();
    world.passes(2).await;
    assert!(world.engine.status().paused);
    assert_eq!(world.names(), [""; 0]);
    world.stop_clean().await;
}

/// `FleetEdgeTests.testScaleDownIsHeldWhileAForgeQueueIsUnreadable`
async fn a_queue_that_cannot_be_read_removes_nothing(mode: Mode) {
    let world = Setup::new(mode)
        .accounts(&[("main", "acme/api"), ("other", "acme/web")])
        .config(SHARED)
        .start()
        .await;
    world.account("main").queue(1);
    world.engine.poll_now();
    let name = world.until_one(VmPhase::Ready).await;
    let other = world.account("other");
    other
        .control()
        .fail_always(ForgeOperation::QueuedJobs, || FakeError::new("down").into());
    assert_eq!(world.until_alert("queue:other").await, "down");
    world.account("main").queue(0);
    world.passes(2).await;
    assert_eq!(world.names(), [name]);
    assert!(world.logged("holding scale-down: could not read the queue of other"));

    other
        .control()
        .fail_after(ForgeOperation::QueuedJobs, usize::MAX, || FakeError::new("down").into());
    world.until_phase(VmPhase::Ready, 0).await;
    assert_eq!(world.alert("queue:other"), None);

    // When nobody answers, the last queue stays.
    world.account("other").queue(0);
    world.passes(1).await;
    let polled = world.engine.status().queue_polled_at;
    for forge in world.runtime.forges.values() {
        forge
            .control()
            .fail_always(ForgeOperation::QueuedJobs, || FakeError::new("down").into());
    }
    world.until_alert("queue:main").await;
    assert!(polled.is_some());
    world.stop_clean().await;
}

/// `FleetEdgeTests.testDiskPressureHoldsSpawnsAndSurfacesLastError`
async fn a_full_disk_holds_new_instances_back(mode: Mode) {
    let world = Setup::new(mode)
        .config("max_runners: 3\nreserve: {disk_gb: 20}\ndisk_gb: 10")
        .build();
    world.disk_gb.store(25, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.forge().queue(2);
    let notice = "disk pressure: 25 GB free, a new docker instance needs 10 GB + 20 GB reserve — holding spawns";
    assert_eq!(world.until_alert("disk").await, notice);
    world
        .until_so("a notice", |status| {
            status.disk_pressure_notice.as_deref() == Some(notice)
        })
        .await;
    assert_eq!(world.names(), [""; 0]);
    world.disk_gb.store(100, Ordering::SeqCst);
    world.until_phase(VmPhase::Ready, 2).await;
    world
        .until_so("no alert", |status| {
            status.disk_pressure_notice.is_none() && world.alert("disk").is_none()
        })
        .await;
    world.stop_clean().await;
}

/// `StrictForgeRefusalTests.testNoRunnerStartsAndTheStatusNamesTheAccount`.
async fn a_refused_account_gets_nothing_and_shows_its_jobs(mode: Mode) {
    let world = Setup::new(mode).private().config("min_runners: 1").start().await;
    world.forge().queue(2);
    world.until_so("a queue", |status| status.queue_depth == 2).await;
    world.passes(1).await;
    assert_eq!(world.names(), [""; 0]);
    let alert = world.alert("isolation").unwrap();
    assert!(
        alert.starts_with("isolation: strict refuses accounts.main; jobs"),
        "{alert}"
    );
    world.engine.stop().await;
}

/// `QueueAttributionTests.testOrgScopeAggregatesQueueByRepo`
async fn the_status_shows_the_jobs_of_an_organization(mode: Mode) {
    let world = Setup::new(mode)
        .accounts(&[("main", "acme")])
        .config(SHARED)
        .start()
        .await;
    world.forge().queue(2);
    world.engine.poll_now();
    let names = world.until_phase(VmPhase::Ready, 2).await;
    let status = world.engine.status();
    assert_eq!(status.queue_depth, 2);
    assert_eq!(status.queue_by_repo, Some(BTreeMap::from([("acme".to_owned(), 2)])));
    assert_eq!(status.queued_jobs[0].id, "main#0");
    assert!(status.queue_polled_at.is_some());

    world.forge().take_job(&names[0]);
    world
        .until_so("a job", |status| {
            status.records.iter().any(|record| record.job.is_some())
        })
        .await;
    let status = world.engine.status();
    assert_eq!(status.running_by_repo, Some(BTreeMap::from([("acme".to_owned(), 1)])));
    let record = status.records.iter().find(|record| record.id == names[0]).unwrap();
    assert_eq!(record.repos.as_deref(), Some(&["acme".to_owned()][..]));

    // Nobody can say what runs: what is shown stays.
    world
        .forge()
        .control()
        .fail_always(ForgeOperation::RunningJobs, || FakeError::new("down").into());
    world.passes(1).await;
    world
        .until_so("a warning", |_| {
            world.logged("could not fetch the running jobs of account 'main': down")
        })
        .await;
    assert!(world.engine.status().running_by_repo.is_some());
    world.stop_clean().await;
}

/// `MinIdleEngineTests`, for a Docker pool.
async fn a_floor_of_idle_runners_is_kept(mode: Mode) {
    let world = Setup::new(mode)
        .config("isolation: shared\nmin_runners: 1\nmax_runners: 3")
        .start()
        .await;
    let first = world.until_one(VmPhase::Ready).await;
    world.passes(2).await;
    assert_eq!(world.names(), [first.as_str()]);
    // One that takes a job is no longer idle, and the floor is of all runners.
    world.forge().queue(1);
    world.forge().take_job(&first);
    world.until_one(VmPhase::Busy).await;
    world.stop_clean().await;
}

/// `PollCadenceTests` in the engine.
#[tokio::test(start_paused = true)]
async fn an_idle_fleet_and_a_low_budget_poll_less_often() {
    let world = Setup::new(Mode::Paused).config("isolation: shared").start().await;
    world
        .until_so("a poll", |status| status.current_poll_interval == Some(20))
        .await;
    world
        .until_so("idle", |status| status.slowdown == Some(Slowdown::Idle))
        .await;
    assert_eq!(world.engine.status().current_poll_interval, Some(60));

    let reset_at = Timestamp::from_unix_seconds(NOW + 100_000.0).unwrap();
    world.forge().set_rate_limit(ForgeRateLimit {
        remaining: 5,
        limit: 100,
        reset_at,
    });
    let asked = world.forge().control().count(ForgeOperation::RunningJobs);
    world
        .until_so("a budget", |status| {
            status.slowdown == Some(Slowdown::ApiBudget(reset_at))
        })
        .await;
    world.passes(1).await;
    let asks = world.forge().control().count(ForgeOperation::RunningJobs);
    assert!(asks <= asked + 1, "the budget is for the queue");
    world.engine.pause();
    world.stop_clean().await;
}

/// A pause asks for the running jobs only while something may have one.
#[tokio::test(start_paused = true)]
async fn a_pause_with_idle_runners_asks_for_no_jobs() {
    let config = "isolation: shared\nmax_runners: 1\nauto_resume: true";
    let world = Setup::new(Mode::Paused).config(config).start().await;
    // More than one runner takes, so that the queue does not end the pause.
    world.forge().queue(2);
    world.engine.poll_now();
    world.until_one(VmPhase::Ready).await;
    world.engine.pause();
    world.passes(1).await;
    let asked = || world.forge().control().count(ForgeOperation::RunningJobs);
    let before = asked();
    world.passes(2).await;
    assert_eq!(asked(), before);
    assert!(world.engine.status().paused);
    world.stop_clean().await;
}
