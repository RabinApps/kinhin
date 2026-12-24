//! Which job runs in which instance, for the status. `FleetReconcile+Attribution.swift`.

use std::collections::BTreeSet;
use std::sync::Arc;

use kinhin_domain::{ForgeJob, RunningJobStamp, VmPhase, VmRecord};

use super::queue::count;
use crate::fleet::{Fleet, Forges};
use crate::isolation::instance_of_runner;

/// What the status says about the jobs of one instance.
#[derive(Clone, Debug, Default, PartialEq)]
struct Stamp {
    jobs: Vec<RunningJobStamp>,
    unattributed: Option<String>,
}

impl Stamp {
    /// The jobs among `running` that `record`'s runners have. A busy instance without one says so.
    fn new(record: &VmRecord, runners: &[String], running: &[ForgeJob], by_repo: bool) -> Self {
        let own = running.iter().filter_map(|job| {
            let runner = job.runner_name.as_deref()?;
            let correlation = job.correlation.as_ref();
            (instance_of_runner(runner) == record.id).then(|| RunningJobStamp {
                runner: runner.to_owned(),
                job: job.name.clone(),
                repo: job.repository.clone().filter(|_| by_repo),
                enqueued_at: correlation.and_then(|job| job.enqueued_at).map(Into::into),
                started_at: correlation.and_then(|job| job.started_at).map(Into::into),
            })
        });
        let mut jobs: Vec<_> = own.collect();
        // By number, so that `-r2` comes before `-r10`.
        jobs.sort_by_key(|stamp| (stamp.runner.len(), stamp.runner.clone(), stamp.job.clone()));
        let is_unexplained = jobs.is_empty() && record.phase == VmPhase::Busy;
        let unattributed = is_unexplained.then(|| {
            let runners = runners.join(", ");
            format!("no in-progress job for runner {runners} in the polled repos")
        });
        Self { jobs, unattributed }
    }

    fn write(self, record: &mut VmRecord) {
        let repos: BTreeSet<_> = self.jobs.iter().filter_map(|stamp| stamp.repo.clone()).collect();
        record.repos = (!repos.is_empty()).then(|| repos.into_iter().collect());
        record.job = self.jobs.first().map(|stamp| stamp.job.clone());
        record.running_jobs = (!self.jobs.is_empty()).then_some(self.jobs);
        record.unattributed_reason = self.unattributed;
    }
}

/// Takes the jobs out of `record`: none runs in its instance any more. The next pass shows a new one.
pub(crate) fn forget_jobs(record: &mut VmRecord) {
    Stamp::default().write(record);
}

/// `jobs` with one that two accounts report counted once. Those without a runner cannot be told apart and all stay.
fn without_repeats(mut jobs: Vec<ForgeJob>) -> Vec<ForgeJob> {
    let mut seen = BTreeSet::new();
    jobs.retain(|job| {
        let key = (job.runner_name.clone(), job.name.clone(), job.repository.clone());
        job.runner_name.is_none() || seen.insert(key)
    });
    jobs
}

impl Fleet {
    /// Whether some instance shows a job or may have one.
    pub(super) fn has_jobs(&self) -> bool {
        let shows_job = |record: &VmRecord| record.job.is_some() || record.phase == VmPhase::Busy;
        self.store.all().iter().any(shows_job)
    }

    /// Writes the running jobs into the records. A forge with little of its API budget left keeps that for the queue.
    /// When none answers, what the records say stays.
    pub(super) async fn attribute(&self, forges: &Forges) {
        let busy = self.busy();
        let mut asked = forges.clone();
        asked.retain(|_, forge| forge.rate_limit().is_none_or(|limit| !limit.is_low()));
        let answers = self
            .ask(&asked, |forge| async move { forge.running_jobs().await })
            .await;
        let mut running = None;
        for (account, answer) in answers {
            match answer {
                Ok(jobs) => running.get_or_insert_with(Vec::new).extend(jobs),
                Err(problem) => {
                    self.warn(
                        "engine",
                        &format!("could not fetch the running jobs of account '{account}': {problem}"),
                    );
                }
            }
        }
        if let Some(running) = running {
            let by_repo = forges.values().any(|forge| forge.attributes_by_repo());
            self.show_running(&without_repeats(running), by_repo, &busy);
        }
    }

    /// The instances that have a job.
    fn busy(&self) -> BTreeSet<String> {
        let busy = self
            .store
            .all()
            .into_iter()
            .filter(|record| record.phase == VmPhase::Busy);
        busy.map(|record| record.id).collect()
    }

    /// Shows `running`, which the forges were asked for while the instances in `busy` had a job. One of them that has
    /// none by now is left out: the answer may be from before its job ended.
    fn show_running(&self, running: &[ForgeJob], by_repo: bool, busy: &BTreeSet<String>) {
        let records = self.records();
        let ids: BTreeSet<_> = records.iter().map(|(_, record)| record.id.as_str()).collect();
        let is_ours = |job: &&ForgeJob| {
            let runner = job.runner_name.as_deref();
            runner.is_some_and(|runner| ids.contains(instance_of_runner(runner)))
        };
        let repositories = running.iter().filter(is_ours).filter_map(|job| job.repository.clone());
        let counts = by_repo.then(|| count(repositories));
        self.board.change(|status| status.running_by_repo = counts);
        self.follow_only(&ids);
        for (id, record) in &records {
            let mut own = running.iter().filter(|job| {
                let runner = job.runner_name.as_deref();
                runner.is_some_and(|runner| instance_of_runner(runner) == record.id)
            });
            if let Some(job) = own.find_map(|job| job.correlation.as_ref()) {
                self.job_named(id, job);
            }
            let stamp = Stamp::new(record, &self.runner_names(record), running, by_repo);
            self.update(id, |record| {
                if record.phase == VmPhase::Busy || !busy.contains(&record.id) {
                    stamp.write(record);
                }
            });
        }
    }

    /// Takes the jobs out of the records again: during a pause nobody looks whether they still run.
    pub(super) fn clear_attribution(self: &Arc<Self>) {
        self.board.change(|status| status.running_by_repo = None);
        for (id, _) in self.records() {
            self.update(&id, forget_jobs);
        }
    }
}

#[cfg(test)]
mod tests;
