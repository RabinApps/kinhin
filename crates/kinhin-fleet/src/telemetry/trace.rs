//! The trace of one instance, from its start to its end. `JobTrace.swift`.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use kinhin_core::log::Context;
use kinhin_core::telemetry::{Attributes, OpenSpan, Phase, Telemetry, Value, attribute};
use kinhin_domain::{JobCorrelation, JobOutcome, PipelineStepState, Timestamp};

use crate::lock::lock;

/// A trace, and what log lines say about the job. It is recorded once the instance is gone and nobody holds this any
/// more: what became of its job may only be known after that.
pub(crate) struct Trace {
    context: Arc<Context>,
    /// A leaf lock, held to add something.
    state: Mutex<State>,
    has_error: AtomicBool,
}

#[derive(Default)]
struct State {
    /// `None` when nobody wants the trace.
    root: Option<OpenSpan>,
    /// Whether the root says which job ran. That is the first one; another one gets a span of its own.
    has_job: bool,
    /// Why the instance is removed.
    result: Option<&'static str>,
    /// When it was gone.
    end: Option<SystemTime>,
}

/// A job, as far as anyone knows.
pub(crate) struct Seen<'a> {
    pub(crate) named: &'a JobCorrelation,
    pub(crate) outcome: &'a JobOutcome,
    /// When this engine saw it begin.
    pub(crate) began: Option<Timestamp>,
    /// Whether the instance itself told the outcome.
    pub(crate) is_told: bool,
    /// Whether it is over, rather than cut short.
    pub(crate) is_over: bool,
}

impl Trace {
    /// The trace of the instance `id`, whose metrics are counted by `attributes`.
    pub(super) fn new(telemetry: &Telemetry, id: &str, attributes: &Attributes, now: SystemTime) -> Self {
        let mut root = telemetry.trace("kinhin.job", now);
        if let Some(root) = &mut root {
            root.set(attribute::INSTANCE, id);
            root.set(attribute::RUNNER, id);
            for (key, value) in attributes {
                root.set(key, value.as_str());
            }
        }
        Self {
            context: Arc::new(Context::new(id, root.as_ref().map(OpenSpan::context))),
            state: Mutex::new(State {
                root,
                ..State::default()
            }),
            has_error: AtomicBool::new(false),
        }
    }

    pub(super) fn context(&self) -> Arc<Context> {
        Arc::clone(&self.context)
    }

    /// Whether no error of the instance was counted yet. Several layers see the same one.
    pub(super) fn is_first_error(&self) -> bool {
        !self.has_error.swap(true, Ordering::Relaxed)
    }

    /// Names the job in the log lines from now on.
    pub(crate) fn name_job(&self, job: &JobCorrelation) {
        if let Some(name) = &job.job_name {
            self.context.set_job(name.clone());
        }
        if let Some(id) = &job.job_id {
            self.context.set_job_id(id.clone());
        }
    }

    pub(super) fn add_phase(&self, phase: Phase, start: SystemTime, end: SystemTime, error: Option<&str>) {
        if let Some(root) = &lock(&self.state).root {
            root.child(phase.as_str(), start).end(end, error);
        }
    }

    /// Adds a job that ended.
    pub(crate) fn add_job(&self, seen: &Seen<'_>, now: SystemTime) {
        let Seen { named, outcome, .. } = seen;
        let mut state = lock(&self.state);
        let State { root, has_job, .. } = &mut *state;
        let Some(root) = root else {
            return;
        };
        let start = outcome.started_at.or(named.started_at);
        let queued = named.enqueued_at.zip(start).filter(|(queued, start)| start >= queued);
        let end = outcome.completed_at.or(named.completed_at).map_or(now, moment);
        if std::mem::replace(has_job, true) {
            let first = start.or(seen.began).or(named.enqueued_at).map_or(now, moment);
            let mut job = root.child("job", queued.map_or(first, |(queued, _)| moment(queued)));
            describe(&mut job, seen, queued);
            job.end(end, None);
            return;
        }
        describe(root, seen, queued);
        if let Some(began) = seen.began {
            root.child(Phase::Run.as_str(), moment(began)).end(end, None);
        } else if let Some(start) = start.filter(|_| seen.is_told) {
            let mut run = root.child(Phase::Run.as_str(), moment(start));
            run.set(attribute::SOURCE, "guest");
            run.end(end, None);
        }
    }

    /// The instance is about to be removed for this reason. The first one counts.
    pub(crate) fn leave(&self, reason: &str) {
        lock(&self.state).result.get_or_insert(result_of(reason));
    }

    /// The instance is gone.
    pub(super) fn finish(&self, now: SystemTime) {
        lock(&self.state).end = Some(now);
    }
}

impl Drop for Trace {
    /// An engine that leaves the instance to another one records nothing: it did not see the end.
    fn drop(&mut self) {
        let state = std::mem::take(&mut *lock(&self.state));
        if let Some((mut root, end)) = state.root.zip(state.end) {
            let result = state.result.unwrap_or("deleted");
            root.set(attribute::OUTCOME, result);
            root.end(end, (result == "failed").then_some("lifecycle failed"));
        }
    }
}

