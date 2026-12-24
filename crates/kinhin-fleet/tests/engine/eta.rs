//! Recording finished jobs and the estimates from them. `FleetEngineETATests`.

use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::{
    CategorizedError, ErrorCategory, FinishedJob, ForgeId, JobCorrelation, JobOutcome, JobResult, PipelineDetail,
    PipelineJob, PipelineStep, PipelineStepState, RunningJobStamp, RuntimeId, Timestamp, VmPhase,
};
use kinhin_fleet::{EtaStatus, FleetStatus};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use tokio::time::sleep;

use crate::scenarios;
use crate::world::{Mode, NOW, OLD, Setup, World};

scenarios!(
    a_finished_job_is_recorded_with_the_times_of_the_forge,
    each_job_of_an_instance_is_recorded_when_it_ends,
    a_job_the_forge_does_not_name_is_found_by_its_instance,
    two_jobs_the_forge_does_not_name_are_told_apart,
    a_job_that_ends_with_its_instance_is_not_recorded,
    a_job_that_goes_on_is_not_over,
    a_forge_that_fails_leaves_what_was_seen,
    a_job_nobody_knows_the_duration_of_is_not_recorded,
    nothing_is_recorded_while_it_is_off,
    a_rebuild_takes_what_the_forges_list,
    a_rebuild_brings_back_what_was_cleared,
    a_file_that_cannot_be_used_is_logged_once,
    a_pipeline_shows_how_long_its_open_jobs_take,
    jobs_that_run_and_wait_are_estimated,
);

const ON: &str = "isolation: shared\nmax_runners: 1\neta: {enabled: true, min_samples: 1}";
/// The same with an instance that waits for the next job.
const KEPT: &str = "isolation: shared\nmin_runners: 1\nmax_runners: 1\neta: {enabled: true, min_samples: 1}";

fn at(seconds: f64) -> Timestamp {
    Timestamp::from_unix_seconds(NOW + seconds).unwrap()
}

/// A job that went well and took `seconds`, with one step that took half of it.
fn outcome(seconds: f64) -> JobOutcome {
    JobOutcome {
        result: Some(JobResult::Success),
        started_at: Some(at(-seconds)),
        completed_at: Some(at(0.0)),
        steps: vec![PipelineStep {
            started_at: Some(at(-seconds).into()),
            finished_at: Some(at(-seconds / 2.0).into()),
            ..PipelineStep::new("Build", PipelineStepState::Succeeded)
        }],
    }
}

/// The same as a forge lists it later.
fn listed(id: &str, seconds: f64) -> FinishedJob {
    FinishedJob {
        correlation: JobCorrelation {
            run_id: Some("9".to_owned()),
            job_id: Some(id.to_owned()),
            ..JobCorrelation::default()
        },
        outcome: outcome(seconds),
    }
}

fn built(mode: Mode, config: &'static str) -> World {
    let world = Setup::new(mode).config(config).build();
    // An instance whose runner is gone after its job is done at once.
    world.forge().deregisters.store(true, Ordering::SeqCst);
    world
}

async fn started(mode: Mode, config: &'static str) -> World {
    let world = built(mode, config);
    world.engine.start().await.unwrap();
    world
}

/// Ends the job of `name`, and the engine once the instance is removed. Everything is recorded then.
async fn finish(world: &World, name: &str) {
    world.engine.pause();
    // The engine may not have looked at the runner since it came online.
    world.forge().fake().report_finished(name);
    world.forge().finish_job(name, true);
    let done = "deleting instance (jobs finished)";
    world.until_so("the end of the job", |_| world.logged(done)).await;
    world.engine.stop().await;
}

/// The mean of the jobs, with how many there are.
fn mean(status: &EtaStatus) -> (usize, Option<f64>) {
    let mean = status.estimate.as_ref().map(|estimate| estimate.mean_seconds);
    (status.samples, mean)
}

fn asked(world: &World, operation: ForgeOperation) -> usize {
    world.forge().control().count(operation)
}

