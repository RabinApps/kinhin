//! What the engine records about itself: `FleetEngine+Telemetry.swift` and `JobTrace.swift`. The names are in
//! [`kinhin_core::telemetry`].
//!
//! Swift counts one job for each instance, and traces the end of only one that was removed because its work was done.
//! Here every job is counted that the engine follows (see [`crate::jobs`]).

mod gauges;
mod trace;

use std::collections::{BTreeMap, BTreeSet};
use std::fmt::Display;
use std::future::Future;
use std::sync::atomic::AtomicBool;
use std::sync::{Arc, Mutex};

use kinhin_core::host::ProcessProbe;
use kinhin_core::log::Log;
use kinhin_core::telemetry::{Attributes, Component, Counter, ErrorType, Histogram, Phase, Telemetry, attribute};
use kinhin_domain::{InstanceId, JobCorrelation, JobOutcome, Timestamp, VmRecord};
use tokio_util::sync::CancellationToken;

pub(crate) use self::trace::{Seen, Trace};
use crate::fleet::Fleet;
use crate::isolation::runtime_of;
use crate::lock::lock;

/// What the engine remembers for its telemetry. Each lock is a leaf.
#[derive(Default)]
pub(crate) struct Reports {
    /// The instances with a lifecycle in this engine, until they are gone.
    traces: Mutex<BTreeMap<String, Arc<Trace>>>,
    /// The repairs that were counted. `None` before the first look: those that had ended by then are history.
    healed: Mutex<Option<BTreeSet<String>>>,
    /// When the last pass ended.
    last_pass: Mutex<Option<Timestamp>>,
    process: Arc<ProcessProbe>,
    /// Whether the gauges are being measured. That takes Docker a while, and passes can follow one another faster.
    is_measuring: AtomicBool,
}

/// What an error says about itself, and where it happened.
fn classify(problem: &str, phase: Phase) -> ErrorType {
    let problem = problem.to_lowercase();
    let has = |part| problem.contains(part);
    if has("rate limit") || has("http 429") {
        return ErrorType::RateLimited;
    }
    match phase {
        Phase::Provision => ErrorType::CloneFailure,
        Phase::BootReady if has("ssh") || has("connection refused") || has("unreachable") => ErrorType::SshUnreachable,
        Phase::BootReady => ErrorType::BootTimeout,
        Phase::Registration => ErrorType::RegistrationFailure,
        Phase::Teardown => ErrorType::TeardownFailure,
        Phase::Run => ErrorType::Unknown,
    }
}

impl Fleet {
    pub(crate) fn telemetry(&self) -> &Telemetry {
        self.parts.log.telemetry()
    }

    /// The log for a line about `component`. That of an instance says which job and trace the line belongs to.
    pub(crate) fn log_of(&self, component: &str) -> Log {
        let trace = self.trace(component);
        trace.map_or_else(
            || self.parts.log.clone(),
            |trace| self.parts.log.in_context(trace.context()),
        )
    }

    /// Follows the instance of `record` from now on, unless that is so already.
    pub(crate) fn begin_trace(&self, record: &VmRecord) {
        let attributes = self.attributes_of(Some(record));
        let now = self.now.clock().wall();
        let mut traces = lock(&self.reports.traces);
        let trace = traces.entry(record.id.clone());
        trace.or_insert_with(|| Arc::new(Trace::new(self.telemetry(), &record.id, &attributes, now)));
    }

    pub(crate) fn trace(&self, id: &str) -> Option<Arc<Trace>> {
        lock(&self.reports.traces).get(id).cloned()
    }

    /// The instance `id` is gone.
    pub(crate) fn end_trace(&self, id: &InstanceId) {
        let trace = lock(&self.reports.traces).remove(id.as_str());
        if let Some(trace) = trace {
            trace.finish(self.now.clock().wall());
        }
    }