/// Writes what is known about a job into `span`, with how long it waited and its steps.
fn describe(span: &mut OpenSpan, seen: &Seen<'_>, queued: Option<(Timestamp, Timestamp)>) {
    let Seen { named, outcome, .. } = seen;
    span.set_known(attribute::RUN_ID, named.run_id.as_deref());
    if let Some(attempt) = named.run_attempt {
        span.set(attribute::RUN_ATTEMPT, Value::Number(attempt));
    }
    span.set_known(attribute::JOB_ID, named.job_id.as_deref());
    span.set_known(attribute::WORKFLOW, named.workflow.as_deref());
    span.set_known(attribute::TASK, named.job_name.as_deref());
    span.set_known(attribute::REPOSITORY, named.repository.as_deref());
    if seen.is_over {
        span.set(
            attribute::RESULT,
            outcome.result.map_or("unknown", |result| result.as_str()),
        );
    }
    if let Some((queued, started)) = queued {
        let mut wait = span.child("queue_wait", moment(queued));
        wait.set(attribute::SOURCE, "provider");
        wait.end(moment(started), None);
    }
    for step in &outcome.steps {
        let times = step.started_at.zip(step.finished_at);
        let times = times.map(|(start, end)| (start.timestamp(), end.timestamp()));
        if let Some((start, end)) = times.filter(|(start, end)| end >= start) {
            let mut one = span.child("step", moment(start));
            one.set(attribute::TASK, step.name.as_str());
            one.set(attribute::SOURCE, "provider");
            one.end(
                moment(end),
                (step.state == PipelineStepState::Failed).then_some("step failed"),
            );
        }
    }
}

/// `time` for a span. One before 1970 is not that of a job.
fn moment(time: Timestamp) -> SystemTime {
    UNIX_EPOCH + Duration::try_from_secs_f64(time.unix_seconds()).unwrap_or_default()
}

/// What an instance that is removed for `reason` came to. A reason can say anything, so it is not sent itself.
fn result_of(reason: &str) -> &'static str {
    if reason == crate::lifecycle::FINISHED {
        "completed"
    } else if reason.starts_with("failed") {
        "failed"
    } else if reason.starts_with("scale down") || reason == "cancelled remotely" {
        "scaled_down"
    } else if reason.contains("evicted") {
        "evicted"
    } else if reason.contains("timeout") {
        "timeout"
    } else {
        "deleted"
    }
}

#[cfg(test)]
mod tests {
    use kinhin_core::telemetry::Options;
    use kinhin_domain::{JobResult, PipelineStep};
    use kinhin_testkit::telemetry::Recorder;

    use super::*;

    fn at(seconds: u32) -> Timestamp {
        Timestamp::from_unix_seconds(1_797_000_000.0 + f64::from(seconds)).unwrap()
    }

    fn named(id: &str) -> JobCorrelation {
        JobCorrelation {
            run_id: Some("5".to_owned()),
            run_attempt: Some(2),
            job_id: Some(id.to_owned()),
            job_name: Some("build".to_owned()),
            enqueued_at: Some(at(1)),
            started_at: Some(at(4)),
            ..JobCorrelation::default()
        }
    }

    fn seen<'a>(named: &'a JobCorrelation, outcome: &'a JobOutcome) -> Seen<'a> {
        Seen {
            named,
            outcome,
            began: Some(at(5)),
            is_told: false,
            is_over: true,
        }
    }

    fn text(value: &str) -> Value {
        value.into()
    }

