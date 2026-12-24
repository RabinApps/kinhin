//! Which job runs in which instance, for the status. `FleetReconcile+Attribution.swift`.

use std::collections::BTreeSet;
use std::sync::Arc;

use kinhin_domain::{ForgeJob, RunningJobStamp, Timestamp, VmPhase, VmRecord};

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
    /// The jobs `own` that `record`'s runners have, each with since when this engine has seen it. A busy instance without
    /// one says so.
    fn new(
        record: &VmRecord,
        runners: &[String],
        own: impl Iterator<Item = (ForgeJob, Option<Timestamp>)>,
        by_repo: bool,
    ) -> Self {
        let shown = record.running_jobs.iter().flatten();
        let own = own.map(|(job, seen)| {
            let runner = job.runner_name.unwrap_or_default();
            let correlation = job.correlation.unwrap_or_default();
            // An engine before this one may have seen it start.
            let was_shown = |stamp: &&RunningJobStamp| stamp.runner == runner && stamp.job == job.name;
            let shown = shown.clone().find(was_shown).and_then(|stamp| stamp.started_at);
            RunningJobStamp {
                started_at: correlation.started_at.or(seen).map(Into::into).or(shown),
                enqueued_at: correlation.enqueued_at.map(Into::into),
                repo: job.repository.filter(|_| by_repo),
                job: job.name,
                runner,
            }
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
    pub(super) async fn attribute(self: &Arc<Self>, forges: &Forges) {
        let busy = self.busy();
        let mut asked = forges.clone();
        asked.retain(|_, forge| forge.rate_limit().is_none_or(|limit| !limit.is_low()));
        let answers = self
            .ask(&asked, |forge| async move { forge.running_jobs().await })
            .await;
        let mut running = None;
        let mut silent: BTreeSet<_> = forges.keys().cloned().collect();
        for (account, answer) in answers {
            match answer {
                Ok(jobs) => {
                    silent.remove(&account);
                    running.get_or_insert_with(Vec::new).extend(jobs);
                }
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
            self.show_running(&without_repeats(running), by_repo, &busy, &silent);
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
    /// none by now is left out: the answer may be from before its job ended. So are those of the accounts in `silent`,
    /// which did not answer.
    fn show_running(
        self: &Arc<Self>,
        running: &[ForgeJob],
        by_repo: bool,
        busy: &BTreeSet<String>,
        silent: &BTreeSet<String>,
    ) {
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
            // Its job ended after the forge was asked.
            let is_late = busy.contains(&record.id) && record.phase != VmPhase::Busy;
            if is_late || record.platform.as_ref().is_some_and(|account| silent.contains(account)) {
                continue;
            }
            let own = running.iter().filter(|job| {
                let runner = job.runner_name.as_deref();
                runner.is_some_and(|runner| instance_of_runner(runner) == record.id)
            });
            let own: Vec<_> = own.collect();
            let seen = self.jobs_run(id, &own);
            let own = own.into_iter().cloned().zip(seen);
            let stamp = Stamp::new(record, &self.runner_names(record), own, by_repo);
            let is_current = |record: &VmRecord| record.phase == VmPhase::Busy || !busy.contains(&record.id);
            let stamp = |record: &VmRecord| is_current(record).then_some(stamp);
            self.update(id, |record| stamp(record).map_or((), |stamp| stamp.write(record)));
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
