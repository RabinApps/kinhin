//! The jobs that wait, merged from every account. `FleetReconcile+Queue.swift`.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{ForgeJob, RuntimeId, Timestamp};

use crate::status::QueuedJob;

/// What one account's forge answered.
#[derive(Clone, Debug, PartialEq)]
pub(super) struct Answer {
    pub(super) account: String,
    /// The account gets no runner, so its jobs only show in the status.
    pub(super) is_refused: bool,
    /// The account covers several repositories.
    pub(super) attributes_by_repo: bool,
    pub(super) jobs: Vec<ForgeJob>,
}

/// Counts a job that several accounts see once: for the one that is not refused, then for the one that covers a single
/// repository, then for the first by name. Jobs without an id cannot be told apart and all stay. Then puts each
/// account's jobs in order, the oldest first.
pub(super) fn merge(mut answers: Vec<Answer>) -> Vec<Answer> {
    answers.sort_by(|a, b| rank(a).cmp(&rank(b)));
    let mut seen = BTreeSet::new();
    for answer in &mut answers {
        let own: BTreeSet<_> = answer.jobs.iter().filter_map(key).collect();
        answer
            .jobs
            .retain(|job| key(job).is_none_or(|key| !seen.contains(&key)));
        seen.extend(own);
        ForgeJob::sort_fifo(&mut answer.jobs);
    }
    answers.sort_by(|a, b| a.account.cmp(&b.account));
    answers
}

fn rank(answer: &Answer) -> (bool, bool, &str) {
    (answer.is_refused, answer.attributes_by_repo, &answer.account)
}

fn key(job: &ForgeJob) -> Option<(String, String)> {
    let id = job.correlation.as_ref()?.job_id.clone()?;
    Some((job.repository.clone()?, id))
}

/// The jobs in the queue, the oldest first and those without a date last. `runtime_for` says where one will run.
pub(super) fn waiting(answers: &[Answer], runtime_for: impl Fn(&ForgeJob) -> RuntimeId) -> Vec<QueuedJob> {
    let mut jobs: Vec<_> = answers
        .iter()
        .flat_map(|answer| answer.jobs.iter().map(|job| (answer.account.as_str(), job)))
        .collect();
    jobs.sort_by_key(|(_, job)| {
        let date = enqueued_at(job);
        (date.is_none(), date)
    });
    let entry = |(position, (account, job)): (usize, (&str, &ForgeJob))| QueuedJob {
        id: queue_key(account, job),
        name: job.name.clone(),
        repo: job.repository.clone(),
        account: account.to_owned(),
        enqueued_at: enqueued_at(job),
        position,
        pool: runtime_for(job),
        pinned: false,
    };
    (1..).zip(jobs).map(entry).collect()
}

/// A name for a job that stays the same between two looks at the queue. Equal jobs without an id share one.
fn queue_key(account: &str, job: &ForgeJob) -> String {
    if let Some(id) = job
        .correlation
        .as_ref()
        .and_then(|correlation| correlation.job_id.as_ref())
    {
        return format!("{account}#{id}");
    }
    let repository = job.repository.as_deref().unwrap_or("-");
    let mut labels = job.labels.clone().unwrap_or_default();
    labels.sort();
    let labels = if labels.is_empty() {
        String::new()
    } else {
        format!("[{}]", labels.join(","))
    };
    format!("{account}/{repository}/{}{labels}", job.name)
}

/// How many jobs wait in each repository; `None` when every account is a single one.
pub(super) fn by_repo(answers: &[Answer]) -> Option<BTreeMap<String, usize>> {
    let several = || answers.iter().filter(|answer| answer.attributes_by_repo);
    several().next()?;
    let repositories = several().flat_map(|answer| &answer.jobs);
    Some(count(repositories.filter_map(|job| job.repository.clone())))
}

pub(super) fn count(repositories: impl Iterator<Item = String>) -> BTreeMap<String, usize> {
    let mut counts = BTreeMap::new();
    for repository in repositories {
        *counts.entry(repository).or_default() += 1;
    }
    counts
}

pub(super) fn enqueued_at(job: &ForgeJob) -> Option<Timestamp> {
    job.correlation.as_ref().and_then(|correlation| correlation.enqueued_at)
}

#[cfg(test)]
mod tests;