/// `testRecordFinishedJobTimingWritesToStoreAndCapturesIt`, and that it is there after a restart.
async fn a_finished_job_is_recorded_with_the_times_of_the_forge(mode: Mode) {
    let world = started(mode, ON).await;
    assert!(world.engine.records_jobs());
    let status = world.engine.eta_status().await;
    assert!(status.enabled && !status.is_built);
    assert_eq!((status.min_samples, status.lookback_days), (1, 30));
    assert_eq!(mean(&status), (0, None));
    world.forge().fake().set_outcome("0", outcome(60.0));
    world.forge().fake().set_outcome("1", outcome(30.0));
    let name = world.until_busy().await;
    // Another job of the same instance is another one, as long as the forge names it.
    world.forge().queue(2);
    world.forge().take_job("another-runner");
    world.forge().finish_job(&name, false);
    world.forge().take_job(&name);
    world.passes(2).await;
    finish(&world, &name).await;
    let mut asked = world.forge().control().subjects(ForgeOperation::JobOutcome);
    asked.dedup();
    assert_eq!(asked, ["0", "1"]);

    let world = world.restarted();
    let status = world.engine.eta_status().await;
    assert!(status.is_built);
    assert_eq!(mean(&status), (2, Some(45.0)));
}

/// A shared instance that is kept, and removed by the scale down in the end: Swift records nothing of it.
async fn each_job_of_an_instance_is_recorded_when_it_ends(mode: Mode) {
    let world = Setup::new(mode).config(KEPT).start().await;
    let name = world.until_one(VmPhase::Ready).await;
    for (seconds, count) in [(60.0, 1), (30.0, 2)] {
        world.forge().fake().set_outcome("0", outcome(seconds));
        world.forge().queue(1);
        world.forge().rename_first(&format!("{count}"));
        world.forge().fake().set_outcome(format!("{count}"), outcome(seconds));
        world.forge().take_job(&name);
        world.until_so("a busy instance", is_shown).await;
        world.forge().finish_job(&name, false);
        until_recorded(&world, count).await;
    }
    assert_eq!(mean(&world.engine.eta_status().await), (2, Some(45.0)));
    // Its removal is no third job.
    world.engine.stop().await;
    assert_eq!(world.forge().control().subjects(ForgeOperation::JobOutcome), ["1", "2"]);
    assert_eq!(asked(&world, ForgeOperation::JobOutcomeOfInstance), 0);
    assert_eq!(mean(&world.engine.eta_status().await).0, 2);
}

fn is_shown(status: &FleetStatus) -> bool {
    let mut records = status.records.iter();
    records.any(|record| record.phase == VmPhase::Busy && record.job.is_some())
}

/// Waits until `count` jobs are recorded.
async fn until_recorded(world: &World, count: usize) {
    let wait = async {
        while mean(&world.engine.eta_status().await).0 < count {
            world.engine.poll_now();
            sleep(Duration::from_millis(5)).await;
        }
    };
    let limit = Duration::from_secs(if world.mode == Mode::Paused { 36_000 } else { 40 });
    tokio::time::timeout(limit, wait).await.expect("the jobs are recorded");
}

/// The second question comes before the forge knows the end of the second job, and gets the answer to the first.
async fn two_jobs_the_forge_does_not_name_are_told_apart(mode: Mode) {
    let world = Setup::new(mode).config(KEPT).start().await;
    let name = world.until_one(VmPhase::Ready).await;
    world.forge().fake().set_outcome(name.as_str(), outcome(60.0));
    for count in 1..=2 {
        world.forge().start_job(&name);
        world.until_so("a busy instance", is_shown).await;
        // The clock of the scenario has to move for the job to take any time.
        sleep(Duration::from_millis(5)).await;
        world.forge().finish_job(&name, false);
        until_recorded(&world, count).await;
    }
    // The first with the time of the forge, the second with the one that was seen.
    let (count, seconds) = mean(&world.engine.eta_status().await);
    assert_eq!(count, 2);
    assert!((30.0..60.0).contains(&seconds.unwrap()), "{seconds:?}");
    assert!(asked(&world, ForgeOperation::JobOutcomeOfInstance) > 2);
    world.engine.stop().await;
}

/// Someone removes the instance: how long its job ran says nothing about how long it takes.
async fn a_job_that_ends_with_its_instance_is_not_recorded(mode: Mode) {
    let world = started(mode, ON).await;
    let name = world.until_busy().await;
    world.engine.pause();
    world.engine.delete_vm(name.as_str()).await.unwrap();
    world.engine.stop().await;
    assert!(asked(&world, ForgeOperation::JobOutcome) > 0);
    assert!(!world.engine.eta_status().await.is_built);
}

