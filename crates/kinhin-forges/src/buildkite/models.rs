//! What Buildkite answers. Ported from `BuildkiteModels.swift`.

use kinhin_domain::{
    FinishedJob, ForgeId, ForgeJob, ForgeRunner, JobCorrelation, JobOutcome, JobResult, PipelineDetail,
    PipelineGranularity, PipelineJob, PipelineStepState, Timestamp,
};
use serde::{Deserialize, Serialize};

use super::rules::routing_labels;

#[derive(Deserialize)]
pub(super) struct TokenInfo {
    pub(super) scopes: Vec<String>,
}

#[derive(Deserialize)]
pub(super) struct Organization {
    pub(super) slug: String,
}

#[derive(Deserialize)]
pub(super) struct Cluster {
    pub(super) id: String,
    pub(super) name: String,
    /// The queue of a job, and of an agent, that names none.
    pub(super) default_queue_id: Option<String>,
}

#[derive(Deserialize)]
pub(super) struct Queue {
    pub(super) id: String,
    pub(super) key: String,
}

/// A token that agents of a cluster register with.
#[derive(Deserialize)]
pub(super) struct AgentToken {
    pub(super) id: String,
    pub(super) description: Option<String>,
}

#[derive(Serialize)]
pub(super) struct NewAgentToken<'a> {
    pub(super) description: &'a str,
}

/// The one answer with the value of a token.
#[derive(Deserialize)]
pub(super) struct CreatedAgentToken {
    pub(super) token: Option<String>,
}

/// An agent that is connected, or on its way out.
#[derive(Clone, Deserialize)]
pub(super) struct Agent {
    id: String,
    name: String,
    connection_state: Option<String>,
    job: Option<AgentJob>,
}

#[derive(Clone, Deserialize)]
struct AgentJob {}

impl From<Agent> for ForgeRunner {
    fn from(agent: Agent) -> Self {
        Self {
            online: agent.connection_state.as_deref() == Some("connected"),
            ..Self::online(agent.id, agent.name, agent.job.is_some())
        }
    }
}

#[derive(Deserialize)]
pub(super) struct JobLog {
    pub(super) content: Option<String>,
}

#[derive(Clone, Deserialize)]
pub(super) struct Pipeline {
    pub(super) slug: String,
    name: Option<String>,
}

#[derive(Clone, Deserialize)]
pub(super) struct Build {
    pipeline: Pipeline,
    jobs: Vec<Job>,
    number: Option<i64>,
    state: Option<String>,
    web_url: Option<String>,
    branch: Option<String>,
    commit: Option<String>,
    started_at: Option<String>,
}

impl Build {
    /// What runs on an agent. The other steps wait, ask or start another build.
    pub(super) fn into_jobs(self) -> impl Iterator<Item = BuildJob> {
        let Self {
            pipeline, jobs, number, ..
        } = self;
        let jobs = jobs.into_iter().filter(Job::is_script);
        jobs.map(move |job| BuildJob {
            job,
            pipeline: pipeline.slug.clone(),
            build: number,
        })
    }

    pub(super) fn job(&self, id: &str) -> Option<&Job> {
        self.jobs.iter().find(|job| job.id == id)
    }

    /// Whether the agent `name` runs a job of this build.
    pub(super) fn is_on(&self, name: &str) -> bool {
        let is_running = |job: &Job| job.is_script() && job.agent_name() == Some(name) && job.state() == "running";
        self.jobs.iter().any(is_running)
    }

    /// The build with the jobs that run on agents. The agent `name` has the current one.
    pub(super) fn detail(self, name: &str, now: Timestamp) -> PipelineDetail {
        let Self { pipeline, number, .. } = self;
        let title = pipeline.name.unwrap_or_else(|| pipeline.slug.clone());
        let title = number.map_or_else(|| title.clone(), |number| format!("{title} #{number}"));
        let place = number.map(|number| format!("{}|{number}", pipeline.slug));
        let jobs = self.jobs.into_iter().filter(Job::is_script).map(|job| PipelineJob {
            started_at: date(job.started_at.as_deref()).map(Into::into),
            finished_at: date(job.finished_at.as_deref()).map(Into::into),
            is_current: job.agent_name() == Some(name),
            log_ref: place.as_ref().map(|place| format!("{place}|{}", job.id)),
            url: job.web_url.clone(),
            ..PipelineJob::new(job.id.clone(), job.name(), state(job.state()))
        });
        PipelineDetail {
            repository: Some(pipeline.slug.clone()),
            git_ref: self.branch,
            sha: self.commit,
            url: self.web_url,
            state: state(self.state.as_deref().unwrap_or_default()),
            started_at: date(self.started_at.as_deref()).map(Into::into),
            granularity: PipelineGranularity::Job,
            ..PipelineDetail::new(ForgeId::Buildkite, title, jobs.collect(), now)
        }
    }
}

/// A step of a build.
#[derive(Clone, Deserialize)]
pub(super) struct Job {
    id: String,
    #[serde(rename = "type")]
    kind: String,
    name: Option<String>,
    state: Option<String>,
    agent_query_rules: Option<Vec<String>>,
    agent: Option<AgentName>,
    cluster_id: Option<String>,
    web_url: Option<String>,
    created_at: Option<String>,
    /// Since when it waits for an agent.
    runnable_at: Option<String>,
    started_at: Option<String>,
    finished_at: Option<String>,
    exit_status: Option<i64>,
}

