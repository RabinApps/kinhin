//! Recording how long a finished job took. `TimingIngest.swift`.

use std::collections::VecDeque;

use kinhin_domain::{FinishedJob, InstanceId, JobCorrelation, JobOutcome, RuntimeId, Timestamp};

use super::store::JobTiming;
use crate::fleet::Fleet;
use crate::lock::lock;

/// What this engine recorded, oldest first. A rebuild after someone cleared the history starts from this.
#[derive(Default)]
pub(super) struct Recorded(VecDeque<JobTiming>);

impl Recorded {
    /// Adds `job`, and drops the oldest beyond `most`.
    fn add(&mut self, job: JobTiming, most: usize) {
        self.0.push_back(job);
        while self.0.len() > most {
            self.0.pop_front();
        }
    }

    pub(super) fn all(&self) -> Vec<JobTiming> {
        self.0.iter().cloned().collect()
    }
}

impl JobTiming {
    /// What `outcome` and `job` say about a job. `observed` is how long it was seen to run, for a forge that gives no
    /// times. `None` when nobody knows how long it took: such a record would be of no use, and would keep a rebuild from
    /// adding the job with its times.
    fn new(
        forge: &str,
        runtime: Option<RuntimeId>,
        job: JobCorrelation,
        outcome: JobOutcome,
        observed: Option<f64>,
        now: Timestamp,
    ) -> Option<Self> {
        let started = outcome.started_at.or(job.started_at);
        let completed = outcome.completed_at.or(job.completed_at);
        let between = |from: Option<Timestamp>, to: Option<Timestamp>| {
            from.zip(to).map(|(from, to)| to.seconds_since(from).max(0.0))
        };
        Some(Self {
            captured_at: now,
            forge: forge.to_owned(),
            run_id: job.run_id.filter(|id| !id.is_empty()),
            job_id: job.job_id.filter(|id| !id.is_empty()),
            runtime,
            seconds: between(started, completed).or(observed)?,
            queue_seconds: between(job.enqueued_at, started),
            result: outcome.result,
            steps: outcome.steps,
        })
    }

    /// A job that `account`'s forge lists. It counts from when it ended.
    pub(super) fn from_history(account: &str, job: FinishedJob) -> Option<Self> {
        let FinishedJob { correlation, outcome } = job;
        let completed = outcome.completed_at.or(correlation.completed_at)?;
        Self::new(account, None, correlation, outcome, None, completed)
    }
}

impl Fleet {
    /// Whether finished jobs are recorded.
    pub(crate) fn records_jobs(&self) -> bool {
        self.eta.settings.enabled
    }

    /// Records a job that ended. The rest is as in [`JobTiming::new`].
    pub(crate) async fn record_job(
        &self,
        id: &InstanceId,
        forge: &str,
        runtime: RuntimeId,
        job: &JobCorrelation,
        outcome: &JobOutcome,
        observed: Option<f64>,
    ) {
        if !self.records_jobs() {
            return;
        }
        let (job, outcome, now) = (job.clone(), outcome.clone(), self.now.get());
        let Some(timing) = JobTiming::new(forge, Some(runtime), job, outcome, observed, now) else {
            self.info(
                id.as_str(),
                "nobody knows how long its job took, so no estimate counts it",
            );
            return;
        };
        if !timing.steps.is_empty() && [&timing.run_id, &timing.job_id].contains(&&None) {
            self.info(
                "eta",
                "the steps of a finished job are not recorded: its forge gives it no id",
            );
        }
        lock(&self.eta.recorded).add(timing.clone(), self.eta.most());
        self.try_history(move |store, window, now| store.write(&timing, window, now))
            .await;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn completed(job_id: &str, seconds: f64) -> FinishedJob {
        let at = |seconds| Timestamp::from_unix_seconds(1_797_000_000.0 + seconds).ok();
        FinishedJob {
            correlation: JobCorrelation {
                job_id: Some(job_id.to_owned()),
                run_id: Some(String::new()),
                enqueued_at: at(-5.0),
                started_at: at(0.0),
                completed_at: at(seconds),
                ..JobCorrelation::default()
            },
            outcome: JobOutcome::default(),
        }
    }

    #[test]
    fn a_listed_job_counts_from_its_end() {
        let job = JobTiming::from_history("main", completed("7", 45.0)).unwrap();
        assert_eq!((job.seconds, job.queue_seconds, job.runtime), (45.0, Some(5.0), None));
        assert_eq!((job.run_id, job.job_id.as_deref()), (None, Some("7")));
        assert_eq!(job.captured_at.to_iso8601(), "2026-12-11T14:40:45Z");

        let mut unknown = completed("7", 45.0);
        unknown.correlation.started_at = None;
        assert_eq!(JobTiming::from_history("main", unknown.clone()), None);
        unknown.correlation.completed_at = None;
        assert_eq!(JobTiming::from_history("main", unknown), None);
    }

    #[test]
    fn only_the_newest_records_are_remembered() {
        let mut recorded = Recorded::default();
        for id in ["1", "2", "3"] {
            recorded.add(JobTiming::from_history("main", completed(id, 1.0)).unwrap(), 2);
        }
        let ids: Vec<_> = recorded.all().into_iter().filter_map(|job| job.job_id).collect();
        assert_eq!(ids, ["2", "3"]);
    }
}
