//! The jobs that wait, merged from every account. `FleetReconcile+Queue.swift`.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{ForgeJob, JobResources, RuntimeId, SizeRequest, Timestamp};
use kinhin_plan::scale::SlotSize;

use crate::status::QueuedJob;

/// What one account's forge answered.
#[derive(Clone, Debug, PartialEq)]
pub(super) struct Answer {
    pub(super) account: String,
    /// Which server it is on. Two servers can have a job of one number in repositories of one name.
    pub(super) server: String,
    /// The account gets no runner, so its jobs only show in the status.
    pub(super) is_refused: bool,
    /// The account covers several repositories.
    pub(super) attributes_by_repo: bool,
    pub(super) jobs: Vec<ForgeJob>,
}

/// Counts a job that several accounts see once: for the one that is not refused, then for the one that covers a single
/// repository, then for the first by name. Jobs without an id cannot be told apart and all stay, as do those a forge gave
/// to an account. Then puts each account's jobs in order: those it was given, then the others, each the oldest first.
pub(super) fn merge(mut answers: Vec<Answer>) -> Vec<Answer> {
    answers.sort_by(|a, b| rank(a).cmp(&rank(b)));
    let mut seen = BTreeSet::new();
    for answer in &mut answers {
        let own: BTreeSet<_> = answer
            .jobs
            .iter()
            .filter_map(|job| shared_key(&answer.server, job))
            .collect();
        answer
            .jobs
            .retain(|job| shared_key(&answer.server, job).is_none_or(|key| !seen.contains(&key)));
        seen.extend(own);
        answer.jobs.sort_by_key(|job| {
            let date = planned_date(job);
            (!job.is_assigned, date.is_none(), date)
        });
    }
    answers.sort_by(|a, b| a.account.cmp(&b.account));
    answers
}

fn rank(answer: &Answer) -> (bool, bool, &str) {
    (answer.is_refused, answer.attributes_by_repo, &answer.account)
}

/// Names a job on `server` that other accounts may see too.
fn shared_key(server: &str, job: &ForgeJob) -> Option<(String, String, String)> {
    if job.is_assigned {
        return None;
    }
    let id = job.correlation.as_ref()?.job_id.clone()?;
    Some((server.to_owned(), job.repository.clone()?, id))
}

/// The date the plan counts `job` with. One that a forge gave to this fleet needs a runner whenever it was made, so
/// without a date it counts as the oldest.
pub(super) fn planned_date(job: &ForgeJob) -> Option<Timestamp> {
    let oldest = || Timestamp::from_unix_seconds(0.0).ok();
    enqueued_at(job).or_else(|| oldest().filter(|_| job.is_assigned))
}

/// The jobs that wait. Not those that a forge gave to this fleet: they have a runner, or get one next.
pub(super) fn unassigned(answer: &Answer) -> impl Iterator<Item = &ForgeJob> {
    answer.jobs.iter().filter(|job| !job.is_assigned)
}

/// Where a job is going to run.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Place {
    pub(super) runtime: RuntimeId,
    /// The image of its VM.
    pub(super) image: Option<String>,
    /// Why it cannot.
    pub(super) unservable: Option<String>,
    /// The size of its instance, if it asks for one.
    pub(super) size: Option<SlotSize>,
}

/// The jobs in the queue, the oldest first and those without a date last. `place_of` says where one will run. No two of
/// them have one id: of equal jobs whose forge gives none, the second gets `~2`, and so on. When the first of those starts,
/// the others move up, and nobody could tell them apart before either.
pub(super) fn waiting(answers: &[Answer], place_of: impl Fn(&str, &ForgeJob) -> Place) -> Vec<QueuedJob> {
    let mut jobs: Vec<_> = answers
        .iter()
        .flat_map(|answer| unassigned(answer).map(|job| (answer.account.as_str(), job)))
        .collect();
    jobs.sort_by_key(|(_, job)| {
        let date = enqueued_at(job);
        (date.is_none(), date)
    });
    let mut counts = BTreeMap::<_, usize>::new();
    let entry = |(position, (account, job)): (usize, (&str, &ForgeJob))| {
        let mut id = queue_key(account, job);
        let count = counts.entry(id.clone()).or_default();
        *count += 1;
        if *count > 1 {
            id = format!("{id}~{count}");
        }
        let place = place_of(account, job);
        QueuedJob {
            id,
            name: job.name.clone(),
            repo: job.repository.clone(),
            account: account.to_owned(),
            enqueued_at: enqueued_at(job),
            position,
            pool: place.runtime,
            image: place.image,
            unservable: place.unservable,
            resources: job.resources.as_ref().and_then(SizeRequest::asked),
            pinned: false,
        }
    };
    (1..).zip(jobs).map(entry).collect()
}

/// A name for a job that stays the same between two looks at the queue. Equal jobs without an id have the same.
pub(super) fn queue_key(account: &str, job: &ForgeJob) -> String {
    if let Some(id) = job
        .correlation
        .as_ref()
        .and_then(|correlation| correlation.job_id.as_ref())
    {
        return format!("{account}#{id}");
    }
    let repository = job.repository.as_deref().unwrap_or("-");
    let mut labels = job.labels.clone().unwrap_or_default();
    let size = job.resources.as_ref().and_then(SizeRequest::asked);
    labels.extend(size.iter().flat_map(JobResources::labels));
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
    let repositories = several().flat_map(unassigned);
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
