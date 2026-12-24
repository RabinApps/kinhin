//! What GitLab answers. Ported from `GitLabModels.swift`.

use kinhin_domain::{
    FinishedJob, ForgeJob, JobCorrelation, JobOutcome, JobResult, PipelineJob, PipelineStepState, ReferenceDate,
    Timestamp,
};
use serde::{Deserialize, Serialize};

/// A project.
#[derive(Clone, Debug, PartialEq, Eq, Deserialize)]
pub(super) struct Project {
    pub(super) id: i64,
    #[serde(rename = "path_with_namespace")]
    pub(super) path: String,
}

#[derive(Deserialize)]
pub(super) struct Group {
    pub(super) id: i64,
    pub(super) full_path: String,
}

/// What the path of an account turned out to be.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) enum Scope {
    Project(Project),
    /// The id of a group.
    Group(i64),
}

impl Scope {
    pub(super) const fn is_group(&self) -> bool {
        matches!(self, Self::Group(_))
    }
}

/// What `POST /user/runners` is asked for.
#[derive(Serialize)]
pub(super) struct NewRunner<'a> {
    pub(super) description: &'a str,
    pub(super) tag_list: &'a [String],
    pub(super) run_untagged: bool,
    #[serde(flatten)]
    pub(super) owner: Owner,
}

#[derive(Serialize)]
#[serde(tag = "runner_type", rename_all = "snake_case")]
pub(super) enum Owner {
    ProjectType { project_id: i64 },
    GroupType { group_id: i64 },
}

#[derive(Deserialize)]
pub(super) struct CreatedRunner {
    pub(super) token: String,
}

#[derive(Clone, Deserialize)]
pub(super) struct Runner {
    pub(super) id: i64,
    /// The name kinhin gave it.
    pub(super) description: Option<String>,
    status: Option<String>,
}

impl Runner {
    /// Whether its agent has connected at least once.
    pub(super) fn has_contacted(&self) -> bool {
        self.status.as_deref() != Some("never_contacted")
    }
}

#[derive(Deserialize)]
pub(super) struct Version {
    pub(super) version: String,
}

#[derive(Deserialize)]
pub(super) struct TokenInfo {
    pub(super) scopes: Vec<String>,
}

#[derive(Deserialize)]
pub(super) struct TreeEntry {
    pub(super) path: String,
    #[serde(rename = "type")]
    pub(super) kind: String,
}

/// The state of a job.
#[derive(Deserialize)]
pub(super) struct JobState {
    status: Option<String>,
    failure_reason: Option<String>,
    started_at: Option<String>,
    finished_at: Option<String>,
}

impl JobState {
    pub(super) fn is_finished(&self) -> bool {
        JobResult::is_finished_gitlab(self.status.as_deref())
    }

    /// How it ended. Empty while it has not.
    pub(super) fn outcome(&self) -> JobOutcome {
        if !self.is_finished() {
            return JobOutcome::default();
        }
        JobOutcome {
            result: JobResult::from_gitlab(self.status.as_deref(), self.failure_reason.as_deref()),
            started_at: date(self.started_at.as_deref()),
            completed_at: date(self.finished_at.as_deref()),
            ..JobOutcome::default()
        }
    }
}

/// A job in the list of a project.
#[derive(Deserialize)]
pub(super) struct JobEntry {
    pub(super) id: i64,
    name: String,
    tag_list: Option<Vec<String>>,
    runner: Option<RunnerName>,
    #[serde(rename = "ref")]
    git_ref: Option<String>,
    commit: Option<Commit>,
    pipeline: Option<PipelineName>,
    created_at: Option<String>,
    started_at: Option<String>,
    finished_at: Option<String>,
}

#[derive(Deserialize)]
struct RunnerName {
    description: Option<String>,
}

#[derive(Deserialize)]
struct Commit {
    id: Option<String>,
}

#[derive(Deserialize)]
struct PipelineName {
    id: Option<i64>,
    source: Option<String>,
    #[serde(rename = "ref")]
    git_ref: Option<String>,
}

/// A job and the project it was read from.
#[derive(Clone)]
pub(super) struct Job {
    pub(super) id: i64,
    name: String,
    pub(super) tags: Vec<String>,
    pub(super) project: Project,
    /// The name of the runner that has it.
    pub(super) runner: Option<String>,
    pub(super) git_ref: Option<String>,
    pub(super) sha: Option<String>,
    pub(super) pipeline: Option<i64>,
    is_merge_request: bool,
    is_origin_known: bool,
    created_at: Option<Timestamp>,
    started_at: Option<Timestamp>,
}

impl JobEntry {
    pub(super) fn finished_at(&self) -> Option<Timestamp> {
        date(self.finished_at.as_deref())
    }

    /// It as a job of the past that went well; `None` when GitLab does not say when it ended.
    pub(super) fn into_finished(self, project: &Project) -> Option<FinishedJob> {
        let completed_at = Some(self.finished_at()?);
        let job = self.read_from(project);
        Some(FinishedJob {
            outcome: JobOutcome {
                result: Some(JobResult::Success),
                started_at: job.started_at,
                completed_at,
                ..JobOutcome::default()
            },
            correlation: JobCorrelation {
                completed_at,
                ..job.correlation()
            },
        })
    }

