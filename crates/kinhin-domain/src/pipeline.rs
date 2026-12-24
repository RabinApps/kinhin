//! The live pipeline a runner is part of, in a forge-neutral shape.

use serde::{Deserialize, Serialize};

use crate::{ForgeId, ReferenceDate, Timestamp};

raw_enum! {
    /// Where a step is in its run, normalized across forges.
    pub enum PipelineStepState {
        /// Not started.
        Pending = "pending",
        /// Running now.
        Running = "running",
        /// Finished well.
        Succeeded = "succeeded",
        /// Finished badly.
        Failed = "failed",
        /// Never ran.
        Skipped = "skipped",
        /// Stopped by someone.
        Cancelled = "cancelled",
    }
}

raw_enum! {
    /// How fine-grained a forge's detail is.
    pub enum PipelineGranularity {
        /// Jobs carry their steps.
        Step = "step",
        /// The forge's API has no step list.
        Job = "job",
    }
}

raw_enum! {
    /// What a log covers.
    pub enum PipelineLogScope {
        /// One step.
        Step = "step",
        /// The whole job.
        Job = "job",
    }
}

impl PipelineStepState {
    /// Whether it will not change any more.
    #[must_use]
    pub const fn is_finished(self) -> bool {
        match self {
            Self::Pending | Self::Running => false,
            Self::Succeeded | Self::Failed | Self::Skipped | Self::Cancelled => true,
        }
    }

    /// A pipeline's state from its jobs: running while any runs or waits, failed or cancelled once finished with one,
    /// else succeeded.
    #[must_use]
    pub fn aggregate(states: &[Self]) -> Self {
        let has = |state: Self| states.contains(&state);
        if has(Self::Running) {
            Self::Running
        } else if has(Self::Pending) {
            if states.iter().any(|state| state.is_finished()) {
                Self::Running
            } else {
                Self::Pending
            }
        } else if has(Self::Failed) {
            Self::Failed
        } else if has(Self::Cancelled) {
            Self::Cancelled
        } else if states.is_empty() {
            Self::Pending
        } else {
            Self::Succeeded
        }
    }

    /// The state for a status and conclusion pair as GitHub-style APIs report it.
    #[must_use]
    pub fn from_status(status: Option<&str>, conclusion: Option<&str>) -> Self {
        match status.unwrap_or_default().to_lowercase().as_str() {
            "queued" | "pending" | "waiting" | "requested" => Self::Pending,
            "in_progress" | "running" => Self::Running,
            _ => Self::from_conclusion(conclusion),
        }
    }

    /// The state for a conclusion; one that is missing or unknown reads as pending.
    #[must_use]
    pub fn from_conclusion(conclusion: Option<&str>) -> Self {
        match conclusion.unwrap_or_default().to_lowercase().as_str() {
            "success" | "succeeded" | "passed" => Self::Succeeded,
            "failure" | "failed" | "timed_out" | "error" | "errored" | "startup_failure" => Self::Failed,
            "skipped" | "neutral" => Self::Skipped,
            "cancelled" | "canceled" | "canceling" | "aborted" => Self::Cancelled,
            _ => Self::Pending,
        }
    }
}

/// One step of a job.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PipelineStep {
    /// Its name.
    pub name: String,
    /// Where it is in its run.
    pub state: PipelineStepState,
    /// When it started.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub started_at: Option<ReferenceDate>,
    /// When it finished.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub finished_at: Option<ReferenceDate>,
    /// Where the forge keeps this step's own output (opaque to everything but that forge); `None` when the output is
    /// only available per job, or at all.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub log_ref: Option<String>,
    /// How long such a step typically takes, from the jobs that finished on this fleet. Set while it waits or runs, and only
    /// when the `eta:` history has enough of them. No forge fills it in.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub estimated_duration_seconds: Option<f64>,
}