/// The list of runners says idle in the middle of a job, and the forge that the job goes on.
async fn a_job_that_goes_on_is_not_over(mode: Mode) {
    let world = Setup::new(mode).config(KEPT).start().await;
    let name = world.until_one(VmPhase::Ready).await;
    world.forge().queue(1);
    world.forge().take_job(&name);
    world.until_so("a busy instance", is_shown).await;
    let running = JobOutcome {
        started_at: Some(at(-60.0)),
        ..JobOutcome::default()
    };
    world.forge().fake().set_outcome("0", running);
    world.forge().set_runner(&name, true, false);
    let all = || asked(&world, ForgeOperation::JobOutcome) >= 8;
    world.until_so("all questions", |_| all()).await;
    world.forge().set_runner(&name, true, true);
    world.until_so("a busy instance", is_shown).await;
    assert_eq!(mean(&world.engine.eta_status().await).0, 0);
    world.forge().fake().set_outcome("0", outcome(60.0));
    world.forge().finish_job(&name, false);
    until_recorded(&world, 1).await;
    assert_eq!(mean(&world.engine.eta_status().await), (1, Some(60.0)));
    world.engine.stop().await;
}

async fn a_job_the_forge_does_not_name_is_found_by_its_instance(mode: Mode) {
    let world = started(mode, ON).await;
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    assert_eq!(mean(&world.engine.eta_status().await), (0, None), "it runs no job yet");
    world.forge().fake().set_outcome(name.as_str(), outcome(45.0));
    world.forge().queue(0);
    world.forge().start_job(&name);
    world.until_one(VmPhase::Busy).await;
    finish(&world, &name).await;
    assert_eq!(asked(&world, ForgeOperation::JobOutcome), 0);
    assert_eq!(mean(&world.engine.eta_status().await), (1, Some(45.0)));
    assert!(world.logged("the steps of a finished job are not recorded"));
}

/// The forge needs a moment to see that a job is over. The pauses are those of the Swift engine.
#[tokio::test(start_paused = true)]
async fn a_forge_is_asked_until_it_knows_the_end() {
    let world = started(Mode::Paused, ON).await;
    let name = world.until_busy().await;
    let running = JobOutcome {
        started_at: Some(at(0.0)),
        ..JobOutcome::default()
    };
    world.forge().fake().set_outcome("0", running);
    sleep(Duration::from_secs(100)).await;
    world.engine.pause();
    world.forge().finish_job(&name, true);
    let asked = || asked(&world, ForgeOperation::JobOutcome);
    world.until_so("all questions", |_| asked() == 8).await;
    // What was seen is all there is then.
    world.until_so("no instance", |status| status.records.is_empty()).await;
    world.engine.stop().await;
    assert_eq!(asked(), 8);
    let (count, seconds) = mean(&world.engine.eta_status().await);
    assert_eq!(count, 1);
    assert!((100.0..120.0).contains(&seconds.unwrap()), "{seconds:?}");
}

/// A stop does not wait for the forge, and what was seen is recorded all the same.
#[tokio::test(start_paused = true)]
async fn the_end_of_the_engine_ends_the_questions() {
    let world = started(Mode::Paused, ON).await;
    let name = world.until_busy().await;
    finish(&world, &name).await;
    assert!(asked(&world, ForgeOperation::JobOutcome) < 8);
    assert_eq!(mean(&world.engine.eta_status().await).0, 1);
}

async fn a_forge_that_fails_leaves_what_was_seen(mode: Mode) {
    let world = started(mode, ON).await;
    let name = world.until_busy().await;
    let down = || FakeError::new("down").into();
    world.forge().control().fail_always(ForgeOperation::JobOutcome, down);
    // The clock of the scenario has to move for the job to take any time.
    sleep(Duration::from_millis(5)).await;
    finish(&world, &name).await;
    assert_eq!(asked(&world, ForgeOperation::JobOutcome), 1);
    assert!(world.logged("job outcome unavailable: down"));
    assert_eq!(mean(&world.engine.eta_status().await).0, 1);
}

