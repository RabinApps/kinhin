//! What the lists of finished jobs have in common, on every forge.

use std::collections::BTreeSet;

use kinhin_domain::{FinishedJob, Timestamp};

/// The newest of `jobs` that finished at `since` or later, at most `limit`, each once. One without an id or without the
/// time of its end is left out: the history could not tell it from another.
pub(crate) fn newest(jobs: impl IntoIterator<Item = FinishedJob>, since: Timestamp, limit: usize) -> Vec<FinishedJob> {
    let mut seen = BTreeSet::new();
    let mut found: Vec<_> = jobs
        .into_iter()
        .filter(|job| {
            let id = job.correlation.job_id.clone();
            is_since(job, since) && id.is_some_and(|id| seen.insert(id))
        })
        .collect();
    found.sort_by_key(|job| std::cmp::Reverse(job.outcome.completed_at));
    found.truncate(limit);
    found
}

/// Whether `job` finished at `since` or later.
pub(crate) fn is_since(job: &FinishedJob, since: Timestamp) -> bool {
    job.outcome.completed_at.is_some_and(|completed| completed >= since)
}
