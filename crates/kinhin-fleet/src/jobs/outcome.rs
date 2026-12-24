//! What became of a job that ended. `fetchJobOutcome` and `noteJobFinished` in `FleetEngine+Telemetry.swift`.

use std::sync::Arc;

use kinhin_domain::{Forge, InstanceId, JobCorrelation, JobOutcome, VmRecord};
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::followed::Job;
use crate::fleet::Fleet;
use crate::isolation::runtime_of;
use crate::lock::lock;
use crate::telemetry::{Seen, Trace};

/// How many looks at a runner to wait before each new question about a job that just ended: its state changes a moment
/// after its runner leaves.
const PAUSES: [u32; 7] = [1, 1, 1, 2, 2, 3, 5];

/// How a job is thought to have ended.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum End {
    /// Its runner is idle, or the forge lists it no more.
    Seen,
    /// Its instance is removed because its work is done.
    Done,
    /// Its instance is removed for another reason. Only the forge can say that the job was over by then.
    Cut,
}

/// What the forge says about a job that seems to be over.
enum Answer {
    Over(JobOutcome),
    /// It goes on.
    Running,
    /// The forge does not know, or does not say before the engine ends.
    Unknown,
}

/// A job that ended, with what was seen of it.
struct Ended {
    id: InstanceId,
    account: String,
    forge: Arc<dyn Forge>,
    record: VmRecord,
    /// The instance may be gone when the forge has answered.
    trace: Arc<Trace>,
    job: Job,
    /// How long it was seen to run, in seconds.
    observed: Option<f64>,
    end: End,
}

impl Fleet {
    /// Finds out what became of `jobs`, which ended on `id`, and records it. Nobody waits for that.
    pub(super) fn finish(self: &Arc<Self>, id: &InstanceId, jobs: Vec<Job>, end: End) {
        let record = self.store.get(id.as_str()).filter(|_| self.wants_outcomes());
        // An instance has an account and a trace as long as it can have a job.
        let known = record.and_then(|record| {
            let account = record.platform.clone();
            let forge = account.as_deref().and_then(|account| self.forge(account));
            account
                .zip(forge)
                .zip(self.trace(id.as_str()))
                .map(|parts| (record, parts))
        });
        let Some((record, ((account, forge), trace))) = known else {
            return;
        };
        let now = self.now.clock().elapsed();
        let run = lock(&self.run).clone();
        for job in jobs {
            let began = job.began.map(|began| began.elapsed);
            let ended = Ended {
                id: id.clone(),
                account: account.clone(),
                record: record.clone(),
                forge: Arc::clone(&forge),
                trace: Arc::clone(&trace),
                observed: began.map(|began| now.saturating_sub(began).as_secs_f64()),
                job,
                end,
            };
            let (fleet, run) = (Arc::clone(self), run.clone());
            self.tasks.spawn(async move { fleet.settle_job(ended, &run).await });
        }
    }

    async fn settle_job(&self, ended: Ended, run: &CancellationToken) {
        let Ended { id, job, end, .. } = &ended;
        let answer = match &job.told {
            Some(told) => Answer::Over(told.clone()),
            None => self.ask_outcome(id, &*ended.forge, job, run).await,
        };
        let outcome = match answer {
            Answer::Over(outcome) => outcome,
            // It was cut short, so what was seen says nothing about how long it takes.
            Answer::Running | Answer::Unknown if *end == End::Cut => {
                self.trace_job(&ended, &JobOutcome::default(), false);
                return;
            }
            Answer::Running if *end == End::Seen && self.jobs.change(id, |followed| followed.resume(job)) => return,
            Answer::Running | Answer::Unknown => JobOutcome::default(),
        };
        self.jobs.change_known(id, |followed| {
            followed.last_end = followed.last_end.max(outcome.completed_at);
        });
        if !job.is_wait_told {
            let named = JobCorrelation {
                started_at: job.named.started_at.or(outcome.started_at),
                ..job.named.clone()
            };
            self.record_wait(&ended.record, &named);
        }
        self.count_finished(&ended.record, &job.named, &outcome, ended.observed);
        self.trace_job(&ended, &outcome, true);
        let runtime = runtime_of(&ended.record);
        self.record_job(id, &ended.account, runtime, &job.named, &outcome, ended.observed)
            .await;
    }

    fn trace_job(&self, ended: &Ended, outcome: &JobOutcome, is_over: bool) {
        let job = &ended.job;
        let seen = Seen {
            named: &job.named,
            outcome,
            began: job.began.map(|began| began.date),
            is_told: job.told.is_some(),
            is_over,
        };
        ended.trace.add_job(&seen, self.now.clock().wall());
    }

    /// Asks the forge until it says that the job is over.
    async fn ask_outcome(&self, id: &InstanceId, forge: &dyn Forge, job: &Job, run: &CancellationToken) -> Answer {
        let mut pauses = PAUSES.into_iter();
        loop {
            let answer = if job.named.job_id.is_some() {
                forge.job_outcome(&job.named).await
            } else {
                // A forge that names no job may know it by its runner.
                forge.job_outcome_of_instance(id).await
            };
            let known = match answer {
                Ok(known) => known,
                Err(error) => {
                    self.warn(id.as_str(), &format!("job outcome unavailable: {error}"));
                    return Answer::Unknown;
                }
            };
            let last = match known {
                Some(outcome) if outcome.result.is_none() && outcome.completed_at.is_none() => Answer::Running,
                Some(outcome) if !self.is_earlier(id, job, &outcome) => return Answer::Over(outcome),
                _ => Answer::Unknown,
            };
            let Some(pause) = pauses.next() else {
                return last;
            };
            let pause = self.parts.timings.watch * pause;
            if run.run_until_cancelled(sleep(pause)).await.is_none() {
                return last;
            }
        }
    }

    /// Whether `outcome`, the last one of the instance, is that of the job before `job`.
    fn is_earlier(&self, id: &InstanceId, job: &Job, outcome: &JobOutcome) -> bool {
        let last_end = self.jobs.change_known(id, |followed| followed.last_end).flatten();
        job.named.job_id.is_none() && last_end.is_some() && outcome.completed_at <= last_end
    }
}