/// This engine found it busy, so it cannot say since when.
async fn a_job_nobody_knows_the_duration_of_is_not_recorded(mode: Mode) {
    let world = built(mode, ON);
    world.leave(VmPhase::Busy, |_| {});
    world.forge().start_job(OLD);
    let world = world.restarted();
    world.engine.start().await.unwrap();
    world.passes(1).await;
    finish(&world, OLD).await;
    assert!(world.logged("nobody knows how long its job took"));
    assert!(!world.engine.eta_status().await.is_built);
}

/// `testDisabledStoreCreatesNoFile`, `testClearAndRebuildAreNoOpsWhenDisabled`
async fn nothing_is_recorded_while_it_is_off(mode: Mode) {
    let world = started(mode, "isolation: shared\nmax_runners: 1").await;
    world.forge().fake().set_history(Some(vec![listed("1", 60.0)]));
    let name = world.until_busy().await;
    assert!(!world.engine.records_jobs());
    assert!(!world.engine.eta_rebuild().await.unwrap());
    finish(&world, &name).await;
    assert_eq!(asked(&world, ForgeOperation::JobOutcome), 0);
    assert_eq!(asked(&world, ForgeOperation::FinishedJobs), 0);
    world.engine.eta_clear().await.unwrap();
    let status = world.engine.eta_status().await;
    assert!(!status.enabled && !status.is_built);
    assert_eq!(mean(&status), (0, None));
    assert!(!world.folder.path().join("eta.sqlite").exists());
}

/// `testEtaRebuildFetchesFinishedJobsFromForgeWhenHistoryIsEmpty` and
/// `testEtaRebuildKeepsPersistedHistoryWhenForgeReadFails`
async fn a_rebuild_takes_what_the_forges_list(mode: Mode) {
    let accounts = [("main", "acme/api"), ("old", "acme/old"), ("work", "acme/web")];
    let world = Setup::new(mode).accounts(&accounts).config(ON).start().await;
    let rebuild = async || world.engine.eta_rebuild().await.unwrap();
    assert!(!rebuild().await, "no job anywhere");
    world.account("old").has_history.store(false, Ordering::SeqCst);
    world.account("main").fake().set_history(Some(vec![listed("1", 60.0)]));
    let mut unknown = listed("2", 1.0);
    unknown.outcome.started_at = None;
    // The same id on another account is another job.
    let theirs = vec![listed("1", 30.0), unknown];
    world.account("work").fake().set_history(Some(theirs));
    assert!(rebuild().await);
    assert_eq!(mean(&world.engine.eta_status().await), (2, Some(45.0)));

    let control = world.account("work").control();
    control.fail_always(ForgeOperation::FinishedJobs, || FakeError::new("down").into());
    world
        .account("main")
        .fake()
        .set_history(Some(vec![listed("1", 5.0), listed("3", 90.0)]));
    assert!(rebuild().await);
    assert!(world.logged("could not read finished jobs from work: down"));
    assert_eq!(mean(&world.engine.eta_status().await), (3, Some(60.0)));
    world.stop_clean().await;
}

/// `testEtaRebuildRestoresCapturedTimingsAfterClear`: only this engine still knows the job.
async fn a_rebuild_brings_back_what_was_cleared(mode: Mode) {
    let world = started(mode, ON).await;
    world.forge().fake().set_outcome("0", outcome(60.0));
    let name = world.until_busy().await;
    finish(&world, &name).await;
    world.engine.eta_clear().await.unwrap();
    assert!(!world.engine.eta_status().await.is_built);
    for _ in 0..2 {
        assert!(world.engine.eta_rebuild().await.unwrap());
        assert_eq!(mean(&world.engine.eta_status().await), (1, Some(60.0)));
    }
    let world = world.restarted();
    world.engine.eta_clear().await.unwrap();
    assert!(!world.engine.eta_rebuild().await.unwrap());
}

async fn a_file_that_cannot_be_used_is_logged_once(mode: Mode) {
    let world = started(mode, ON).await;
    let file = world.folder.path().join("eta.sqlite");
    std::fs::write(&file, [b'x'; 1_024]).unwrap();
    for _ in 0..3 {
        assert_eq!(mean(&world.engine.eta_status().await), (0, None));
    }
    let entries = world.log.recent(5_000);
    let about = entries.iter().filter(|entry| entry.message.contains("eta store"));
    assert_eq!(about.count(), 1);
    let error = world.engine.eta_clear().await.unwrap_err();
    assert!(error.to_string().ends_with("file is not a database"), "{error}");
    assert_eq!(error.category(), ErrorCategory::Runtime);
    assert!(world.engine.eta_rebuild().await.is_err());

    std::fs::remove_file(&file).unwrap();
    assert!(!world.engine.eta_rebuild().await.unwrap(), "it is made again");
    world.stop_clean().await;
}

