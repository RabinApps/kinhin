//! What GitHub answers. Ported from `GitHubModels.swift`.

use kinhin_domain::{
    FinishedJob, ForgeRunner, JobCorrelation, JobOutcome, JobResult, PipelineJob, PipelineStep, PipelineStepState,
    RegistrationToken, Secret, Timestamp,
};
use serde::Deserialize;

/// How many entries a page is asked for: the most there are.
pub(super) const PAGE_SIZE: usize = 100;

#[derive(Deserialize)]
pub(super) struct Registration {
    pub(super) token: String,
    expires_at: Option<String>,
}

impl Registration {
    pub(super) fn into_token(self) -> RegistrationToken {
        RegistrationToken {
            expires_at: date(self.expires_at.as_deref()),
            token: Secret::new(self.token),
        }
    }
}

#[derive(Deserialize)]
pub(super) struct RunnerPage {
    /// How many there are on all pages.
    pub(super) total_count: i64,
    pub(super) runners: Vec<Runner>,
}

/// A registered runner. Its `status` is not read: an ephemeral runner is `offline` between its job and its removal, and
/// is as present then as before.
#[derive(Clone, Deserialize)]
pub(super) struct Runner {
    id: i64,
    name: String,
    busy: bool,
}

impl From<Runner> for ForgeRunner {
    fn from(runner: Runner) -> Self {
        Self::online(runner.id.to_string(), runner.name, runner.busy)
    }
}

#[derive(Deserialize)]
pub(super) struct RunPage {
    pub(super) workflow_runs: Vec<RunEntry>,
}

#[derive(Deserialize)]
pub(super) struct RunEntry {
    id: i64,
    repository: Option<RepositoryName>,
    head_branch: Option<String>,
    head_sha: Option<String>,
    head_repository: Option<RepositoryName>,
    updated_at: Option<String>,
}

#[derive(Deserialize)]
pub(super) struct RepositoryName {
    pub(super) full_name: String,
}

/// A workflow run.
pub(super) struct Run {
    pub(super) id: i64,
    /// The repository it was read from. Its jobs are read from there too.
    pub(super) read_from: String,
    /// The repository its jobs belong to.
    pub(super) repository: String,
    pub(super) git_ref: Option<String>,
    pub(super) sha: Option<String>,
    /// Whether it is for a pull request from a fork; `None` when the answer does not name both repositories.
    pub(super) is_fork: Option<bool>,
    /// When something in it changed last.
    pub(super) updated_at: Option<Timestamp>,
}

impl RunEntry {
    pub(super) fn read_from(self, repository: &str) -> Run {
        let base = self
            .repository
            .map_or_else(|| repository.to_owned(), |repository| repository.full_name);
        // The run of a fork's pull request has the fork as its head.
        let head = self.head_repository.map(|head| head.full_name);
        Run {
            id: self.id,
            read_from: repository.to_owned(),
            is_fork: head.map(|head| head.to_lowercase() != base.to_lowercase()),
            repository: base,
            git_ref: self.head_branch,
            sha: self.head_sha,
            updated_at: date(self.updated_at.as_deref()),
        }
    }
}

#[derive(Deserialize)]
pub(super) struct RunState {
    pub(super) status: String,
}

#[derive(Deserialize)]
pub(super) struct JobPage {
    pub(super) jobs: Vec<Job>,
}

/// A job with its steps.
#[derive(Deserialize)]
pub(super) struct Job {
    pub(super) id: i64,
    run_id: i64,
    pub(super) name: String,
    pub(super) status: String,
    pub(super) labels: Option<Vec<String>>,
    /// The runner that has or had it.
    pub(super) runner_name: Option<String>,
    conclusion: Option<String>,
    pub(super) html_url: Option<String>,
    created_at: Option<String>,
    started_at: Option<String>,
    completed_at: Option<String>,
    pub(super) workflow_name: Option<String>,
    run_attempt: Option<i64>,
    steps: Option<Vec<Step>>,
}

