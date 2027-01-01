//! Snapshots of a forge's runners and jobs.

use crate::{JobCorrelation, JobOrigin, RuntimeId, SizeRequest};

/// Forge-agnostic runner snapshot.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ForgeRunner {
    /// The forge's own runner id: a number on GitHub, the Gitea family and GitLab (see
    /// [`ForgeId::numeric_runner_id`](crate::ForgeId::numeric_runner_id)), a UUID elsewhere.
    pub id: String,
    /// The name it registered under.
    pub name: String,
    /// Whether it runs a job.
    pub busy: bool,
    /// False while the runner exists on the forge but its agent has never connected. The ephemeral watch only counts a
    /// runner as registered once it is online.
    pub online: bool,
}

impl ForgeRunner {
    /// An online runner.
    #[must_use]
    pub fn online(id: impl Into<String>, name: impl Into<String>, busy: bool) -> Self {
        Self {
            id: id.into(),
            name: name.into(),
            busy,
            online: true,
        }
    }
}

/// Forge-agnostic job snapshot.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ForgeJob {
    /// Its name.
    pub name: String,
    /// The runner that has it.
    pub runner_name: Option<String>,
    /// The repository.
    pub repository: Option<String>,
    /// Labels the job requested via `runs-on:`, when the forge exposes them: the per-workflow routing signal.
    pub labels: Option<Vec<String>>,
    /// Branch or tag the job runs at.
    pub git_ref: Option<String>,
    /// Commit the job runs at.
    pub sha: Option<String>,
    /// True when the job comes from a fork's pull request: its repo file is never honored.
    pub is_fork: bool,
    /// The forge told us whether the job is a fork's. False when the API does not say.
    pub fork_known: bool,
    /// Stable identifiers and the forge's own times, where it exposes them.
    pub correlation: Option<JobCorrelation>,
    /// The pool the forge already chose for this job (GitHub scale sets). Overrides repo and workflow routes.
    pub runtime_hint: Option<RuntimeId>,
    /// A scale-set listener counts a job from the moment GitHub offers it until it completes. True for the jobs a runner
    /// already took: they count toward demand but do not wait in the queue.
    pub is_assigned: bool,
    /// The size its labels ask for, once [read](Self::read_resources). `None` for the configured one.
    pub resources: Option<SizeRequest>,
}

impl ForgeJob {
    /// A job with nothing known but its name.
    #[must_use]
    pub fn new(name: impl Into<String>) -> Self {
        Self {
            name: name.into(),
            runner_name: None,
            repository: None,
            labels: None,
            git_ref: None,
            sha: None,
            is_fork: false,
            fork_known: false,
            correlation: None,
            runtime_hint: None,
            is_assigned: false,
            resources: None,
        }
    }

    /// Who wrote the code it runs.
    #[must_use]
    pub const fn origin(&self) -> JobOrigin {
        JobOrigin::from_fork_flags(self.is_fork, self.fork_known)
    }

    /// Treat the job's code as untrusted: a fork's PR, or a job whose origin the forge does not reveal. Gates the shared
    /// cache and the repo file.
    #[must_use]
    pub fn is_untrusted(&self) -> bool {
        self.origin() != JobOrigin::Trusted
    }

    /// Puts jobs first in, first out: the oldest `correlation.enqueued_at` first. A job without a date follows the dated
    /// ones, and equal or missing dates keep the forge's own order.
    pub fn sort_fifo(jobs: &mut [Self]) {
        jobs.sort_by_key(|job| {
            let enqueued_at = job.correlation.as_ref().and_then(|correlation| correlation.enqueued_at);
            (enqueued_at.is_none(), enqueued_at)
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Timestamp;

    fn sorted(jobs: &[(&str, Option<f64>)]) -> Vec<String> {
        let mut jobs: Vec<_> = jobs
            .iter()
            .map(|(name, enqueued_at)| ForgeJob {
                correlation: enqueued_at.map(|seconds| JobCorrelation {
                    enqueued_at: Some(Timestamp::from_unix_seconds(seconds).unwrap()),
                    ..JobCorrelation::default()
                }),
                ..ForgeJob::new(*name)
            })
            .collect();
        ForgeJob::sort_fifo(&mut jobs);
        jobs.into_iter().map(|job| job.name).collect()
    }

    // QueueFifoTests.testForgeJobsOrderOldestCreatedFirstUndatedLastStable
    #[test]
    fn the_oldest_job_is_first_and_undated_ones_last() {
        let jobs = [
            ("c", Some(30.0)),
            ("none-1", None),
            ("a", Some(10.0)),
            ("none-2", None),
            ("b", Some(20.0)),
        ];
        assert_eq!(sorted(&jobs), ["a", "b", "c", "none-1", "none-2"]);
    }

    // QueueFifoTests.testEqualDatesKeepTheForgesOrder
    #[test]
    fn equal_dates_keep_the_forges_order() {
        assert_eq!(
            sorted(&[("x", Some(5.0)), ("y", Some(5.0)), ("z", Some(5.0))]),
            ["x", "y", "z"]
        );
    }

    #[test]
    fn a_job_is_trusted_only_when_the_forge_says_it_is_no_fork() {
        for (is_fork, fork_known, untrusted) in [
            (false, false, true),
            (false, true, false),
            (true, false, true),
            (true, true, true),
        ] {
            let job = ForgeJob {
                is_fork,
                fork_known,
                ..ForgeJob::new("j")
            };
            assert_eq!(job.is_untrusted(), untrusted, "{is_fork} {fork_known}");
        }
    }
}