impl PipelineStep {
    /// A step with nothing known but its name and state.
    #[must_use]
    pub fn new(name: impl Into<String>, state: PipelineStepState) -> Self {
        Self {
            name: name.into(),
            state,
            started_at: None,
            finished_at: None,
            log_ref: None,
            estimated_duration_seconds: None,
        }
    }
}

/// One job of a pipeline with its steps.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PipelineJob {
    /// Stable within the pipeline (the forge's job id, else the name).
    pub id: String,
    /// Its name.
    pub name: String,
    /// Where it is in its run.
    pub state: PipelineStepState,
    /// When it started.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub started_at: Option<ReferenceDate>,
    /// When it finished.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub finished_at: Option<ReferenceDate>,
    /// Its page on the forge, when the API gives one.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub url: Option<String>,
    /// Its steps; empty on forges whose API has no step list.
    pub steps: Vec<PipelineStep>,
    /// Whether this VM's runner is executing it.
    pub is_current: bool,
    /// The runner executing it, when the forge names it. With several runners per VM this says which one.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runner_name: Option<String>,
    /// Where the forge keeps its output (opaque to everything but that forge); `None` when it cannot be read.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub log_ref: Option<String>,
    /// How long such a job typically takes, from the jobs that finished on this fleet. Set while it waits or runs, and only
    /// when the `eta:` history has enough of them. No forge fills it in.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub estimated_duration_seconds: Option<f64>,
}

impl PipelineJob {
    /// A job with nothing known but its id, name and state.
    #[must_use]
    pub fn new(id: impl Into<String>, name: impl Into<String>, state: PipelineStepState) -> Self {
        Self {
            id: id.into(),
            name: name.into(),
            state,
            started_at: None,
            finished_at: None,
            url: None,
            steps: Vec::new(),
            is_current: false,
            runner_name: None,
            log_ref: None,
            estimated_duration_seconds: None,
        }
    }
}

/// The live pipeline a VM's runner is part of: the pipeline's jobs (the VM's own flagged), each with its steps.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PipelineDetail {
    /// The forge that runs it.
    pub forge: ForgeId,
    /// The workflow, pipeline or build name.
    pub title: String,
    /// The repository.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repository: Option<String>,
    /// The branch or tag.
    #[serde(rename = "ref", skip_serializing_if = "Option::is_none")]
    pub git_ref: Option<String>,
    /// The commit.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub sha: Option<String>,
    /// The run's page on the forge, when the API gives one.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub url: Option<String>,
    /// Where it is in its run.
    pub state: PipelineStepState,
    /// When it started.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub started_at: Option<ReferenceDate>,
    /// Its jobs.
    pub jobs: Vec<PipelineJob>,
    /// Whether the jobs carry steps.
    pub granularity: PipelineGranularity,
    /// When the forge was asked.
    pub fetched_at: ReferenceDate,
}

impl PipelineDetail {
    /// A pipeline with nothing known but its jobs, in the state they add up to.
    #[must_use]
    pub fn new(forge: ForgeId, title: impl Into<String>, jobs: Vec<PipelineJob>, fetched_at: Timestamp) -> Self {
        let states: Vec<_> = jobs.iter().map(|job| job.state).collect();
        Self {
            forge,
            title: title.into(),
            repository: None,
            git_ref: None,
            sha: None,
            url: None,
            state: PipelineStepState::aggregate(&states),
            started_at: None,
            jobs,
            granularity: PipelineGranularity::Step,
            fetched_at: fetched_at.into(),
        }
    }

    /// The job this VM is running (falls back to the first).
    #[must_use]
    pub fn current_job(&self) -> Option<&PipelineJob> {
        self.jobs.iter().find(|job| job.is_current).or(self.jobs.first())
    }
}

/// A step's (or job's) output so far, cleaned of terminal escapes and bounded to its most recent part.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct PipelineLog {
    /// The output.
    pub text: String,
    /// What it covers.
    pub scope: PipelineLogScope,
    /// The output was too long and its start is cut.
    pub truncated: bool,
    /// When the forge was asked.
    pub fetched_at: ReferenceDate,
}

