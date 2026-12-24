//! The pipeline an instance works on, and its output. `PipelineLookupTests`, `PipelineLogLookupTests` and
//! `LiveLogFallbackTests`.

use std::sync::Arc;
use std::sync::atomic::Ordering;
use std::time::Duration;

use kinhin_domain::{
    CategorizedError, ErrorCategory, ForgeId, ForgeRateLimit, PipelineDetail, PipelineGranularity, PipelineJob,
    PipelineLog, PipelineLogScope, PipelineStep, PipelineStepState, Timestamp, VmPhase,
};
use kinhin_fleet::ActionError;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;
use tokio::time::sleep;

use crate::scenarios;
use crate::world::{Mode, NOW, OLD, Setup, World};

scenarios!(
    only_a_busy_instance_has_a_pipeline,
    a_job_or_step_the_pipeline_lacks_is_an_error,
    a_forge_that_fails_or_hangs_costs_only_the_answer,
    the_output_from_inside_stands_in_for_the_forge,
    output_is_shown_only_for_the_runner_with_the_job,
);

const SHARED: &str = "isolation: shared\nmax_runners: 1";
/// The output of two steps.
const OUTPUT: &str = "\u{1e}KINHIN-STEP 1 1 a\nchecked out\n\u{1e}KINHIN-STEP 2 1 a\n\u{1b}[32mtesting\u{1b}[0m\n";

fn at(seconds: f64) -> Timestamp {
    Timestamp::from_unix_seconds(NOW + seconds).unwrap()
}

/// A job that runs, with a finished and a running step.
fn job() -> PipelineJob {
    PipelineJob {
        steps: vec![
            PipelineStep::new("Checkout", PipelineStepState::Succeeded),
            PipelineStep::new("Test", PipelineStepState::Running),
        ],
        is_current: true,
        started_at: Some(at(-60.0).into()),
        ..PipelineJob::new("11", "build", PipelineStepState::Running)
    }
}

fn pipeline(job: PipelineJob) -> PipelineDetail {
    PipelineDetail::new(ForgeId::Gitea, "CI", vec![job], at(0.0))
}

fn asked(world: &World) -> usize {
    world.forge().control().count(ForgeOperation::PipelineDetail)
}

/// Waits until this many streams have delivered their output.
async fn until_delivered(world: &World, count: usize) {
    let delivered = &world.runtime.delivered;
    world
        .until_so("output", |_| delivered.load(Ordering::SeqCst) == count)
        .await;
}

async fn only_a_busy_instance_has_a_pipeline(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    let expected = pipeline(job());
    world.forge().fake().set_pipeline(Some(expected.clone()));
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    let engine = &world.engine;
    assert_eq!(engine.pipeline_detail(&name).await.unwrap(), None);
    assert_eq!(engine.pipeline_log(&name, "11", None).await.unwrap(), None);
    assert_eq!(asked(&world), 0);
    for unknown in ["kinhin-1-00000000", "not a name"] {
        let message = format!("'{unknown}' is not a VM managed by kinhin");
        assert_eq!(engine.pipeline_detail(unknown).await.unwrap_err().to_string(), message);
        let log = engine.pipeline_log(unknown, "11", None).await;
        assert_eq!(log.unwrap_err().to_string(), message);
    }

    world.forge().take_job(&name);
    world.until_one(VmPhase::Busy).await;
    assert_eq!(engine.pipeline_detail(&name).await.unwrap(), Some(expected));
    let subjects = world.forge().control().subjects(ForgeOperation::PipelineDetail);
    assert_eq!(subjects, [name]);
    world.stop_clean().await;
}

/// Its times are those of the cache.
#[tokio::test(start_paused = true)]
async fn an_answer_is_used_for_two_seconds() {
    let world = Setup::new(Mode::Paused).config(SHARED).start().await;
    let name = world.until_busy().await;
    let engine = &world.engine;
    assert_eq!(engine.pipeline_detail(&name).await.unwrap(), None);
    let expected = pipeline(job());
    world.forge().fake().set_pipeline(Some(expected.clone()));
    assert_eq!(
        engine.pipeline_detail(&name).await.unwrap(),
        None,
        "that is an answer too"
    );
    assert_eq!(asked(&world), 1);
    sleep(Duration::from_secs(2)).await;
    assert_eq!(engine.pipeline_detail(&name).await.unwrap().as_ref(), Some(&expected));
    assert_eq!(asked(&world), 2);

    // Requests are saved for the queue when few are left, and an old answer is better than none.
    world.forge().set_rate_limit(ForgeRateLimit {
        limit: 5_000,
        remaining: 1,
        reset_at: at(1_000_000.0),
    });
    world.forge().fake().set_pipeline(None);
    sleep(Duration::from_mins(5)).await;
    assert_eq!(engine.pipeline_detail(&name).await.unwrap().as_ref(), Some(&expected));
    assert_eq!(asked(&world), 2);
    world.stop_clean().await;
}