    /// The kind of `record`'s instance: where it runs, from which image and with which labels.
    fn kind_of(&self, record: Option<&VmRecord>) -> Attributes {
        let settings = &self.parts.settings;
        let runtime = record.map_or(settings.pools.default().runtime, runtime_of);
        let mut labels = settings
            .labels_on(runtime, record.and_then(|record| record.pool.as_deref()))
            .to_vec();
        labels.sort_unstable();
        let image = record.and_then(|record| record.image.clone());
        Attributes::from([
            (attribute::POOL, runtime.as_str().to_owned()),
            (attribute::IMAGE, image.unwrap_or_else(|| "default".to_owned())),
            // They come from the config, so there are only a few.
            (attribute::LABELS, labels.join(",")),
        ])
    }

    /// What the metrics of an instance are counted by.
    fn attributes_of(&self, record: Option<&VmRecord>) -> Attributes {
        let mut attributes = self.kind_of(record);
        let account = record.and_then(|record| record.platform.clone());
        attributes.insert(attribute::FORGE, account.unwrap_or_default());
        attributes
    }

    /// Does `work`, the part `phase` of the life of `id`, and records how long it took. One that fails counts as an
    /// error, unless `cancel` ended it.
    pub(crate) async fn timed<T, E: Display>(
        &self,
        phase: Phase,
        id: &InstanceId,
        cancel: Option<&CancellationToken>,
        work: impl Future<Output = Result<T, E>>,
    ) -> Result<T, E> {
        let (began, clock) = (self.now.clock().wall(), self.now.clock().elapsed());
        let result = work.await;
        let seconds = self.now.clock().elapsed().saturating_sub(clock).as_secs_f64();
        let problem = result.as_ref().err().map(ToString::to_string);
        let is_cancelled = problem.is_some() && cancel.is_some_and(CancellationToken::is_cancelled);
        if let Some(trace) = self.trace(id.as_str()) {
            let failed = format!("{} failed", phase.as_str());
            let error = problem
                .as_ref()
                .map(|_| if is_cancelled { "cancelled" } else { failed.as_str() });
            trace.add_phase(phase, began, self.now.clock().wall(), error);
        }
        match problem {
            None => {
                let mut attributes = self.attributes_of(self.store.get(id.as_str()).as_ref());
                let histogram = if phase == Phase::Teardown {
                    Histogram::TeardownDuration
                } else {
                    attributes.insert(attribute::PHASE, phase.metric_name().to_owned());
                    Histogram::PhaseDuration
                };
                self.telemetry().record(histogram, seconds, attributes);
            }
            Some(_) if is_cancelled => {}
            Some(problem) => self.count_failure(id.as_str(), &problem, phase),
        }
        result
    }

    /// Counts what went wrong with the instance `id`, once.
    pub(crate) fn count_failure(&self, id: &str, problem: &str, phase: Phase) {
        if self.trace(id).is_none_or(|trace| trace.is_first_error()) {
            self.count_error(classify(problem, phase));
        }
    }

    /// Counts something that went wrong with an instance.
    pub(crate) fn count_error(&self, error: ErrorType) {
        self.telemetry().count_error(error, Component::Lifecycle);
    }

    /// The queue of an account could not be read.
    pub(crate) fn count_unread_queue(&self, problem: &str) {
        let error = match classify(problem, Phase::Run) {
            ErrorType::RateLimited => ErrorType::RateLimited,
            _ => ErrorType::ForgeApiFailure,
        };
        self.telemetry().count_error(error, Component::Forge);
    }

    /// `jobs` more were taken by the runners of `id`.
    pub(crate) fn count_pickups(&self, id: &InstanceId, jobs: usize) {
        if jobs > 0 && self.telemetry().is_on() {
            let attributes = self.attributes_of(self.store.get(id.as_str()).as_ref());
            for _ in 0..jobs {
                self.telemetry().count(Counter::JobsPickedUp, attributes.clone());
            }
        }
    }

