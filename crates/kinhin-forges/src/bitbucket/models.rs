//! What Bitbucket answers. Ported from `BitbucketModels.swift`.

use kinhin_domain::{
    FinishedJob, ForgeId, ForgeRunner, JobCorrelation, JobOutcome, JobResult, PipelineDetail, PipelineGranularity,
    PipelineJob, PipelineStepState, Timestamp,
};
use serde::{Deserialize, Serialize};
use serde_json::Value;

/// A page of a list.
#[derive(Deserialize)]
pub(super) struct Page<T> {
    pub(super) values: Vec<T>,
    /// The address of the next one.
    pub(super) next: Option<String>,
}

/// A workspace or a repository. The braces around the id belong to it.
#[derive(Deserialize)]
pub(super) struct Named {
    pub(super) uuid: String,
}

#[derive(Clone, Deserialize)]
pub(super) struct Repository {
    pub(super) full_name: String,
}

#[derive(Serialize)]
pub(super) struct NewRunner<'a> {
    pub(super) labels: &'a [String],
    pub(super) name: &'a str,
}

#[derive(Clone, Deserialize)]
pub(super) struct Runner {
    pub(super) uuid: String,
    pub(super) name: String,
    state: RunnerState,
}

#[derive(Clone, Deserialize)]
struct RunnerState {
    status: Option<String>,
}

impl Runner {
    pub(super) fn into_runner(self, busy: bool) -> ForgeRunner {
        ForgeRunner {
            online: self.state.status.as_deref() == Some("ONLINE"),
            ..ForgeRunner::online(self.uuid, self.name, busy)
        }
    }
}

/// The one answer with the secret of a runner.
#[derive(Deserialize)]
pub(super) struct CreatedRunner {
    pub(super) uuid: String,
    oauth_client: Option<OauthClient>,
}

#[derive(Deserialize)]
struct OauthClient {
    id: String,
    secret: Option<String>,
}

impl CreatedRunner {
    /// The id and the secret it starts with.
    pub(super) fn into_client(self) -> Option<(String, String)> {
        let OauthClient { id, secret } = self.oauth_client?;
        secret.filter(|secret| !secret.is_empty()).map(|secret| (id, secret))
    }
}

#[derive(Clone, Deserialize)]
pub(super) struct Pipeline {
    pub(super) uuid: String,
    state: State,
    build_number: Option<i64>,
    /// Its shape depends on what started the pipeline.
    target: Option<Value>,
    created_on: Option<String>,
    completed_on: Option<String>,
}

/// The state of a pipeline or a step. `stage` and `result` are there in some states only.
#[derive(Clone, Deserialize)]
struct State {
    name: Option<String>,
    result: Option<Value>,
    stage: Option<Value>,
}

impl State {
    fn name(&self) -> &str {
        self.name.as_deref().unwrap_or_default()
    }

    fn result(&self) -> &str {
        name_in(self.result.as_ref())
    }

    fn stage(&self) -> &str {
        name_in(self.stage.as_ref())
    }
}

fn name_in(value: Option<&Value>) -> &str {
    let name = value.and_then(|value| value.get("name"));
    name.and_then(Value::as_str).unwrap_or_default()
}

impl Pipeline {
    /// Whether it still has something to do.
    pub(super) fn is_active(&self) -> bool {
        matches!(self.state.name(), "PENDING" | "IN_PROGRESS")
    }

    /// Whether it may have a step that ended at `since` or later.
    pub(super) fn ended_since(&self, since: Timestamp) -> bool {
        let ended = self.completed_on.as_deref().or(self.created_on.as_deref());
        self.state.name() == "COMPLETED" && date(ended).is_none_or(|ended| ended >= since)
    }

    /// The commit it was started for.
    pub(super) fn commit(&self) -> Option<&str> {
        self.in_target("/commit/hash")
    }

    fn git_ref(&self) -> Option<&str> {
        self.in_target("/ref_name")
    }

    fn in_target(&self, pointer: &str) -> Option<&str> {
        self.target.as_ref()?.pointer(pointer)?.as_str()
    }
}

/// A step of a pipeline, which is what a runner gets.
#[derive(Clone, Deserialize)]
pub(super) struct Step {
    pub(super) uuid: String,
    pub(super) name: Option<String>,
    state: State,
    /// Not there so far.
    pub(super) runs_on: Option<Vec<String>>,
    started_on: Option<String>,
    completed_on: Option<String>,
}

impl Step {
    pub(super) fn is_running(&self) -> bool {
        self.state.name() == "IN_PROGRESS"
    }

    /// Whether it waits, and not for a person. It may still have to wait for another step.
    pub(super) fn is_pending(&self) -> bool {
        self.state.name() == "PENDING" && !matches!(self.state.stage(), "PAUSED" | "HALTED")
    }