/// `testPipelineDetailCarriesEstimatesForPendingAndRunningOnly`
async fn a_pipeline_shows_how_long_its_open_jobs_take(mode: Mode) {
    let world = started(mode, ON).await;
    let name = world.until_busy().await;
    let step = |name: &str, state| PipelineStep::new(name, state);
    let job = |id: &str, state| PipelineJob {
        steps: vec![
            step("build", PipelineStepState::Succeeded),
            step(" BUILD ", PipelineStepState::Running),
            step("Test", PipelineStepState::Pending),
        ],
        ..PipelineJob::new(id, "ci", state)
    };
    let jobs = vec![
        job("1", PipelineStepState::Running),
        job("2", PipelineStepState::Failed),
    ];
    let plain = PipelineDetail::new(ForgeId::Gitea, "CI", jobs, at(0.0));
    world.forge().fake().set_pipeline(Some(plain.clone()));
    let detail = async || world.engine.pipeline_detail(&name).await.unwrap().unwrap();
    assert_eq!(detail().await, plain);

    world.forge().fake().set_history(Some(vec![listed("1", 60.0)]));
    assert!(world.engine.eta_rebuild().await.unwrap());
    let found = detail().await;
    let estimates = |job: &PipelineJob| {
        let steps = job.steps.iter().map(|step| step.estimated_duration_seconds);
        (job.estimated_duration_seconds, steps.collect::<Vec<_>>())
    };
    let steps = vec![None, Some(30.0), None];
    let found: Vec<_> = found.jobs.iter().map(estimates).collect();
    assert_eq!(found, [(Some(60.0), steps.clone()), (None, steps)]);
    world.engine.stop().await;
}

/// `testEtaStatusIncludesRunningJobEstimates` and `testEtaStatusEstimatesQueuedJobs`
async fn jobs_that_run_and_wait_are_estimated(mode: Mode) {
    let world = started(mode, ON).await;
    world.forge().fake().set_history(Some(vec![listed("1", 60.0)]));
    let name = world.until_busy().await;
    assert!(world.engine.eta_rebuild().await.unwrap());
    world.forge().queue(2);
    world.until_so("a queue", |status| status.queue_depth == 2).await;
    let status = world.engine.eta_status().await;
    assert_eq!((status.queue_depth, status.job_capacity), (2, 1));
    let estimate = status.estimate.unwrap();
    assert_eq!(estimate.queued.len(), 2);
    // The forge gave no start, so it counts from when the engine saw it.
    let clear = estimate.clear_seconds.unwrap();
    assert!((120.0..180.0).contains(&clear), "{clear}");
    let status = world.engine.status();
    let stamps = status.records[0].running_jobs.as_ref().unwrap();
    assert!(stamps[0].started_at.is_some());
    let running: Vec<_> = estimate.running.iter().map(|job| (&job.vm, &job.runner)).collect();
    assert_eq!(running, [(&name, &name)]);
    world.engine.stop().await;

    // What another engine left: a name alone, and a start.
    for (stamps, remaining) in [(None, 60.0), (Some(-15.0), 45.0)] {
        world.leave(VmPhase::Busy, |record| {
            record.job = Some("build".to_owned());
            record.set_runtime_id(Some(RuntimeId::Host));
            record.running_jobs = stamps.map(|started| {
                vec![RunningJobStamp {
                    runner: format!("{OLD}-r1"),
                    job: "build".to_owned(),
                    repo: None,
                    enqueued_at: None,
                    started_at: Some(at(started).into()),
                }]
            });
        });
        let engine = world
            .engine_at(std::time::UNIX_EPOCH + Duration::from_secs_f64(NOW))
            .unwrap();
        let running = engine.eta_status().await.estimate.unwrap().running;
        assert_eq!((running[0].vm.as_str(), running[0].remaining_seconds), (OLD, remaining));
    }
}