#[derive(Clone, Deserialize)]
struct Step {
    name: String,
    status: String,
    conclusion: Option<String>,
    number: Option<i64>,
    started_at: Option<String>,
    completed_at: Option<String>,
}

impl Job {
    pub(super) fn is_queued(&self) -> bool {
        self.status == "queued"
    }

    pub(super) fn is_running(&self) -> bool {
        self.status == "in_progress"
    }

    pub(super) fn is_completed(&self) -> bool {
        self.status == "completed"
    }

    pub(super) fn correlation(&self, repository: &str) -> JobCorrelation {
        JobCorrelation {
            run_id: Some(self.run_id.to_string()),
            run_attempt: self.run_attempt,
            job_id: Some(self.id.to_string()),
            workflow: self.workflow_name.clone(),
            job_name: Some(self.name.clone()),
            repository: Some(repository.to_owned()),
            enqueued_at: date(self.created_at.as_deref()),
            started_at: date(self.started_at.as_deref()),
            completed_at: date(self.completed_at.as_deref()),
        }
    }

    /// How it ended; nothing yet when it has not.
    pub(super) fn outcome(&self) -> JobOutcome {
        if !self.is_completed() {
            return JobOutcome::default();
        }
        JobOutcome {
            result: JobResult::from_github(self.conclusion.as_deref()),
            started_at: date(self.started_at.as_deref()),
            completed_at: date(self.completed_at.as_deref()),
            steps: self.pipeline_steps(),
        }
    }

    /// It as a job of the past; `None` when it is not over or GitHub does not say how long it took.
    pub(super) fn finished(&self, repository: &str) -> Option<FinishedJob> {
        let outcome = self.outcome();
        (outcome.started_at.is_some() && outcome.completed_at.is_some()).then(|| FinishedJob {
            correlation: self.correlation(repository),
            outcome,
        })
    }

    /// The job as `runner` sees it, which has some job of the same run in `repository`.
    pub(super) fn pipeline_job(&self, runner: &str, repository: &str) -> PipelineJob {
        let state = PipelineStepState::from_status(Some(&self.status), self.conclusion.as_deref());
        PipelineJob {
            started_at: date(self.started_at.as_deref()).map(Into::into),
            finished_at: date(self.completed_at.as_deref()).map(Into::into),
            url: self.html_url.clone(),
            steps: self.pipeline_steps(),
            is_current: self.runner_name.as_deref() == Some(runner),
            runner_name: self.runner_name.clone(),
            log_ref: Some(format!("{repository}|{}", self.id)),
            ..PipelineJob::new(self.id.to_string(), self.name.clone(), state)
        }
    }

    fn pipeline_steps(&self) -> Vec<PipelineStep> {
        let mut steps = self.steps.clone().unwrap_or_default();
        steps.sort_by_key(|step| step.number.unwrap_or_default());
        let steps = steps.into_iter().map(|step| {
            let state = PipelineStepState::from_status(Some(&step.status), step.conclusion.as_deref());
            PipelineStep {
                started_at: date(step.started_at.as_deref()).map(Into::into),
                finished_at: date(step.completed_at.as_deref()).map(Into::into),
                ..PipelineStep::new(step.name, state)
            }
        });
        steps.collect()
    }
}

/// A repository in a list.
#[derive(Deserialize)]
pub(super) struct Repository {
    pub(super) full_name: String,
    pub(super) private: Option<bool>,
    pub(super) has_actions: Option<bool>,
}

#[derive(Deserialize)]
pub(super) struct Tree {
    pub(super) tree: Vec<TreeEntry>,
    pub(super) truncated: Option<bool>,
}

#[derive(Deserialize)]
pub(super) struct TreeEntry {
    pub(super) path: String,
    #[serde(rename = "type")]
    pub(super) kind: String,
}

fn date(text: Option<&str>) -> Option<Timestamp> {
    text.and_then(Timestamp::parse_iso8601)
}
