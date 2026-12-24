//! What a forge says about one job, before and after it ran.

use crate::{PipelineStep, Timestamp};

/// What a forge told us about one job. Every field is optional: a forge fills what its API exposes, and consumers use a
/// value only when it is present (no made-up times).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct JobCorrelation {
    /// The workflow run, pipeline or build.
    pub run_id: Option<String>,
    /// Which attempt of the run.
    pub run_attempt: Option<i64>,
    /// The job.
    pub job_id: Option<String>,
    /// The workflow's name.
    pub workflow: Option<String>,
    /// The job's name.
    pub job_name: Option<String>,
    /// The repository.
    pub repository: Option<String>,
    /// When the forge queued the job (GitHub: the job's `created_at`).
    pub enqueued_at: Option<Timestamp>,
    /// When it started.
    pub started_at: Option<Timestamp>,
    /// When it completed.
    pub completed_at: Option<Timestamp>,
}

raw_enum! {
    /// How a job ended: the `cicd.pipeline.result` values.
    pub enum JobResult {
        /// It passed.
        Success = "success",
        /// It failed.
        Failure = "failure",
        /// Someone stopped it.
        Cancellation = "cancellation",
        /// It ran, or waited, too long.
        Timeout = "timeout",
        /// It never ran.
        Skip = "skip",
    }
}

/// What a forge reports about a finished job: its verdict, its own times and its steps. A missing result is "unknown",
/// never a guess.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct JobOutcome {
    /// How it ended.
    pub result: Option<JobResult>,
    /// When it started.
    pub started_at: Option<Timestamp>,
    /// When it completed.
    pub completed_at: Option<Timestamp>,
    /// Its steps.
    pub steps: Vec<PipelineStep>,
}

/// How each forge's own words map to a verdict. `is_finished_*` says whether the job is over.
impl JobResult {
    /// A GitHub job conclusion; unrecognised values (`neutral`, `action_required`) stay unknown.
    #[must_use]
    pub fn from_github(conclusion: Option<&str>) -> Option<Self> {
        match conclusion? {
            "success" => Some(Self::Success),
            "failure" => Some(Self::Failure),
            "cancelled" => Some(Self::Cancellation),
            "timed_out" => Some(Self::Timeout),
            "skipped" => Some(Self::Skip),
            _ => None,
        }
    }

    /// A GitLab job status and, for `failed`, its failure reason. Jobs that have not finished or wait on a person
    /// (`manual`) stay unknown.
    #[must_use]
    pub fn from_gitlab(status: Option<&str>, failure_reason: Option<&str>) -> Option<Self> {
        match status? {
            "success" => Some(Self::Success),
            "failed" => match failure_reason {
                Some("job_execution_timeout" | "stuck_or_timeout_failure") => Some(Self::Timeout),
                _ => Some(Self::Failure),
            },
            "canceled" | "canceling" => Some(Self::Cancellation),
            "skipped" => Some(Self::Skip),
            _ => None,
        }
    }

    /// Whether a GitLab job status means the job is over.
    #[must_use]
    pub fn is_finished_gitlab(status: Option<&str>) -> bool {
        matches!(status, Some("success" | "failed" | "canceled" | "skipped"))
    }

    /// A Buildkite job state (REST API). A `finished` job's verdict is its exit status; one with no exit status stays
    /// unknown rather than being read as a pass.
    #[must_use]
    pub fn from_buildkite(state: Option<&str>, exit_status: Option<i64>) -> Option<Self> {
        match state? {
            "passed" => Some(Self::Success),
            "failed" => Some(Self::Failure),
            "finished" => exit_status.map(|status| if status == 0 { Self::Success } else { Self::Failure }),
            "timed_out" | "expired" => Some(Self::Timeout),
            "canceled" | "canceling" => Some(Self::Cancellation),
            "skipped" | "broken" => Some(Self::Skip),
            _ => None,
        }
    }

    /// Whether a Buildkite job state means the job is over.
    #[must_use]
    pub fn is_finished_buildkite(state: Option<&str>) -> bool {
        matches!(
            state,
            Some("passed" | "failed" | "finished" | "timed_out" | "expired" | "canceled" | "skipped" | "broken")
        )
    }

    /// A Gitea or Forgejo task status. `unknown` is a task that never ran: finished, with no verdict.
    #[must_use]
    pub fn from_gitea(status: Option<&str>) -> Option<Self> {
        match status? {
            "success" => Some(Self::Success),
            "failure" => Some(Self::Failure),
            "cancelled" => Some(Self::Cancellation),
            "skipped" => Some(Self::Skip),
            _ => None,
        }
    }

    /// Whether a Gitea or Forgejo task status means the task is over.
    #[must_use]
    pub fn is_finished_gitea(status: Option<&str>) -> bool {
        matches!(
            status,
            Some("success" | "failure" | "cancelled" | "skipped" | "unknown")
        )
    }