    /// `JobTraceTests`
    #[test]
    fn a_trace_has_every_job_of_its_instance() {
        let telemetry = Telemetry::default();
        let recorder = Recorder::of(&telemetry, Options::default());
        let pool = Attributes::from([(attribute::POOL, "docker".to_owned())]);
        let trace = Trace::new(&telemetry, "kinhin-1-aa", &pool, moment(at(0)));
        trace.add_phase(Phase::Provision, moment(at(0)), moment(at(1)), Some("provision failed"));
        let step = |start: Option<u32>, end, state| PipelineStep {
            started_at: start.map(|it| at(it).into()),
            finished_at: Some(at(end).into()),
            ..PipelineStep::new("compile", state)
        };
        let outcome = JobOutcome {
            result: Some(JobResult::Failure),
            started_at: Some(at(4)),
            completed_at: Some(at(9)),
            steps: vec![
                step(Some(5), 8, PipelineStepState::Failed),
                step(Some(8), 9, PipelineStepState::Succeeded),
                step(None, 9, PipelineStepState::Succeeded),
                step(Some(9), 8, PipelineStepState::Succeeded),
            ],
        };
        trace.name_job(&named("1"));
        trace.add_job(&seen(&named("1"), &outcome), moment(at(20)));
        // Its name, and nothing else, is known.
        let bare = JobCorrelation {
            job_name: Some("lint".to_owned()),
            ..JobCorrelation::default()
        };
        let unknown = JobOutcome::default();
        let cut = Seen {
            is_over: false,
            ..seen(&bare, &unknown)
        };
        trace.add_job(&cut, moment(at(20)));
        trace.add_job(&seen(&named("3"), &unknown), moment(at(21)));
        trace.leave("jobs finished");
        trace.leave("retrying failed teardown");
        trace.finish(moment(at(30)));
        assert!(trace.is_first_error() && !trace.is_first_error());
        assert!(
            recorder.read().spans_named("kinhin.job").is_empty(),
            "someone may still add to it"
        );
        drop(trace);

        let found = recorder.read();
        let [root] = <[_; 1]>::try_from(found.spans_named("kinhin.job")).unwrap();
        assert_eq!((root.start, root.end), (moment(at(0)), moment(at(30))));
        let expected = [
            (attribute::INSTANCE, text("kinhin-1-aa")),
            (attribute::RUNNER, text("kinhin-1-aa")),
            (attribute::POOL, text("docker")),
            (attribute::RUN_ID, text("5")),
            (attribute::RUN_ATTEMPT, Value::Number(2)),
            (attribute::JOB_ID, text("1")),
            (attribute::TASK, text("build")),
            (attribute::RESULT, text("failure")),
            (attribute::OUTCOME, text("completed")),
        ];
        assert_eq!(root.attributes, expected.into());
        assert_eq!(root.error, None);
        let [provision] = <[_; 1]>::try_from(found.spans_named("provision")).unwrap();
        assert_eq!(provision.error.as_deref(), Some("provision failed"));
        let [run] = <[_; 1]>::try_from(found.spans_named("run")).unwrap();
        assert_eq!((run.start, run.end), (moment(at(5)), moment(at(9))));
        let steps = found.spans_named("step");
        assert_eq!(steps.len(), 2, "one without its times has no place");
        assert_eq!(steps[0].error.as_deref(), Some("step failed"));
        assert_eq!(steps[1].error, None);

        let jobs = found.spans_named("job");
        assert_eq!(
            jobs.iter().map(|job| job.start).collect::<Vec<_>>(),
            [moment(at(5)), moment(at(1))]
        );
        assert_eq!(jobs[0].attributes, [(attribute::TASK, text("lint"))].into());
        assert_eq!(jobs[1].attributes[attribute::RESULT], text("unknown"));
        assert_eq!(jobs[1].end, moment(at(21)));
        let waits = found.spans_named("queue_wait");
        assert_eq!(
            waits.iter().map(|wait| wait.parent).collect::<Vec<_>>(),
            [Some(root.id), Some(jobs[1].id)]
        );
        assert_eq!((waits[0].start, waits[0].end), (moment(at(1)), moment(at(4))));
    }

    #[test]
    fn a_job_nobody_saw_runs_as_long_as_its_instance_says() {
        for (is_told, expected) in [(true, 1), (false, 0)] {
            let telemetry = Telemetry::default();
            let recorder = Recorder::of(&telemetry, Options::default());
            let trace = Trace::new(&telemetry, "kinhin-1-aa", &Attributes::new(), UNIX_EPOCH);
            let nothing = JobCorrelation::default();
            let outcome = JobOutcome {
                started_at: Some(at(1)),
                completed_at: Some(at(2)),
                ..JobOutcome::default()
            };
            let seen = Seen {
                began: None,
                is_told,
                ..seen(&nothing, &outcome)
            };
            trace.add_job(&seen, moment(at(3)));
            trace.name_job(&nothing);
            // Another engine goes on with it.
            drop(trace);
            assert_eq!(recorder.read().spans.len(), expected);
        }
    }

    /// `testTraceResultIsBounded`
    #[test]
    fn a_reason_is_one_of_a_few() {
        for (reason, expected) in [
            ("jobs finished", "completed"),
            ("failed: no space", "failed"),
            ("scale down", "scaled_down"),
            ("cancelled remotely", "scaled_down"),
            ("evicted for a job", "evicted"),
            ("registration timeout", "timeout"),
            ("manual delete", "deleted"),
        ] {
            assert_eq!(result_of(reason), expected);
        }
        let telemetry = Telemetry::default();
        let recorder = Recorder::of(&telemetry, Options::default());
        for reason in ["failed: no space", ""] {
            let trace = Trace::new(&telemetry, "kinhin-1-aa", &Attributes::new(), UNIX_EPOCH);
            if !reason.is_empty() {
                trace.leave(reason);
            }
            trace.finish(UNIX_EPOCH);
        }
        let found = recorder.read().spans;
        assert_eq!(found[0].error.as_deref(), Some("lifecycle failed"));
        assert_eq!(found[1].attributes[attribute::OUTCOME], text("deleted"));
    }

    /// `testDisabledTelemetryRecordsNothing`
    #[test]
    fn without_telemetry_only_the_log_knows_the_job() {
        let trace = Trace::new(&Telemetry::default(), "kinhin-1-aa", &Attributes::new(), UNIX_EPOCH);
        trace.name_job(&named("1"));
        trace.add_phase(Phase::Provision, UNIX_EPOCH, UNIX_EPOCH, None);
        trace.add_job(&seen(&named("1"), &JobOutcome::default()), UNIX_EPOCH);
        trace.finish(UNIX_EPOCH);
        assert!(lock(&trace.state).root.is_none());
    }
}