/// `PipelineLogLookupTests.testUnknownJobStepAndVMThrow`
async fn a_job_or_step_the_pipeline_lacks_is_an_error(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    let name = world.until_busy().await;
    let engine = &world.engine;
    assert_eq!(
        engine.pipeline_log(&name, "11", None).await.unwrap(),
        None,
        "no pipeline"
    );
    world.engine.delete_vm(&name).await.unwrap();

    let name = world.until_busy().await;
    let forge = world.forge().fake();
    forge.set_pipeline(Some(pipeline(job())));
    for (job, step) in [
        ("nope", None),
        ("11", Some("2")),
        ("11", Some("-1")),
        ("11", Some("Test")),
    ] {
        let error = engine.pipeline_log(&name, job, step).await.unwrap_err();
        assert_eq!(error.to_string(), format!("'{job}' is not a job of this VM's pipeline"));
        assert_eq!(error.category(), ErrorCategory::Runtime);
    }
    assert_eq!(engine.pipeline_log(&name, "11", Some("1")).await.unwrap(), None);

    // What the forge has is taken as it is, unless it is empty.
    let mut log = PipelineLog {
        text: String::new(),
        scope: PipelineLogScope::Job,
        truncated: false,
        fetched_at: at(0.0).into(),
    };
    forge.set_log("11", log.clone());
    assert_eq!(engine.pipeline_log(&name, "11", None).await.unwrap(), None);
    "of the forge".clone_into(&mut log.text);
    forge.set_log("11", log.clone());
    assert_eq!(engine.pipeline_log(&name, "11", None).await.unwrap(), Some(log));
    world.stop_clean().await;
}

async fn a_forge_that_fails_or_hangs_costs_only_the_answer(mode: Mode) {
    let world = Setup::new(mode).config(SHARED).start().await;
    let name = world.until_busy().await;
    let control = world.forge().control();
    control.fail_next(ForgeOperation::PipelineDetail, || FakeError::auth("no access").into());
    let error = world.engine.pipeline_detail(&name).await.unwrap_err();
    assert!(matches!(error, ActionError::Forge(_)));
    assert_eq!(
        (error.to_string().as_str(), error.category()),
        ("no access", ErrorCategory::Auth)
    );
    world.forge().fake().set_pipeline(Some(pipeline(job())));
    control.fail_next(ForgeOperation::PipelineDetail, || FakeError::new("down").into());
    world.engine.pipeline_log(&name, "11", None).await.unwrap_err();
    control.fail_next(ForgeOperation::PipelineLog, || FakeError::new("down").into());
    world.engine.pipeline_log(&name, "11", None).await.unwrap_err();

    let mut call = control.park_next(ForgeOperation::PipelineLog);
    let engine = Arc::clone(&world.engine);
    let asked = tokio::spawn(async move { engine.pipeline_log(&name, "11", None).await });
    call.reached().await;
    world.stop_clean().await;
    call.release();
    assert_eq!(asked.await.unwrap().unwrap(), None);
}

/// `LiveLogFallbackTests`
async fn the_output_from_inside_stands_in_for_the_forge(mode: Mode) {
    // An account with several repositories: the records say which one.
    let setup = Setup::new(mode).accounts(&[("main", "acme")]);
    let world = setup.config(SHARED).build();
    world.docker().set_live_output(&[OUTPUT]);
    world.engine.start().await.unwrap();
    let name = world.until_busy().await;
    until_delivered(&world, 1).await;
    let engine = &world.engine;

    // An older Gitea does not say which runner has which job.
    let detail = engine.pipeline_detail(&name).await.unwrap().unwrap();
    assert_eq!(
        (detail.title.as_str(), detail.granularity),
        ("job 0", PipelineGranularity::Job)
    );
    assert_eq!(
        (detail.forge, detail.state),
        (ForgeId::Gitea, PipelineStepState::Running)
    );
    assert_eq!(detail.repository.as_deref(), Some("acme"));
    // Neither does it say since when, so that is when the engine saw it.
    let stamps = engine.status().records[0].running_jobs.clone().unwrap();
    assert!(stamps[0].started_at.is_some());
    assert_eq!(detail.jobs[0].started_at, stamps[0].started_at);
    let streamed = engine.pipeline_log(&name, "streamed", None).await.unwrap().unwrap();
    assert_eq!(streamed.text, "checked out\n\ntesting\n");
    assert_eq!((streamed.scope, streamed.truncated), (PipelineLogScope::Job, false));

    world.engine.delete_vm(&name).await.unwrap();
    world.forge().fake().set_pipeline(Some(pipeline(job())));
    let name = world.until_busy().await;
    until_delivered(&world, 2).await;
    let read = async |step| engine.pipeline_log(&name, "11", step).await.unwrap().unwrap();
    assert_eq!(read(Some("0")).await.text, "checked out\n\ntesting\n");
    let current = read(Some("1")).await;
    assert_eq!(
        (current.text.as_str(), current.scope),
        ("testing\n", PipelineLogScope::Step)
    );
    world.stop_clean().await;
}

