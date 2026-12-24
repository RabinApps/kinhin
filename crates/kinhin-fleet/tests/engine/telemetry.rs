//! What the engine records about itself. `TelemetryEngineTests`, `JobTraceTests` and `TelemetryErrorsTests`.

use std::sync::Arc;
use std::sync::atomic::Ordering;

use kinhin_core::telemetry::{Attributes, Counter, Gauge, Histogram, Options, Series, Value, attribute};
use kinhin_domain::{
    ForgeRateLimit, InstanceNaming, InstanceState, JobCorrelation, JobOutcome, JobResult, PipelineStep,
    PipelineStepState, ResourceUsage, Timestamp, VmPhase,
};
use kinhin_fleet::FleetStatus;
use kinhin_plan::healing::{Outcome, SignalKind};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::ForgeOperation;
use kinhin_testkit::runtime::RuntimeOperation;
use kinhin_testkit::telemetry::Recorder;

use crate::scenarios;
use crate::world::{Mode, NOW, Setup, World};

scenarios!(
    the_life_of_an_instance_is_recorded,
    every_job_of_an_instance_counts,
    a_job_cut_short_is_only_in_the_trace,
    a_failure_counts_once,
    an_instance_that_ends_while_it_is_made_is_no_failure,
    an_instance_that_is_lost_counts,
    a_queue_that_cannot_be_read_counts,
    what_there_is_is_shown,
    what_is_in_use_is_added_up,
    a_pass_that_breaks_down_counts,
    a_repair_counts_once,
    nothing_is_recorded_while_it_is_off,
);

const SHARED: &str = "isolation: shared\nmax_runners: 1";
const KEPT: &str = "isolation: shared\nmin_runners: 1\nmax_runners: 1";

fn at(seconds: f64) -> Timestamp {
    Timestamp::from_unix_seconds(NOW + seconds).unwrap()
}