#[cfg(test)]
mod tests {
    use super::PipelineStepState::{Cancelled, Failed, Pending, Running, Skipped, Succeeded};
    use super::*;

    fn at(unix_seconds: f64) -> Timestamp {
        Timestamp::from_unix_seconds(unix_seconds).unwrap()
    }

    // PipelineDetailTests

    #[test]
    fn a_pipelines_state_follows_from_its_jobs() {
        for (states, expected) in [
            (vec![], Pending),
            (vec![Succeeded, Succeeded], Succeeded),
            (vec![Succeeded, Running], Running),
            (vec![Succeeded, Pending], Running),
            (vec![Pending, Pending], Pending),
            (vec![Succeeded, Failed], Failed),
            (vec![Succeeded, Cancelled], Cancelled),
            (vec![Cancelled, Failed], Failed),
            (vec![Skipped], Succeeded),
        ] {
            assert_eq!(PipelineStepState::aggregate(&states), expected, "{states:?}");
        }
    }

    #[test]
    fn status_and_conclusion_map_to_a_state() {
        for (status, conclusion, expected) in [
            (Some("queued"), None, Pending),
            (Some("In_Progress"), None, Running),
            (Some("completed"), Some("success"), Succeeded),
            (Some("completed"), Some("timed_out"), Failed),
            (Some("completed"), Some("skipped"), Skipped),
            (Some("completed"), Some("Cancelled"), Cancelled),
            (Some("completed"), Some("new thing"), Pending),
            (None, None, Pending),
        ] {
            assert_eq!(
                PipelineStepState::from_status(status, conclusion),
                expected,
                "{status:?} {conclusion:?}"
            );
        }
    }

    #[test]
    fn a_pipeline_round_trips_through_swifts_json() {
        let mut job = PipelineJob::new("j", "Test", Running);
        job.started_at = Some(at(978_307_300.0).into());
        job.steps = vec![PipelineStep::new("run", Running)];
        job.is_current = true;
        let mut detail = PipelineDetail::new(ForgeId::Buildkite, "iOS #1", vec![job], at(978_307_400.0));
        detail.granularity = PipelineGranularity::Job;
        detail.git_ref = Some("main".to_owned());

        let json = serde_json::json!({
            "forge": "buildkite", "title": "iOS #1", "ref": "main", "state": "running", "granularity": "job",
            "fetchedAt": 200.0,
            "jobs": [{
                "id": "j", "name": "Test", "state": "running", "startedAt": 100.0, "isCurrent": true,
                "steps": [{"name": "run", "state": "running"}],
            }],
        });
        assert_eq!(serde_json::to_value(&detail).unwrap(), json);
        assert_eq!(serde_json::from_value::<PipelineDetail>(json).unwrap(), detail);
    }

    #[test]
    fn the_current_job_falls_back_to_the_first() {
        let mut current = PipelineJob::new("2", "b", Running);
        current.is_current = true;
        let detail = |jobs| PipelineDetail::new(ForgeId::GitHub, "CI", jobs, at(0.0));
        let first = PipelineJob::new("1", "a", Succeeded);
        assert_eq!(
            detail(vec![first.clone(), current.clone()]).current_job(),
            Some(&current)
        );
        assert_eq!(detail(vec![first.clone()]).current_job(), Some(&first));
        assert_eq!(detail(vec![]).current_job(), None);
    }

    #[test]
    fn a_log_round_trips_through_swifts_json() {
        let json = r#"{"text":"ok","scope":"step","truncated":true,"fetchedAt":200.0}"#;
        let log: PipelineLog = serde_json::from_str(json).unwrap();
        assert_eq!(log.fetched_at.timestamp(), at(978_307_400.0));
        assert_eq!(serde_json::to_string(&log).unwrap(), json);
    }
}