    fn state(&self) -> PipelineStepState {
        match (self.state.name(), self.state.result()) {
            ("IN_PROGRESS", _) => PipelineStepState::Running,
            ("COMPLETED", "SUCCESSFUL") => PipelineStepState::Succeeded,
            ("COMPLETED", "STOPPED") => PipelineStepState::Cancelled,
            ("COMPLETED", "SKIPPED" | "NOT_RUN") => PipelineStepState::Skipped,
            // `FAILED`, `ERROR`, `EXPIRED` and whatever comes later.
            ("COMPLETED", _) => PipelineStepState::Failed,
            _ => PipelineStepState::Pending,
        }
    }

    /// It as a job of the past; `None` while it is not over, or when Bitbucket does not say how long it took.
    pub(super) fn into_finished(self, pipeline: &Pipeline, repository: &str) -> Option<FinishedJob> {
        let started = date(self.started_on.as_deref())?;
        let completed = date(self.completed_on.as_deref())?;
        if self.state.name() != "COMPLETED" {
            return None;
        }
        let result = match self.state.result() {
            "SUCCESSFUL" => Some(JobResult::Success),
            "FAILED" | "ERROR" | "EXPIRED" => Some(JobResult::Failure),
            "STOPPED" => Some(JobResult::Cancellation),
            "SKIPPED" | "NOT_RUN" => Some(JobResult::Skip),
            _ => None,
        };
        Some(FinishedJob {
            correlation: JobCorrelation {
                run_id: Some(pipeline.uuid.clone()),
                job_name: Some(self.name.unwrap_or_else(|| self.uuid.clone())),
                job_id: Some(self.uuid),
                repository: Some(repository.to_owned()),
                enqueued_at: date(pipeline.created_on.as_deref()),
                started_at: Some(started),
                completed_at: Some(completed),
                ..JobCorrelation::default()
            },
            outcome: JobOutcome {
                result,
                started_at: Some(started),
                completed_at: Some(completed),
                ..JobOutcome::default()
            },
        })
    }
}

/// A pipeline that is under way.
#[derive(Clone)]
pub(super) struct Active {
    pub(super) pipeline: Pipeline,
    /// `workspace/repository`.
    pub(super) repository: String,
    /// Each with the labels it asks for.
    pub(super) steps: Vec<(Step, Vec<String>)>,
}

impl Active {
    pub(super) fn is_running(&self) -> bool {
        self.steps.iter().any(|(step, _)| step.is_running())
    }

    /// The steps that run now.
    pub(super) fn running(&self) -> impl Iterator<Item = &(Step, Vec<String>)> {
        self.steps.iter().filter(|(step, _)| step.is_running())
    }

    /// The steps that a runner could take now. They run in their order, so none behind one that runs.
    pub(super) fn waiting(&self) -> impl Iterator<Item = &(Step, Vec<String>)> {
        let upcoming = self.steps.iter().take_while(|(step, _)| !step.is_running());
        upcoming.filter(|(step, _)| step.is_pending())
    }

    /// The pipeline with its steps as jobs. Bitbucket does not say which runner has a step, so each that runs may be the
    /// one of the instance.
    pub(super) fn into_detail(self, now: Timestamp) -> PipelineDetail {
        let Self {
            pipeline,
            repository,
            steps,
        } = self;
        let job = |(step, _): (Step, Vec<String>)| PipelineJob {
            started_at: date(step.started_on.as_deref()).map(Into::into),
            finished_at: date(step.completed_on.as_deref()).map(Into::into),
            is_current: step.is_running(),
            log_ref: Some(format!("{repository}|{}|{}", pipeline.uuid, step.uuid)),
            ..PipelineJob::new(
                step.uuid.clone(),
                step.name.clone().unwrap_or_else(|| "step".to_owned()),
                step.state(),
            )
        };
        let jobs = steps.into_iter().map(job).collect();
        let number = pipeline.build_number;
        let title = number.map_or_else(|| "Pipeline".to_owned(), |number| format!("Pipeline #{number}"));
        let page = |number| format!("https://bitbucket.org/{repository}/pipelines/results/{number}");
        PipelineDetail {
            git_ref: pipeline.git_ref().map(str::to_owned),
            sha: pipeline.commit().map(str::to_owned),
            url: number.map(page),
            started_at: date(pipeline.created_on.as_deref()).map(Into::into),
            granularity: PipelineGranularity::Job,
            repository: Some(repository.clone()),
            ..PipelineDetail::new(ForgeId::Bitbucket, title, jobs, now)
        }
    }
}

fn date(text: Option<&str>) -> Option<Timestamp> {
    text.and_then(Timestamp::parse_iso8601)
}
