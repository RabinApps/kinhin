//! The estimates as clients see them. `FleetEngine+ETA.swift` and `FleetEngine+ETAEstimates.swift`.

use std::collections::BTreeMap;

use kinhin_domain::{PipelineDetail, PipelineStepState, ReferenceDate, RuntimeId, VmRecord};
use kinhin_plan::eta::{self, Estimate, History, JobMeans, QueuedJob, RunningJob, StepMeans};

use super::store::Jobs;
use crate::fleet::Fleet;
use crate::isolation::runtime_of;
use crate::settings::Settings;

/// What is known about the time the queue needs.
#[derive(Clone, Debug, PartialEq)]
pub struct EtaStatus {
    /// Whether jobs are recorded.
    pub enabled: bool,
    /// Whether the history has any job in the last `lookback_days`, one that failed included.
    pub is_built: bool,
    /// How many jobs count.
    pub samples: usize,
    /// How many an estimate needs.
    pub min_samples: usize,
    /// How many days a job counts.
    pub lookback_days: u32,
    /// How many jobs wait.
    pub queue_depth: usize,
    /// How many the fleet can run at once.
    pub job_capacity: usize,
    /// The estimate, once there are enough jobs.
    pub estimate: Option<Estimate>,
}

impl Settings {
    /// How many jobs each runtime can run at once. They share the limit of the fleet.
    fn job_slots(&self) -> BTreeMap<RuntimeId, usize> {
        let slots = usize::try_from(self.bounds.job_capacity(self.runners)).unwrap_or(0);
        let runtimes = [RuntimeId::Docker, RuntimeId::Host].into_iter();
        let used = runtimes.filter(|runtime| self.runs(*runtime));
        used.map(|runtime| (runtime, slots)).collect()
    }
}

/// The jobs in `record`'s instance.
fn running_jobs(record: VmRecord) -> Vec<RunningJob> {
    let runtime = runtime_of(&record);
    let vm = record.id;
    let job = |runner: String, started_at: Option<ReferenceDate>| RunningJob {
        vm: vm.clone(),
        runner,
        runtime,
        started_at: started_at.map(ReferenceDate::timestamp),
    };
    match (record.running_jobs, record.job) {
        (Some(stamps), _) => {
            let jobs = stamps.into_iter().map(|stamp| job(stamp.runner, stamp.started_at));
            jobs.collect()
        }
        // From an engine that wrote only the name.
        (None, Some(_)) => vec![job(vm.clone(), None)],
        (None, None) => Vec::new(),
    }
}

impl Fleet {
    async fn finished_jobs(&self) -> Jobs {
        if !self.eta.settings.enabled {
            return Jobs::default();
        }
        let jobs = self.try_history(|store, window, _| store.jobs(window)).await;
        jobs.unwrap_or_default()
    }

    pub(crate) async fn eta_status(&self) -> EtaStatus {
        let Jobs { is_built, samples } = self.finished_jobs().await;
        let status = self.board.read();
        let queued = status.queued_jobs.into_iter().map(|job| QueuedJob {
            id: Some(job.id),
            runtime: Some(job.pool),
        });
        let queued: Vec<_> = queued.collect();
        let running: Vec<_> = self.store.all().into_iter().flat_map(running_jobs).collect();
        let slots = self.parts.settings.job_slots();
        // Each runtime could use the whole limit of the fleet, and together they cannot pass it.
        let job_capacity = slots.values().copied().max().unwrap_or(0);
        let history = History {
            samples: &samples,
            min_samples: self.eta.fewest(),
            lookback_days: self.eta.lookback_days(),
        };
        let fleet = eta::Fleet {
            queue_depth: status.queue_depth,
            queued: &queued,
            running: &running,
            job_capacity,
            slots: &slots,
        };
        EtaStatus {
            enabled: self.eta.settings.enabled,
            is_built,
            samples: samples.len(),
            min_samples: history.min_samples,
            lookback_days: history.lookback_days,
            queue_depth: status.queue_depth,
            job_capacity,
            estimate: eta::estimate(&history, &fleet, self.now.get()),
        }
    }

    /// `detail`, the pipeline of `record`'s instance, with how long its jobs and steps typically take. Those that are over
    /// get none.
    pub(crate) async fn with_estimates(&self, mut detail: PipelineDetail, record: &VmRecord) -> PipelineDetail {
        let jobs = self.finished_jobs().await;
        let Some(means) = JobMeans::new(&jobs.samples, self.eta.fewest()) else {
            return detail;
        };
        let steps = self.try_history(|store, window, _| store.steps(window)).await;
        let steps = StepMeans::new(&steps.unwrap_or_default());
        let runtime = Some(runtime_of(record));
        let is_open = |state: PipelineStepState| !state.is_finished();
        for job in &mut detail.jobs {
            job.estimated_duration_seconds = is_open(job.state).then(|| means.of(runtime));
            for step in &mut job.steps {
                let mean = steps.of(runtime, &step.name);
                step.estimated_duration_seconds = mean.filter(|_| is_open(step.state));
            }
        }
        detail
    }
}