    /// An Azure DevOps job request result (`TaskResult`); a request with no result yet stays unknown. The API has no
    /// separate timeout result.
    #[must_use]
    pub fn from_azure(result: Option<&str>) -> Option<Self> {
        match result?.to_lowercase().as_str() {
            "succeeded" | "succeededwithissues" => Some(Self::Success),
            "failed" => Some(Self::Failure),
            "canceled" | "abandoned" => Some(Self::Cancellation),
            "skipped" => Some(Self::Skip),
            _ => None,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::JobResult::{Cancellation, Failure, Skip, Success, Timeout};
    use super::*;

    // TelemetryOutcomeTests.testGitHubConclusionsMapToSemconvResults
    #[test]
    fn github_conclusions() {
        for (conclusion, expected) in [
            (Some("success"), Some(Success)),
            (Some("failure"), Some(Failure)),
            (Some("cancelled"), Some(Cancellation)),
            (Some("timed_out"), Some(Timeout)),
            (Some("skipped"), Some(Skip)),
            (Some("neutral"), None),
            (None, None),
        ] {
            assert_eq!(JobResult::from_github(conclusion), expected, "{conclusion:?}");
        }
    }

    // TelemetryForgeOutcomeTests.testGitLabStatusMapping
    #[test]
    fn gitlab_statuses() {
        for (status, reason, expected) in [
            (Some("success"), None, Some(Success)),
            (Some("failed"), Some("script_failure"), Some(Failure)),
            (Some("failed"), None, Some(Failure)),
            (Some("failed"), Some("job_execution_timeout"), Some(Timeout)),
            (Some("failed"), Some("stuck_or_timeout_failure"), Some(Timeout)),
            (Some("canceled"), None, Some(Cancellation)),
            (Some("canceling"), None, Some(Cancellation)),
            (Some("skipped"), None, Some(Skip)),
            (Some("running"), None, None),
            (Some("manual"), None, None),
            (None, None, None),
        ] {
            assert_eq!(
                JobResult::from_gitlab(status, reason),
                expected,
                "{status:?} {reason:?}"
            );
        }
        assert!(JobResult::is_finished_gitlab(Some("failed")));
        assert!(!JobResult::is_finished_gitlab(Some("running")));
        assert!(!JobResult::is_finished_gitlab(Some("canceling")), "still stopping");
        assert!(!JobResult::is_finished_gitlab(None));
    }

    // TelemetryForgeOutcomeTests.testBuildkiteStateMapping
    #[test]
    fn buildkite_states() {
        for (state, exit_status, expected) in [
            (Some("passed"), None, Some(Success)),
            (Some("failed"), Some(1), Some(Failure)),
            (Some("finished"), Some(0), Some(Success)),
            (Some("finished"), Some(2), Some(Failure)),
            (Some("finished"), None, None),
            (Some("timed_out"), None, Some(Timeout)),
            (Some("canceled"), None, Some(Cancellation)),
            (Some("skipped"), None, Some(Skip)),
            (Some("running"), None, None),
            (None, Some(0), None),
        ] {
            assert_eq!(
                JobResult::from_buildkite(state, exit_status),
                expected,
                "{state:?} {exit_status:?}"
            );
        }
        assert!(!JobResult::is_finished_buildkite(Some("scheduled")));
        assert!(JobResult::is_finished_buildkite(Some("finished")));
    }

    // TelemetryForgeOutcomeGiteaAzureTests.testGiteaStatusMapping
    #[test]
    fn gitea_statuses() {
        for (status, expected) in [
            (Some("success"), Some(Success)),
            (Some("failure"), Some(Failure)),
            (Some("cancelled"), Some(Cancellation)),
            (Some("skipped"), Some(Skip)),
            (Some("unknown"), None),
            (Some("running"), None),
            (None, None),
        ] {
            assert_eq!(JobResult::from_gitea(status), expected, "{status:?}");
        }
        for (status, finished) in [
            (Some("unknown"), true),
            (Some("failure"), true),
            (Some("running"), false),
            (Some("waiting"), false),
        ] {
            assert_eq!(JobResult::is_finished_gitea(status), finished, "{status:?}");
        }
        assert!(!JobResult::is_finished_gitea(None));
    }

    // TelemetryForgeOutcomeGiteaAzureTests.testAzureResultMapping
    #[test]
    fn azure_results() {
        for (result, expected) in [
            (Some("succeeded"), Some(Success)),
            (Some("succeededWithIssues"), Some(Success)),
            (Some("failed"), Some(Failure)),
            (Some("canceled"), Some(Cancellation)),
            (Some("abandoned"), Some(Cancellation)),
            (Some("skipped"), Some(Skip)),
            (Some("other"), None),
            (None, None),
        ] {
            assert_eq!(JobResult::from_azure(result), expected, "{result:?}");
        }
    }
}