#[derive(Clone, Deserialize)]
struct AgentName {
    name: Option<String>,
}

impl Job {
    fn is_script(&self) -> bool {
        self.kind == "script"
    }

    fn agent_name(&self) -> Option<&str> {
        self.agent.as_ref().and_then(|agent| agent.name.as_deref())
    }

    fn state(&self) -> &str {
        self.state.as_deref().unwrap_or_default()
    }

    fn name(&self) -> String {
        self.name.as_ref().unwrap_or(&self.id).clone()
    }

    /// How it ended. Empty while it has not.
    pub(super) fn outcome(&self) -> JobOutcome {
        let state = self.state.as_deref();
        if !JobResult::is_finished_buildkite(state) {
            return JobOutcome::default();
        }
        JobOutcome {
            result: JobResult::from_buildkite(state, self.exit_status),
            started_at: date(self.started_at.as_deref()),
            completed_at: date(self.finished_at.as_deref()),
            ..JobOutcome::default()
        }
    }
}

/// A job that runs on an agent, and where it is from.
pub(super) struct BuildJob {
    job: Job,
    /// The slug of its pipeline.
    pipeline: String,
    build: Option<i64>,
}

impl BuildJob {
    /// Whether it waits for an agent.
    pub(super) fn is_queued(&self) -> bool {
        self.job.state() == "scheduled"
    }

    /// Whether it waits for the agent that a stack holds it for.
    pub(super) fn is_reserved(&self) -> bool {
        self.job.state() == "reserved"
    }

    pub(super) fn id(&self) -> &str {
        &self.job.id
    }

    /// It as a job of the past; `None` unless it passed and Buildkite says how long it took.
    pub(super) fn into_passed(self) -> Option<FinishedJob> {
        let outcome = self.job.outcome();
        outcome.started_at?;
        let correlation = JobCorrelation {
            completed_at: Some(outcome.completed_at?),
            ..self.into_correlation()
        };
        (outcome.result == Some(JobResult::Success)).then_some(FinishedJob { correlation, outcome })
    }

    /// The slug of the pipeline stands for the repository and for the workflow: Buildkite says neither.
    pub(super) fn into_correlation(self) -> JobCorrelation {
        let Self { job, pipeline, build } = self;
        let waits_since = date(job.runnable_at.as_deref()).or_else(|| date(job.created_at.as_deref()));
        JobCorrelation {
            run_id: build.map(|number| number.to_string()),
            job_name: Some(job.name()),
            job_id: Some(job.id),
            workflow: Some(pipeline.clone()),
            repository: Some(pipeline),
            enqueued_at: waits_since,
            started_at: date(job.started_at.as_deref()),
            ..JobCorrelation::default()
        }
    }

    /// Whether an agent has it and is not done with it.
    pub(super) fn is_running(&self) -> bool {
        matches!(self.job.state(), "assigned" | "accepted" | "running") && self.job.agent_name().is_some()
    }

    /// What its agent must have. Buildkite does not say in which cluster every job is, so without one the rules decide.
    pub(super) fn rules_in(&self, cluster: &str) -> Option<&[String]> {
        let is_here = self.job.cluster_id.as_ref().is_none_or(|id| id == cluster);
        is_here.then(|| self.job.agent_query_rules.as_deref().unwrap_or_default())
    }
}

impl From<BuildJob> for ForgeJob {
    fn from(mut job: BuildJob) -> Self {
        let name = job.job.name();
        let rules = job.job.agent_query_rules.take().unwrap_or_default();
        Self {
            runner_name: job.job.agent_name().map(str::to_owned),
            labels: Some(routing_labels(rules)),
            repository: Some(job.pipeline.clone()),
            correlation: Some(job.into_correlation()),
            ..Self::new(name)
        }
    }
}

/// `scheduled`, `assigned`, `accepted`, `waiting`, `limited` and whatever comes later are all pending.
fn state(state: &str) -> PipelineStepState {
    match state {
        "running" | "failing" | "canceling" => PipelineStepState::Running,
        "passed" | "finished" => PipelineStepState::Succeeded,
        "failed" | "timed_out" | "expired" => PipelineStepState::Failed,
        "canceled" => PipelineStepState::Cancelled,
        "skipped" | "broken" | "not_run" | "blocked" => PipelineStepState::Skipped,
        _ => PipelineStepState::Pending,
    }
}

fn date(text: Option<&str>) -> Option<Timestamp> {
    text.and_then(Timestamp::parse_iso8601)
}

#[cfg(test)]
mod tests {
    use super::*;

    // BuildkiteForge.state
    #[test]
    fn every_state_is_one_of_ours() {
        for (states, expected) in [
            (&["running", "failing", "canceling"][..], PipelineStepState::Running),
            (&["passed", "finished"], PipelineStepState::Succeeded),
            (&["failed", "timed_out", "expired"], PipelineStepState::Failed),
            (&["canceled"], PipelineStepState::Cancelled),
            (&["skipped", "broken", "not_run", "blocked"], PipelineStepState::Skipped),
            (&["scheduled", "assigned", "limited", ""], PipelineStepState::Pending),
        ] {
            for text in states {
                assert_eq!(state(text), expected, "{text}");
            }
        }
    }
}