/// `LiveLogFallbackTests`: neither another runner's output nor that of an earlier job.
async fn output_is_shown_only_for_the_runner_with_the_job(mode: Mode) {
    let second = format!("{OLD}-r2");
    let output = |job: PipelineJob, runners: i64| async move {
        let world = Setup::new(mode).config(SHARED).build();
        world
            .docker()
            .set_live_output(&[OUTPUT, "\u{1e}KINHIN-STEP 3 2 b\nsecond\n"]);
        world.leave(VmPhase::Busy, |record| {
            record.runners = Some(runners);
            record.job = Some("build".to_owned());
        });
        world.forge().set_runner(OLD, true, true);
        world.forge().set_runner(&format!("{OLD}-r1"), true, true);
        world.forge().set_runner(&format!("{OLD}-r2"), true, true);
        let world = world.restarted();
        world.engine.start().await.unwrap();
        until_delivered(&world, 1).await;
        world.forge().fake().set_pipeline(Some(pipeline(job)));
        let log = world.engine.pipeline_log(OLD, "11", None).await.unwrap();
        world.engine.detach().await;
        log.map(|log| log.text)
    };
    let named = |name: &str| PipelineJob {
        runner_name: Some(name.to_owned()),
        ..job()
    };
    assert_eq!(output(named(&second), 2).await.as_deref(), Some("second\n"));
    let nobody_says = output(job(), 2).await;
    assert_eq!(nobody_says, None, "it could be the job of either");
    assert_eq!(output(named("another"), 1).await, None);
    let elsewhere = PipelineJob {
        is_current: false,
        ..job()
    };
    assert_eq!(output(elsewhere, 1).await, None);
    let finished = PipelineJob {
        state: PipelineStepState::Succeeded,
        ..job()
    };
    assert_eq!(output(finished, 1).await, None);
    let later = PipelineJob {
        started_at: Some(at(1_000_000.0).into()),
        ..job()
    };
    assert_eq!(output(later, 1).await, None);
}

/// The waits of `streamStepLogs`: 5 s, doubling to a minute, and from the start after a stream that lasted.
#[tokio::test(start_paused = true)]
async fn a_stream_that_ends_begins_again() {
    let world = Setup::new(Mode::Paused).config(SHARED).build();
    world.docker().set_live_output(&[OUTPUT]);
    world.runtime.keeps_streams.store(false, Ordering::SeqCst);
    let control = world.docker().control();
    control.fail_next(RuntimeOperation::StreamExec, || FakeError::new("lost it").into());
    world.engine.start().await.unwrap();
    world.until_busy().await;
    let streams = || world.runtime.streams.lock().unwrap().clone();
    world.until_so("seven streams", |_| streams().len() == 7).await;
    let mut call = control.park_next(RuntimeOperation::StreamExec);
    call.reached().await;
    sleep(Duration::from_mins(2)).await;
    call.release();
    world.until_so("nine streams", |_| streams().len() == 9).await;

    let starts = streams();
    let waits: Vec<_> = starts.windows(2).map(|pair| (pair[1] - pair[0]).as_secs()).collect();
    assert_eq!(waits, [5, 10, 20, 40, 60, 60, 60, 125]);
    assert!(world.logged("live step output ended: lost it; retrying"));
    assert!(world.logged("live step output stream ended"));
    let scripts = world.docker().scripts();
    let is_again: Vec<_> = scripts
        .iter()
        .filter(|script| script.contains("KINHIN-STEP"))
        .map(|script| script.starts_with("RESUME=1\n"))
        .collect();
    assert!(is_again.iter().all(|is_again| *is_again), "the first one failed");
    world.stop_clean().await;
}

#[tokio::test(start_paused = true)]
async fn a_runtime_without_output_is_asked_once() {
    let world = Setup::new(Mode::Paused).config(SHARED).start().await;
    world.until_busy().await;
    sleep(Duration::from_mins(10)).await;
    assert_eq!(world.runtime.streams.lock().unwrap().len(), 1);
    assert!(world.logged("live step output is not available on this runtime; the forge's log is used"));
    world.stop_clean().await;
}
