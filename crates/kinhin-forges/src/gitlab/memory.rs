//! What is known of the runners between two polls. `GitLabRunnerSnapshot` in `GitLabForge.swift`.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use super::models::Job;

/// How long the running jobs of a poll serve the pipeline view, which would otherwise read every project of a group
/// again.
const RUNNING_REUSE: Duration = Duration::from_secs(10);
/// How often the jobs of a runner for a single job are read.
const JOB_CHECK: Duration = Duration::from_secs(10);

/// Times are those of the clock that never goes back.
#[derive(Default)]
pub(super) struct Memory {
    running: Mutex<Option<Running>>,
    single: Mutex<SingleJob>,
}

struct Running {
    jobs: Vec<Job>,
    at: Duration,
}

/// The runners for one job.
#[derive(Default)]
struct SingleJob {
    /// Those deleted after their job, by id, with their names.
    retired: BTreeMap<String, String>,
    /// When the jobs of a runner were last read.
    checked: BTreeMap<String, Duration>,
}

impl Memory {
    pub(super) fn set_running(&self, jobs: &[Job], now: Duration) {
        *lock(&self.running) = Some(Running {
            jobs: jobs.to_vec(),
            at: now,
        });
    }

    /// The runners that had a job in the last read. GitLab's runner list does not say.
    pub(super) fn busy(&self) -> BTreeSet<String> {
        let running = lock(&self.running);
        let jobs = running.iter().flat_map(|running| &running.jobs);
        jobs.filter_map(|job| job.runner.clone()).collect()
    }

    /// The job `runner` had in the last read, if that was not long ago.
    pub(super) fn recent_job(&self, runner: &str, now: Duration) -> Option<Job> {
        let running = lock(&self.running);
        let recent = running
            .as_ref()
            .filter(|running| now.saturating_sub(running.at) < RUNNING_REUSE)?;
        job_of(runner, &recent.jobs).cloned()
    }

    /// Whether the jobs of runner `id` are due to be read. They then count as read.
    pub(super) fn claims_check(&self, id: &str, now: Duration) -> bool {
        let checked = &mut lock(&self.single).checked;
        let is_due = checked
            .get(id)
            .is_none_or(|last| now.saturating_sub(*last) >= JOB_CHECK);
        if is_due {
            checked.insert(id.to_owned(), now);
        }
        is_due
    }

    pub(super) fn is_retired(&self, id: &str) -> bool {
        lock(&self.single).retired.contains_key(id)
    }

    pub(super) fn retire(&self, id: &str, name: &str) {
        let mut single = lock(&self.single);
        single.checked.remove(id);
        single.retired.insert(id.to_owned(), name.to_owned());
    }

    /// Those of `names` that were deleted after their job.
    pub(super) fn retired(&self, names: &[String]) -> BTreeSet<String> {
        let single = lock(&self.single);
        let retired = single.retired.values().filter(|name| names.contains(name));
        retired.cloned().collect()
    }
}

/// The job that `runner` has.
pub(super) fn job_of<'a>(runner: &str, jobs: &'a [Job]) -> Option<&'a Job> {
    jobs.iter().find(|job| job.runner.as_deref() == Some(runner))
}

/// Locks a value that is whole after every change, so that a panic elsewhere does not matter.
fn lock<T>(value: &Mutex<T>) -> MutexGuard<'_, T> {
    value.lock().unwrap_or_else(PoisonError::into_inner)
}