    pub(super) fn read_from(self, project: &Project) -> Job {
        let (pipeline, source, pipeline_ref) = self
            .pipeline
            .map_or((None, None, None), |it| (it.id, it.source, it.git_ref));
        let source = source.unwrap_or_default();
        // The pipelines that a merge request's pipeline starts have another source, but keep its ref, so either is enough.
        let refs = [self.git_ref.as_deref(), pipeline_ref.as_deref()];
        let has_ref = |test: fn(&str) -> bool| refs.into_iter().flatten().any(test);
        Job {
            id: self.id,
            name: self.name,
            tags: self.tag_list.unwrap_or_default(),
            project: project.clone(),
            runner: self.runner.and_then(|runner| runner.description),
            is_merge_request: source == "merge_request_event"
                || has_ref(|git_ref| git_ref.starts_with("refs/merge-requests/")),
            is_origin_known: !source.is_empty() || has_ref(|git_ref| !git_ref.is_empty()),
            sha: self.commit.and_then(|commit| commit.id),
            pipeline,
            created_at: date(self.created_at.as_deref()),
            started_at: date(self.started_at.as_deref()),
            git_ref: self.git_ref,
        }
    }
}

impl Job {
    fn correlation(&self) -> JobCorrelation {
        JobCorrelation {
            run_id: self.pipeline.map(|id| id.to_string()),
            job_id: Some(self.id.to_string()),
            job_name: Some(self.name.clone()),
            repository: Some(self.project.path.clone()),
            enqueued_at: self.created_at,
            started_at: self.started_at,
            ..JobCorrelation::default()
        }
    }
}

impl From<Job> for ForgeJob {
    /// The ref of a merge request can hold a fork's code, so its jobs count as those of a fork.
    fn from(job: Job) -> Self {
        Self {
            correlation: Some(job.correlation()),
            repository: Some(job.project.path),
            labels: Some(job.tags),
            is_fork: job.is_merge_request,
            fork_known: job.is_origin_known,
            ..Self::new(job.name)
        }
    }
}

#[derive(Deserialize)]
pub(super) struct Pipeline {
    status: Option<String>,
    #[serde(rename = "ref")]
    pub(super) git_ref: Option<String>,
    pub(super) sha: Option<String>,
    pub(super) web_url: Option<String>,
    started_at: Option<String>,
}

impl Pipeline {
    pub(super) fn state(&self) -> PipelineStepState {
        state(self.status.as_deref())
    }

    pub(super) fn started_at(&self) -> Option<ReferenceDate> {
        date(self.started_at.as_deref()).map(Into::into)
    }
}

/// A job in the list of a pipeline.
#[derive(Deserialize)]
pub(super) struct PipelineEntry {
    pub(super) id: i64,
    name: String,
    stage: Option<String>,
    status: Option<String>,
    web_url: Option<String>,
    started_at: Option<String>,
    finished_at: Option<String>,
}

impl PipelineEntry {
    /// `current` is the job the instance has, whose project the pipeline is in.
    pub(super) fn job(self, current: &Job) -> PipelineJob {
        let name = match self.stage {
            Some(stage) => format!("{stage} › {}", self.name),
            None => self.name,
        };
        PipelineJob {
            started_at: date(self.started_at.as_deref()).map(Into::into),
            finished_at: date(self.finished_at.as_deref()).map(Into::into),
            url: self.web_url,
            is_current: self.id == current.id,
            log_ref: Some(format!("{}|{}", current.project.id, self.id)),
            ..PipelineJob::new(self.id.to_string(), name, state(self.status.as_deref()))
        }
    }
}

/// `created`, `pending`, `waiting_for_resource`, `preparing`, `scheduled` and whatever comes later are all pending.
fn state(status: Option<&str>) -> PipelineStepState {
    match status {
        Some("running") => PipelineStepState::Running,
        Some("success") => PipelineStepState::Succeeded,
        Some("failed") => PipelineStepState::Failed,
        Some("canceled" | "canceling") => PipelineStepState::Cancelled,
        Some("skipped" | "manual") => PipelineStepState::Skipped,
        _ => PipelineStepState::Pending,
    }
}

fn date(text: Option<&str>) -> Option<Timestamp> {
    text.and_then(Timestamp::parse_iso8601)
}

#[cfg(test)]
mod tests {
    use super::*;

    // GitLabForge.state
    #[test]
    fn every_status_has_a_state() {
        for (status, expected) in [
            (Some("running"), PipelineStepState::Running),
            (Some("success"), PipelineStepState::Succeeded),
            (Some("failed"), PipelineStepState::Failed),
            (Some("canceled"), PipelineStepState::Cancelled),
            (Some("canceling"), PipelineStepState::Cancelled),
            (Some("skipped"), PipelineStepState::Skipped),
            (Some("manual"), PipelineStepState::Skipped),
            (Some("waiting_for_resource"), PipelineStepState::Pending),
            (None, PipelineStepState::Pending),
        ] {
            assert_eq!(state(status), expected, "{status:?}");
        }
    }
}
