//! What Azure DevOps answers. Ported from `AzureDevOpsModels.swift`.

use std::collections::BTreeMap;

use kinhin_domain::{
    ForgeJob, ForgeRunner, JobCorrelation, JobOutcome, JobResult, PipelineJob, PipelineStep, PipelineStepState,
    ReferenceDate, Timestamp,
};
use serde::{Deserialize, Serialize};
use serde_json::Value;

use super::demands::{is_same, routing_labels};
use crate::json::lenient;

/// Every list comes in one of these.
#[derive(Deserialize)]
pub(super) struct List<T> {
    pub(super) value: Vec<T>,
}

#[derive(Deserialize)]
pub(super) struct Pool {
    pub(super) id: i64,
    pub(super) name: String,
}

/// What stops an agent from being given jobs.
#[derive(Serialize)]
pub(super) struct Disabled {
    pub(super) enabled: bool,
    pub(super) id: i64,
}

/// An agent of the pool, connected or not.
#[derive(Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Agent {
    pub(super) id: i64,
    pub(super) name: String,
    status: Option<String>,
    assigned_request: Option<Request>,
    /// Its last job that is over.
    pub(super) last_completed_request: Option<Request>,
    enabled: Option<bool>,
    /// Only in the list that is asked for them.
    user_capabilities: Option<BTreeMap<String, String>>,
    system_capabilities: Option<BTreeMap<String, String>>,
}

/// The job of an agent. How it went is only shown, so a value of another type there costs no agent.
#[derive(Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Request {
    #[serde(rename = "requestId")]
    pub(super) id: i64,
    #[serde(default, deserialize_with = "lenient")]
    result: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    assign_time: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    finish_time: Option<String>,
}

impl Request {
    pub(super) fn outcome(&self) -> JobOutcome {
        outcome(
            self.result.as_deref(),
            self.assign_time.as_deref(),
            self.finish_time.as_deref(),
        )
    }
}

impl Agent {
    pub(super) fn is_online(&self) -> bool {
        self.status.as_deref() == Some("online")
    }

    pub(super) const fn is_busy(&self) -> bool {
        self.assigned_request.is_some()
    }

    /// A disabled agent is given no job, and finishes the one it has.
    pub(super) fn is_enabled(&self) -> bool {
        self.enabled != Some(false)
    }

    /// Whether it says that it has the capability `name`, with `value` when there is one.
    pub(super) fn has_capability(&self, name: &str, value: Option<&str>) -> bool {
        let kinds = [&self.user_capabilities, &self.system_capabilities];
        let mut all = kinds.into_iter().flatten().flatten();
        all.any(|(own, own_value)| is_same(own, name) && value.is_none_or(|value| is_same(own_value, value)))
    }
}

impl From<Agent> for ForgeRunner {
    fn from(agent: Agent) -> Self {
        Self {
            online: agent.is_online(),
            ..Self::online(agent.id.to_string(), agent.name.clone(), agent.is_busy())
        }
    }
}

/// A job, from when it waits for an agent.
#[derive(Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct JobRequest {
    #[serde(rename = "requestId")]
    pub(super) id: i64,
    job_name: Option<String>,
    assign_time: Option<String>,
    result: Option<String>,
    finish_time: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    queue_time: Option<String>,
    demands: Option<Vec<Demand>>,
    reserved_agent: Option<Named>,
    /// The pipeline.
    definition: Option<Named>,
    /// Where the pipeline view finds the build. Azure does not document these, so they may change.
    #[serde(default, deserialize_with = "lenient")]
    job_id: Option<String>,
    /// The project.
    #[serde(default, deserialize_with = "lenient")]
    scope_id: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    owner: Option<Owner>,
}

#[derive(Clone, Deserialize)]
struct Named {
    name: Option<String>,
}

/// The build.
#[derive(Clone, Deserialize)]
struct Owner {
    #[serde(default, deserialize_with = "lenient")]
    id: Option<OwnerId>,
}

#[derive(Clone, Deserialize)]
#[serde(untagged)]
enum OwnerId {
    Number(i64),
    Text(String),
}

/// Some versions of the API say it in one text, others in two.
#[derive(Clone, Deserialize)]
#[serde(untagged)]
enum Demand {
    Text(String),
    Parts { name: String, value: Option<String> },
}

impl From<Demand> for String {
    fn from(demand: Demand) -> Self {
        match demand {
            Demand::Text(text) => text,
            Demand::Parts { name, value: None } => name,
            Demand::Parts {
                name,
                value: Some(value),
            } => format!("{name} -equals {value}"),
        }
    }
}

