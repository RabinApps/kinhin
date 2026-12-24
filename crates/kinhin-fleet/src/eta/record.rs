//! Recording how long a finished job took. `TimingIngest.swift`, and `noteJobPickedUp` and its neighbours in
//! `FleetEngine+Telemetry.swift`.

use std::collections::{BTreeSet, VecDeque};
use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::{FinishedJob, Forge, InstanceId, JobCorrelation, JobOutcome, RuntimeId, Timestamp};
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::store::JobTiming;
use crate::fleet::Fleet;
use crate::lock::lock;

/// How many looks at a runner to wait before each new question about a job that just ended: its state changes a moment
/// after its runner leaves.
const PAUSES: [u32; 7] = [1, 1, 1, 2, 2, 3, 5];

/// What is known about the first job of an instance.
#[derive(Clone, Debug, Default)]
pub(super) struct Followed {
    job: Option<JobCorrelation>,
    /// When its runner was first seen busy, on the clock that runs while the machine sleeps. `None` when it was busy
    /// before this engine looked, so nobody knows since when.
    began: Option<Duration>,
    /// How its last job went, where only the instance itself knows that.
    outcome: Option<JobOutcome>,
}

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
    /// The runner of `id` just took a job.
    pub(crate) fn job_began(&self, id: &InstanceId) {
        if !self.eta.settings.enabled {
            return;
        }
        let now = self.now.clock().elapsed();
        let is_unnamed = {
            let mut followed = lock(&self.eta.followed);
            let followed = followed.entry(id.clone()).or_default();
            followed.began.get_or_insert(now);
            followed.job.is_none()
        };
        // Only a look at the running jobs tells which one it is, and a short job can be over before the next.
        if is_unnamed {
            self.wake.notify_one();
        }
    }

    /// The forge says that `job` runs on `id`. The first one it names is the one that is recorded, as in Swift. Later
    /// looks can know more about it.
    pub(crate) fn job_named(&self, id: &InstanceId, job: &JobCorrelation) {
        if !self.eta.settings.enabled {
            return;
        }
        let mut followed = lock(&self.eta.followed);
        let first = &mut followed.entry(id.clone()).or_default().job;
        if first.as_ref().is_none_or(|first| first.job_id == job.job_id) {
            *first = Some(job.clone());
        }
    }

    /// The instance `id` says how its last job went.
    pub(crate) fn job_told(&self, id: &InstanceId, outcome: JobOutcome) {
        if self.eta.settings.enabled {
            lock(&self.eta.followed).entry(id.clone()).or_default().outcome = Some(outcome);
        }
    }

    /// Forgets the instances that are not in `ids`.
    pub(crate) fn follow_only(&self, ids: &BTreeSet<&str>) {
        lock(&self.eta.followed).retain(|id, _| ids.contains(id.as_str()));
    }

    /// The instance `id` on `runtime` ran its jobs for `forge` and is about to be removed. Records its job beside that.
    pub(crate) fn job_finished(self: &Arc<Self>, id: &InstanceId, runtime: RuntimeId, forge: Arc<dyn Forge>) {
        if !self.eta.settings.enabled {
            return;
        }
        let followed = lock(&self.eta.followed).remove(id).unwrap_or_default();
        let ended = self.now.clock().elapsed();
        let observed = followed.began.map(|began| ended.saturating_sub(began).as_secs_f64());
        let run = lock(&self.run).clone();
        let (fleet, id) = (Arc::clone(self), id.clone());
        self.tasks.spawn(async move {
            let account = forge.account();
            // After a new token it is another one.
            let forge = fleet.forge(account.as_str()).unwrap_or(forge);
            let job = followed.job.unwrap_or_default();
            let outcome = match followed.outcome {
                Some(outcome) => outcome,
                None => fleet.outcome(&id, &*forge, &job, &run).await.unwrap_or_default(),
            };
            let now = fleet.now.get();
            if let Some(timing) = JobTiming::new(account.as_str(), Some(runtime), job, outcome, observed, now) {
                fleet.record(timing).await;
            } else {
                fleet.info(
                    id.as_str(),
                    "nobody knows how long its job took, so no estimate counts it",
                );
            }
        });
    }

    /// What the forge says about the job that ended on `id`. `None` when it cannot tell, or does not until the engine
    /// ends.
    async fn outcome(
        &self,
        id: &InstanceId,
        forge: &dyn Forge,
        job: &JobCorrelation,
        run: &CancellationToken,
    ) -> Option<JobOutcome> {
        let mut pauses = PAUSES.into_iter();
        loop {
            let answer = if job.job_id.is_some() {
                forge.job_outcome(job).await
            } else {
                // A forge that names no job may know it by its runner.
                forge.job_outcome_of_instance(id).await
            };
            let answer = match answer {
                Ok(answer) => answer,
                Err(error) => {
                    self.warn(id.as_str(), &format!("job outcome unavailable: {error}"));
                    return None;
                }
            };
            let is_over = |outcome: &JobOutcome| outcome.result.is_some() || outcome.completed_at.is_some();
            if let Some(outcome) = answer.filter(is_over) {
                return Some(outcome);
            }
            let pause = self.parts.timings.watch * pauses.next()?;
            run.run_until_cancelled(sleep(pause)).await?;
        }
    }

    async fn record(&self, timing: JobTiming) {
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