/// What the metrics of an instance say, and more.
fn instance(more: &[(&'static str, &str)]) -> Attributes {
    let own = [
        (attribute::POOL, "docker"),
        (attribute::IMAGE, "default"),
        (attribute::FORGE, "main"),
        (attribute::LABELS, "kinhin-docker,self-hosted,x64"),
    ];
    let all = own.iter().chain(more);
    all.map(|(key, value)| (*key, (*value).to_owned())).collect()
}

fn only(key: &'static str, value: &str) -> Attributes {
    Attributes::from([(key, value.to_owned())])
}

fn series(attributes: Attributes, value: f64) -> Vec<Series> {
    vec![Series { attributes, value }]
}

fn named(id: &str) -> JobCorrelation {
    JobCorrelation {
        run_id: Some("9".to_owned()),
        job_id: Some(id.to_owned()),
        job_name: Some("build".to_owned()),
        repository: Some("acme/api".to_owned()),
        workflow: Some("ci.yml".to_owned()),
        enqueued_at: Some(at(-70.0)),
        started_at: Some(at(-60.0)),
        ..JobCorrelation::default()
    }
}

fn outcome() -> JobOutcome {
    JobOutcome {
        result: Some(JobResult::Success),
        started_at: Some(at(-60.0)),
        completed_at: Some(at(0.0)),
        steps: vec![PipelineStep {
            started_at: Some(at(-60.0).into()),
            finished_at: Some(at(-30.0).into()),
            ..PipelineStep::new("Build", PipelineStepState::Succeeded)
        }],
    }
}

/// An engine that is not started yet, and what it records.
fn recorded(setup: Setup, options: Options) -> (World, Arc<Recorder>) {
    let world = setup.build();
    let recorder = Recorder::of(world.log.telemetry(), options);
    (world, recorder)
}

async fn started(setup: Setup) -> (World, Arc<Recorder>) {
    let (world, recorder) = recorded(setup, Options::default());
    world.engine.start().await.unwrap();
    (world, recorder)
}

/// Gives the instance `name` a job that the forge describes.
async fn work(world: &World, name: &str, id: &str) {
    world.forge().queue(1);
    world.forge().describe_first(named(id));
    world.forge().fake().set_outcome(id, outcome());
    world.forge().take_job(name);
    let is_shown = |records: &[kinhin_domain::VmRecord]| {
        let mut records = records.iter();
        records.any(|record| record.phase == VmPhase::Busy && record.job.is_some())
    };
    world
        .until_so("a busy instance", |status| is_shown(&status.records))
        .await;
}

fn errors(recorder: &Recorder) -> Vec<String> {
    let errors = recorder.read().counted(Counter::Errors).into_iter();
    errors
        .map(|mut error| error.remove(attribute::ERROR_TYPE).unwrap())
        .collect()
}

async fn the_life_of_an_instance_is_recorded(mode: Mode) {
    let options = Options {
        log_level: Some(kinhin_core::log::Level::Info),
        by_repository: true,
        by_workflow: true,
    };
    let (world, recorder) = recorded(Setup::new(mode).config(SHARED), options);
    world.forge().deregisters.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    work(&world, &name, "7").await;
    world.engine.pause();
    world.forge().fake().report_finished(name.as_str());
    world.forge().finish_job(&name, true);
    world.until_phase(VmPhase::Ready, 0).await;
    world.engine.stop().await;

    let found = recorder.read();
    let phases = found.timed(Histogram::PhaseDuration).into_iter();
    let phases: Vec<_> = phases.map(|(_, attributes)| attributes).collect();
    let expected = ["clone", "boot", "register"].map(|phase| instance(&[(attribute::PHASE, phase)]));
    assert_eq!(phases, expected);
    assert_eq!(found.timed(Histogram::TeardownDuration)[0].1, instance(&[]));
    assert_eq!(found.counted(Counter::JobsPickedUp), [instance(&[])]);
    let job = [(attribute::REPOSITORY, "acme/api"), (attribute::WORKFLOW, "ci.yml")];
    assert_eq!(found.timed(Histogram::QueueWait), [(10.0, instance(&job))]);
    let done = [&job[..], &[(attribute::RESULT, "success")]].concat();
    assert_eq!(found.timed(Histogram::RunDuration), [(60.0, instance(&done))]);
    assert_eq!(found.counted(Counter::JobsCompleted), [instance(&done)]);
    assert_eq!(found.counted(Counter::Errors), []);
    assert!(!found.timed(Histogram::ReconcileDuration).is_empty());

    let [root] = <[_; 1]>::try_from(found.spans_named("kinhin.job")).unwrap();
    let text = |key| match &root.attributes[key] {
        Value::Text(text) => text.clone(),
        Value::Number(number) => number.to_string(),
    };
    assert_eq!(text(attribute::INSTANCE), name);
    assert_eq!(text(attribute::JOB_ID), "7");
    assert_eq!(text(attribute::OUTCOME), "completed");
    let children = found.spans.iter().filter(|span| span.parent == Some(root.id));
    let mut children: Vec<_> = children.map(|span| span.name).collect();
    children.sort_unstable();
    let expected = [
        "boot_ready",
        "provision",
        "queue_wait",
        "registration",
        "run",
        "step",
        "teardown",
    ];
    assert_eq!(children, expected);
    let mut lines = found.logs.iter().rev();
    let line = lines.find(|line| line.message == "instance deleted").unwrap();
    assert_eq!(line.attributes[attribute::JOB_ID], "7");
    assert_eq!(line.attributes[attribute::INSTANCE], name);
    assert!(line.trace.is_some());
}

/// Swift counts the first one only.
async fn every_job_of_an_instance_counts(mode: Mode) {
    let (world, recorder) = started(Setup::new(mode).config(KEPT)).await;
    let name = world.until_one(VmPhase::Ready).await;
    for (count, id) in [(1, "7"), (2, "8")] {
        work(&world, &name, id).await;
        world.forge().finish_job(&name, false);
        let ended = || recorder.read().counted(Counter::JobsCompleted).len();
        world.until_so("the end of the job", |_| ended() == count).await;
        // The end can count before the status shows it, and the next job would then be taken for this one.
        let is_idle =
            |status: &FleetStatus| status.records[0].phase == VmPhase::Ready && status.records[0].job.is_none();
        world.until_so("an idle instance", is_idle).await;
    }
    world.engine.stop().await;
    let found = recorder.read();
    assert_eq!(found.counted(Counter::JobsPickedUp), [instance(&[]), instance(&[])]);
    let waits = found.timed(Histogram::QueueWait);
    assert_eq!(waits, [(10.0, instance(&[])), (10.0, instance(&[]))]);
    assert_eq!(found.counted(Counter::JobsCompleted).len(), 2);
    let root = &found.spans_named("kinhin.job")[0];
    assert_eq!(root.attributes[attribute::OUTCOME], "deleted".into());
    let second = &found.spans_named("job")[0];
    assert_eq!(second.attributes[attribute::JOB_ID], "8".into());
}

async fn a_job_cut_short_is_only_in_the_trace(mode: Mode) {
    let (world, recorder) = started(Setup::new(mode).config(KEPT)).await;
    let name = world.until_one(VmPhase::Ready).await;
    work(&world, &name, "7").await;
    world.forge().fake().set_outcome("7", JobOutcome::default());
    world.engine.stop().await;
    let found = recorder.read();
    assert_eq!(found.counted(Counter::JobsPickedUp).len(), 1);
    assert_eq!(found.counted(Counter::JobsCompleted), []);
    let root = &found.spans_named("kinhin.job")[0];
    assert_eq!(root.attributes[attribute::JOB_ID], "7".into());
    assert_eq!(root.attributes.get(attribute::RESULT), None);
}

async fn a_failure_counts_once(mode: Mode) {
    use RuntimeOperation::{AwaitReady, ExecRegistration, Provision, Teardown};
    for (step, expected, span) in [
        (Provision, "clone_failed", Some("provision failed")),
        (AwaitReady, "boot_timeout", Some("boot_ready failed")),
        (ExecRegistration, "registration_failed", Some("registration failed")),
        (Teardown, "teardown_failed", Some("teardown failed")),
    ] {
        let (world, recorder) = started(Setup::new(mode).config(SHARED)).await;
        let failure = || FakeError::new("it broke").into();
        world.docker().control().fail_next(step, failure);
        world.forge().queue(1);
        world.until_one(VmPhase::Ready).await;
        if step == Teardown {
            world.engine.stop().await;
            world.engine.start().await.unwrap();
        }
        world.stop_clean().await;
        assert_eq!(errors(&recorder), [expected]);
        let found = recorder.read();
        let mut spans = found.spans.iter().filter_map(|span| span.error.as_deref());
        assert_eq!(spans.find(|error| *error != "lifecycle failed"), span);
        let failed = found.counted(Counter::SpawnFailures);
        let expected = (step != Teardown).then(|| only(attribute::POOL, "docker"));
        assert_eq!(failed, expected.into_iter().collect::<Vec<_>>());
    }

    // One that no step had.
    let (world, recorder) = started(Setup::new(mode).config(SHARED)).await;
    *world.runtime.panics.lock().unwrap() = Some(RuntimeOperation::Provision);
    world.forge().queue(1);
    world.until_one(VmPhase::Ready).await;
    world.stop_clean().await;
    assert_eq!(errors(&recorder), ["registration_failed"]);
}

async fn an_instance_that_ends_while_it_is_made_is_no_failure(mode: Mode) {
    let (world, recorder) = started(Setup::new(mode).config(SHARED)).await;
    let mut call = world.docker().control().park_next(RuntimeOperation::Provision);
    world.forge().queue(1);
    // The engine may have looked at the queue before there was a job.
    world.engine.poll_now();
    call.reached().await;
    world.engine.pause();
    let name = world.names().remove(0);
    world.engine.delete_vm(&name).await.unwrap();
    call.release_with(kinhin_domain::RuntimeError::Cancelled);
    world.until_phase(VmPhase::Ready, 0).await;
    world.stop_clean().await;
    assert_eq!(errors(&recorder), [""; 0]);
    let found = recorder.read();
    let provision = &found.spans_named("provision")[0];
    assert_eq!(provision.error.as_deref(), Some("cancelled"));
}

async fn an_instance_that_is_lost_counts(mode: Mode) {
    let (world, recorder) = started(Setup::new(mode).config(SHARED)).await;
    world.forge().queue(1);
    let name = world.until_one(VmPhase::Ready).await;
    world.engine.pause();
    let id = InstanceNaming::default().existing_instance_id(&name).unwrap();
    world.docker().set_state(&id, InstanceState::Stopped);
    world.until_phase(VmPhase::Ready, 0).await;
    world.stop_clean().await;
    assert_eq!(errors(&recorder), ["instance_lost"]);
}

/// The scenario takes minutes, so it runs with the clock that jumps.
#[tokio::test(start_paused = true)]
async fn a_runner_that_never_comes_online_counts() {
    let (world, recorder) = recorded(Setup::new(Mode::Paused).config(SHARED), Options::default());
    world.runtime.registers.store(false, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    world.forge().queue(1);
    let removed = "deleting instance (registration timeout)";
    world.until_so("a removal", |_| world.logged(removed)).await;
    world.stop_clean().await;
    let found = recorder.read();
    assert_eq!(errors(&recorder)[0], "runner_not_registered");
    assert_eq!(
        found.counted(Counter::SpawnFailures)[0],
        only(attribute::POOL, "docker")
    );
    let root = &found.spans_named("kinhin.job")[0];
    assert_eq!(root.attributes[attribute::OUTCOME], "timeout".into());
}

async fn a_queue_that_cannot_be_read_counts(mode: Mode) {
    let (world, recorder) = started(Setup::new(mode).config(SHARED)).await;
    for (problem, expected) in [("down", "forge_api"), ("API rate limit exceeded", "rate_limited")] {
        let failure = move || FakeError::new(problem).into();
        world.forge().control().fail_next(ForgeOperation::QueuedJobs, failure);
        let is_counted = || errors(&recorder).last().is_some_and(|last| last == expected);
        world.until_so("an error", |_| is_counted()).await;
    }
    let component = &recorder.read().counted(Counter::Errors)[0][attribute::COMPONENT];
    assert_eq!(component, "forge");
    world.stop_clean().await;
}

async fn what_there_is_is_shown(mode: Mode) {
    let (world, recorder) = started(Setup::new(mode).config(SHARED)).await;
    let shown = |gauge| recorder.read().shown(gauge);
    let until = async |gauge: Gauge, expected: Vec<Series>| {
        let is_so = || shown(gauge).as_ref() == Some(&expected);
        world.until_so(gauge.as_str(), |_| is_so()).await;
    };
    let one = |value| series(Attributes::new(), value);
    world.forge().set_rate_limit(ForgeRateLimit {
        remaining: 4_000,
        limit: 5_000,
        reset_at: at(60.0),
    });
    world.forge().queue(2);
    world.forge().describe_first(named("7"));
    let name = world.until_one(VmPhase::Ready).await;
    let account = Attributes::from([
        (attribute::FORGE, "gitea".to_owned()),
        (attribute::ACCOUNT, "main".to_owned()),
    ]);
    until(Gauge::RateLimitRemaining, series(account.clone(), 4_000.0)).await;
    until(Gauge::RateLimitLimit, series(account, 5_000.0)).await;
    until(Gauge::QueueDepth, series(only(attribute::ACCOUNT, "main"), 2.0)).await;
    until(Gauge::QueueDepthByPool, series(only(attribute::POOL, "docker"), 2.0)).await;
    until(Gauge::FleetDesired, one(1.0)).await;
    until(Gauge::FleetActive, one(1.0)).await;
    until(Gauge::FleetRunning, one(1.0)).await;
    until(Gauge::FleetPaused, one(0.0)).await;
    until(Gauge::PoolCapacity, series(only(attribute::POOL, "docker"), 20.0)).await;
    assert_eq!(shown(Gauge::WarmSize), Some(Vec::new()));
    assert_eq!(shown(Gauge::SpawnHeld), Some(Vec::new()));
    let kind = |state| {
        let mut kind = instance(&[(attribute::STATE, state)]);
        kind.remove(attribute::FORGE);
        kind
    };
    until(Gauge::Workers, series(kind("ready"), 1.0)).await;
    assert!(shown(Gauge::QueueAge).unwrap()[0].value >= 70.0);
    assert!(shown(Gauge::DaemonUptime).unwrap()[0].value >= 0.0);
    assert!(shown(Gauge::ReconcileLastSuccess).unwrap()[0].value >= NOW);

    world.forge().take_job(&name);
    until(Gauge::JobsActive, one(1.0)).await;
    until(Gauge::Workers, series(kind("busy"), 1.0)).await;
    world.engine.pause();
    until(Gauge::FleetPaused, one(1.0)).await;
    world.engine.stop().await;
    assert_eq!(shown(Gauge::FleetRunning), Some(one(0.0)));
    assert_eq!(shown(Gauge::Workers), Some(Vec::new()));
}

/// A full disk, and starts that keep failing.
#[tokio::test(start_paused = true)]
async fn what_holds_back_instances_is_shown() {
    let (world, recorder) = started(Setup::new(Mode::Paused).config(SHARED)).await;
    let holds = || {
        let holds = recorder.read().shown(Gauge::SpawnHeld).unwrap_or_default().into_iter();
        holds.map(|hold| hold.attributes).collect::<Vec<_>>()
    };
    world.disk_gb.store(1, Ordering::SeqCst);
    world.forge().queue(1);
    let disk = [only(attribute::HOLD_REASON, "disk_pressure")];
    world.until_so("a full disk", |_| holds() == disk).await;
    world.disk_gb.store(1_000, Ordering::SeqCst);
    let failure = || FakeError::new("it broke").into();
    world
        .docker()
        .control()
        .fail_always(RuntimeOperation::Provision, failure);
    let mut backoff = only(attribute::HOLD_REASON, "backoff");
    backoff.insert(attribute::POOL, "docker".to_owned());
    world.until_so("a pause", |_| holds() == [backoff.clone()]).await;
    world.stop_clean().await;
}

async fn what_is_in_use_is_added_up(mode: Mode) {
    let (world, recorder) = started(Setup::new(mode).config("isolation: shared\nmax_runners: 2")).await;
    world.forge().queue(2);
    let names = world.until_phase(VmPhase::Ready, 2).await;
    for (name, cpu) in names.iter().zip([Some(50.0), Some(150.0)]) {
        let id = InstanceNaming::default().existing_instance_id(name).unwrap();
        let usage = ResourceUsage {
            cpu_percent: cpu,
            memory_used_mb: Some(512),
            memory_limit_mb: Some(4_096),
            disk_used_gb: None,
        };
        world.docker().set_usage(&id, usage);
    }
    // One that is not known any more.
    world.docker().set_usage(&crate::world::old(), ResourceUsage::default());
    let shown = |gauge| recorder.read().shown(gauge);
    let mut kind = instance(&[]);
    kind.remove(attribute::FORGE);
    let cpu = series(kind.clone(), 1.0);
    world
        .until_so("the usage", |_| shown(Gauge::RunnerCpu).as_ref() == Some(&cpu))
        .await;
    let mebibyte = 1_048_576.0;
    world
        .until_so("the limit", |_| {
            shown(Gauge::RunnerMemoryLimit) == Some(series(kind.clone(), 8_192.0 * mebibyte))
        })
        .await;
    assert_eq!(
        shown(Gauge::RunnerMemoryUsage),
        Some(series(kind.clone(), 1_024.0 * mebibyte))
    );
    let host = |gauge| shown(gauge).unwrap()[0].value;
    world
        .until_so("the disk", |_| {
            shown(Gauge::ProcessCpu).is_some_and(|cpu| !cpu.is_empty())
        })
        .await;
    world
        .until_so("the processor", |_| {
            shown(Gauge::HostCpu).is_some_and(|cpu| !cpu.is_empty())
        })
        .await;
    let gibibyte = 1_073_741_824.0;
    assert!((host(Gauge::HostCpu) - 0.5).abs() < f64::EPSILON);
    assert!((host(Gauge::HostMemoryUsage) - 8.0 * gibibyte).abs() < f64::EPSILON);
    assert!((host(Gauge::HostMemoryLimit) - 16.0 * gibibyte).abs() < f64::EPSILON);
    assert!((host(Gauge::HostDiskFree) - 1_000.0 * gibibyte).abs() < f64::EPSILON);
    assert!(host(Gauge::ProcessMemory) > mebibyte);
    world.engine.stop().await;
    assert_eq!(shown(Gauge::RunnerCpu), Some(Vec::new()));
}

async fn a_pass_that_breaks_down_counts(mode: Mode) {
    let (world, recorder) = recorded(Setup::new(mode).config(SHARED), Options::default());
    // Measuring breaks down at the same time, which only leaves its lines out.
    world.disk_gb.store(u32::MAX, Ordering::SeqCst);
    world.forge().queue(1);
    world.engine.start().await.unwrap();
    let failed = || recorder.read().counted(Counter::ReconcileErrors).len();
    world.until_so("two errors", |_| failed() >= 2).await;
    assert_eq!(recorder.read().shown(Gauge::HostDiskFree), None);
    world.engine.stop().await;
}

async fn a_repair_counts_once(mode: Mode) {
    let (world, recorder) = recorded(crate::healing::setup(mode), Options::default());
    world.repairs.lacks_agent.store(true, Ordering::SeqCst);
    world.engine.start().await.unwrap();
    let event = world.until_event(SignalKind::SetupCheck, Outcome::Pending).await;
    let pending = |count| {
        let shown = recorder.read().shown(Gauge::HealingPending);
        shown == Some(series(Attributes::new(), count))
    };
    world.until_so("a repair that waits", |_| pending(1.0)).await;
    world.engine.approve_healing(&event.id).await.unwrap();
    let counted = || recorder.read().counted(Counter::HealingActions);
    world.until_so("a repair", |_| !counted().is_empty()).await;
    world.passes(3).await;
    assert_eq!(counted(), [only(attribute::HEALING_RESULT, "succeeded")]);
    assert!(pending(0.0));
    world.stop_clean().await;

    // The next engine finds it in the journal.
    let world = world.restarted();
    world.engine.start().await.unwrap();
    world.passes(3).await;
    world.stop_clean().await;
    assert_eq!(counted().len(), 1);
}

/// `testDisabledTelemetryRecordsNothing`. Nothing is measured or asked for it either.
async fn nothing_is_recorded_while_it_is_off(mode: Mode) {
    let (world, recorder) = recorded(Setup::new(mode).config(SHARED), Options::default());
    world.log.telemetry().turn_off();
    world.engine.start().await.unwrap();
    let name = world.until_busy().await;
    world.forge().finish_job(&name, false);
    world.passes(3).await;
    world.stop_clean().await;
    assert_eq!(world.forge().control().count(ForgeOperation::JobOutcome), 0);
    assert_eq!(world.host_samples.load(Ordering::SeqCst), 0);
    let found = recorder.read();
    assert!(found.counts.is_empty() && found.times.is_empty());
    assert!(found.gauges.is_empty() && found.spans.is_empty());
}