    /// The forge said for how long the job `named` waited for the instance of `record`.
    pub(crate) fn record_wait(&self, record: &VmRecord, named: &JobCorrelation) {
        if let Some((queued, started)) = named.enqueued_at.zip(named.started_at) {
            let attributes = self.job_attributes(record, named);
            // One that is negative is left out.
            self.telemetry()
                .record(Histogram::QueueWait, started.seconds_since(queued), attributes);
        }
    }

    /// A job is over. It took what the forge says, or else what was `observed`, in seconds.
    pub(crate) fn count_finished(
        &self,
        record: &VmRecord,
        named: &JobCorrelation,
        outcome: &JobOutcome,
        observed: Option<f64>,
    ) {
        let mut attributes = self.job_attributes(record, named);
        let result = outcome.result.map_or("unknown", |result| result.as_str());
        attributes.insert(attribute::RESULT, result.to_owned());
        let told = outcome.started_at.zip(outcome.completed_at);
        let told = told
            .map(|(start, end)| end.seconds_since(start))
            .filter(|seconds| *seconds >= 0.0);
        if let Some(seconds) = told.or(observed) {
            self.telemetry()
                .record(Histogram::RunDuration, seconds, attributes.clone());
        }
        self.telemetry().count(Counter::JobsCompleted, attributes);
    }

    /// What the metrics of a job are counted by: the same as its instance, and what `telemetry.job_attributes` adds.
    fn job_attributes(&self, record: &VmRecord, named: &JobCorrelation) -> Attributes {
        let mut attributes = self.attributes_of(Some(record));
        let options = self.telemetry().options();
        let repository = named.repository.clone().filter(|_| options.by_repository);
        attributes.extend(repository.map(|value| (attribute::REPOSITORY, value)));
        let workflow = named.workflow.clone().filter(|_| options.by_workflow);
        attributes.extend(workflow.map(|value| (attribute::WORKFLOW, value)));
        attributes
    }

    /// A pass of the engine ended after `seconds`, or broke down.
    pub(crate) fn count_pass(&self, seconds: f64, is_done: bool) {
        if is_done {
            *lock(&self.reports.last_pass) = Some(self.now.get());
            self.telemetry()
                .record(Histogram::ReconcileDuration, seconds, Attributes::new());
        } else {
            self.telemetry().count(Counter::ReconcileErrors, Attributes::new());
        }
    }

    /// The image was made again in `seconds`, or that failed.
    pub(crate) fn count_bake(&self, seconds: f64, is_done: bool) {
        let outcome = if is_done { "success" } else { "failure" };
        let attributes = Attributes::from([
            (attribute::IMAGE, self.parts.settings.docker_image().to_owned()),
            (attribute::OUTCOME, outcome.to_owned()),
        ]);
        self.telemetry()
            .record(Histogram::ImageBakeDuration, seconds, attributes.clone());
        self.telemetry().count(Counter::ImageBakes, attributes);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `TelemetryErrorsTests`
    #[test]
    fn an_error_is_one_of_a_few_kinds() {
        for (problem, phase, expected) in [
            (
                "GitHub API rate limit exceeded",
                Phase::Provision,
                ErrorType::RateLimited,
            ),
            ("HTTP 429 Too Many Requests", Phase::Run, ErrorType::RateLimited),
            ("no space left", Phase::Provision, ErrorType::CloneFailure),
            ("it did not start in time", Phase::BootReady, ErrorType::BootTimeout),
            ("SSH: timed out", Phase::BootReady, ErrorType::SshUnreachable),
            ("Connection refused", Phase::BootReady, ErrorType::SshUnreachable),
            ("the host is unreachable", Phase::BootReady, ErrorType::SshUnreachable),
            ("exit 1", Phase::Registration, ErrorType::RegistrationFailure),
            ("exit 1", Phase::Teardown, ErrorType::TeardownFailure),
            ("exit 1", Phase::Run, ErrorType::Unknown),
        ] {
            assert_eq!(classify(problem, phase), expected, "{problem}");
        }
    }
}