/// Where the build of a job is.
pub(super) struct BuildPlace<'a> {
    pub(super) project: &'a str,
    pub(super) build: i64,
}

impl JobRequest {
    /// Whether it waits for an agent. One that is reserved for an agent has it, and is no demand for another.
    pub(super) const fn is_queued(&self) -> bool {
        self.assign_time.is_none() && !self.is_finished() && self.reserved_agent.is_none()
    }

    pub(super) const fn is_running(&self) -> bool {
        self.assign_time.is_some() && !self.is_finished()
    }

    pub(super) const fn is_finished(&self) -> bool {
        self.result.is_some() || self.finish_time.is_some()
    }

    pub(super) fn agent(&self) -> Option<&str> {
        self.reserved_agent.as_ref()?.name.as_deref()
    }

    pub(super) fn pipeline(&self) -> Option<&str> {
        self.definition.as_ref()?.name.as_deref()
    }

    pub(super) fn demands(&self) -> Vec<String> {
        self.demands.iter().flatten().cloned().map(Into::into).collect()
    }

    fn build(&self) -> Option<i64> {
        match self.owner.as_ref()?.id.as_ref()? {
            OwnerId::Number(id) => Some(*id),
            OwnerId::Text(id) => id.parse().ok(),
        }
    }

    pub(super) fn place(&self) -> Option<BuildPlace<'_>> {
        let project = self.scope_id.as_deref()?;
        self.build().map(|build| BuildPlace { project, build })
    }

    /// How it ended. Empty while it has not.
    pub(super) fn outcome(&self) -> JobOutcome {
        if !self.is_finished() {
            return JobOutcome::default();
        }
        outcome(
            self.result.as_deref(),
            self.assign_time.as_deref(),
            self.finish_time.as_deref(),
        )
    }

    /// The build is the run and the request the job. The pipeline stands for the repository too: Azure says neither.
    pub(super) fn correlation(&self) -> JobCorrelation {
        let pipeline = self.pipeline().map(str::to_owned);
        JobCorrelation {
            run_id: self.build().map(|build| build.to_string()),
            job_id: Some(self.id.to_string()),
            workflow: pipeline.clone(),
            job_name: self.job_name.clone(),
            repository: pipeline,
            enqueued_at: date(self.queue_time.as_deref()),
            started_at: date(self.assign_time.as_deref()),
            ..JobCorrelation::default()
        }
    }
}

impl From<JobRequest> for ForgeJob {
    fn from(request: JobRequest) -> Self {
        Self {
            repository: request.pipeline().map(str::to_owned),
            labels: Some(routing_labels(request.demands())),
            correlation: Some(request.correlation()),
            ..Self::new(request.job_name.unwrap_or_else(|| "azure-job".to_owned()))
        }
    }
}

fn outcome(result: Option<&str>, assigned: Option<&str>, finished: Option<&str>) -> JobOutcome {
    JobOutcome {
        result: JobResult::from_azure(result),
        started_at: date(assigned),
        completed_at: date(finished),
        ..JobOutcome::default()
    }
}

/// The jobs of a list that can be read, and how many cannot: one odd old job must not hide the others.
pub(super) fn readable(list: List<Value>) -> (Vec<JobRequest>, usize) {
    let (mut read, mut skipped) = (Vec::new(), 0);
    for value in list.value {
        match JobRequest::deserialize(value) {
            Ok(request) => read.push(request),
            Err(_) => skipped += 1,
        }
    }
    (read, skipped)
}

/// The stages, jobs and tasks of a build.
#[derive(Deserialize)]
pub(super) struct Timeline {
    records: Vec<Record>,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Record {
    id: String,
    /// The record it is a part of.
    parent_id: Option<String>,
    #[serde(rename = "type")]
    kind: Option<String>,
    name: Option<String>,
    state: Option<String>,
    result: Option<String>,
    order: Option<i64>,
    start_time: Option<String>,
    finish_time: Option<String>,
    /// The name of the agent.
    worker_name: Option<String>,
    log: Option<Log>,
}

#[derive(Deserialize)]
struct Log {
    id: Option<i64>,
}

impl Timeline {
    /// The jobs of the build with their tasks, all in their order. `mine` is the one that the agent `runner` has.
    pub(super) fn jobs(&self, mine: &JobRequest, place: &BuildPlace<'_>, runner: &str) -> Vec<PipelineJob> {
        let job = |job: &Record| {
            let is_mine = mine.job_id.as_ref().is_some_and(|id| is_same(id, &job.id));
            let tasks = self.of_kind("Task").into_iter();
            let tasks = tasks.filter(|task| task.parent_id.as_ref() == Some(&job.id));
            PipelineJob {
                started_at: job.started_at(),
                finished_at: job.finished_at(),
                steps: tasks.map(|task| task.step(place)).collect(),
                is_current: is_mine || job.worker_name.as_deref() == Some(runner),
                log_ref: job.log_ref(place),
                ..PipelineJob::new(job.id.clone(), job.name.as_deref().unwrap_or("job"), job.state())
            }
        };
        self.of_kind("Job").into_iter().map(job).collect()
    }

    fn of_kind(&self, kind: &str) -> Vec<&Record> {
        let records = self.records.iter();
        let mut found: Vec<_> = records.filter(|record| record.kind.as_deref() == Some(kind)).collect();
        found.sort_by_key(|record| record.order.unwrap_or_default());
        found
    }
}

impl Record {
    fn step(&self, place: &BuildPlace<'_>) -> PipelineStep {
        PipelineStep {
            started_at: self.started_at(),
            finished_at: self.finished_at(),
            log_ref: self.log_ref(place),
            ..PipelineStep::new(self.name.as_deref().unwrap_or("task"), self.state())
        }
    }

    fn state(&self) -> PipelineStepState {
        state(self.state.as_deref(), self.result.as_deref())
    }

    fn started_at(&self) -> Option<ReferenceDate> {
        date(self.start_time.as_deref()).map(Into::into)
    }

    fn finished_at(&self) -> Option<ReferenceDate> {
        date(self.finish_time.as_deref()).map(Into::into)
    }

    fn log_ref(&self, BuildPlace { project, build }: &BuildPlace<'_>) -> Option<String> {
        let log = self.log.as_ref()?.id?;
        Some(format!("{project}|{build}|{log}"))
    }
}

/// What is shown above the jobs.
#[derive(Default, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Build {
    #[serde(rename = "buildNumber")]
    number: Option<String>,
    pub(super) source_branch: Option<String>,
    pub(super) source_version: Option<String>,
    definition: Option<Named>,
    #[serde(rename = "_links")]
    links: Option<Links>,
}

#[derive(Deserialize)]
struct Links {
    web: Option<Link>,
}

#[derive(Deserialize)]
struct Link {
    href: Option<String>,
}

impl Build {
    /// The name of the pipeline, or `other` when the build does not say, and the number of the build.
    pub(super) fn title(&self, other: Option<&str>) -> String {
        let name = self
            .definition
            .as_ref()
            .and_then(|definition| definition.name.as_deref());
        let number = self.number.as_ref().map(|number| format!("#{number}"));
        let parts = [name.or(other).map(str::to_owned), number];
        parts.into_iter().flatten().collect::<Vec<_>>().join(" ")
    }

    pub(super) fn page(&self) -> Option<String> {
        self.links.as_ref()?.web.as_ref()?.href.clone()
    }
}

fn state(state: Option<&str>, result: Option<&str>) -> PipelineStepState {
    let lower = |text: Option<&str>| text.unwrap_or_default().to_lowercase();
    if lower(state) == "inprogress" {
        return PipelineStepState::Running;
    }
    match &*lower(result) {
        _ if lower(state) == "pending" => PipelineStepState::Pending,
        "succeeded" | "succeededwithissues" => PipelineStepState::Succeeded,
        "failed" => PipelineStepState::Failed,
        "canceled" | "abandoned" => PipelineStepState::Cancelled,
        "skipped" => PipelineStepState::Skipped,
        _ => PipelineStepState::Pending,
    }
}

fn date(text: Option<&str>) -> Option<Timestamp> {
    text.and_then(Timestamp::parse_iso8601)
}

#[cfg(test)]
mod tests {
    use super::*;

    // AzureDevOpsForge.state
    #[test]
    fn every_state_is_one_of_ours() {
        for (text, result, expected) in [
            (Some("inProgress"), None, PipelineStepState::Running),
            (Some("pending"), Some("succeeded"), PipelineStepState::Pending),
            (Some("completed"), Some("succeeded"), PipelineStepState::Succeeded),
            (
                Some("completed"),
                Some("succeededWithIssues"),
                PipelineStepState::Succeeded,
            ),
            (Some("completed"), Some("failed"), PipelineStepState::Failed),
            (Some("completed"), Some("canceled"), PipelineStepState::Cancelled),
            (Some("completed"), Some("abandoned"), PipelineStepState::Cancelled),
            (Some("completed"), Some("skipped"), PipelineStepState::Skipped),
            (Some("completed"), None, PipelineStepState::Pending),
            (None, None, PipelineStepState::Pending),
        ] {
            assert_eq!(state(text, result), expected);
        }
    }
}
