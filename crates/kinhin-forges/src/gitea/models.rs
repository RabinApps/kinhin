//! What Gitea and Forgejo answer. The shapes differ between releases, so a field that can be missing is optional: a job
//! that names no repository is still a job. Ported from `GiteaModels.swift` and the decoders of `GiteaClient.swift`.

use std::collections::BTreeSet;

use kinhin_domain::{
    FinishedJob, ForgeJob, JobCorrelation, JobOutcome, JobResult, PipelineStep, PipelineStepState, Timestamp,
    is_size_label,
};
use percent_encoding::percent_decode_str;
use serde::Deserialize;

use crate::http::pagination::clamped_count;
use crate::json::lenient;

/// A registered runner.
#[derive(Clone, Debug, Deserialize)]
pub(super) struct GiteaRunner {
    pub(super) id: i64,
    pub(super) name: String,
    status: Option<String>,
    busy: Option<bool>,
}

impl GiteaRunner {
    /// Whether it has a job. Gitea says `busy`, next to the status `online`. Forgejo has no `busy`: a runner with a job is
    /// `active` and one without `idle`.
    pub(super) fn is_busy(&self) -> bool {
        let status = self.status.as_deref();
        self.busy.unwrap_or(matches!(status, Some("busy" | "active")))
    }

    pub(super) fn is_online(&self) -> bool {
        self.status.as_deref() != Some("offline")
    }

    /// Online and not busy, as far as the server knows. It may have a job all the same: see `busy.rs`.
    pub(super) fn reads_idle(&self) -> bool {
        !self.is_busy() && self.is_online()
    }
}

/// A repository, by name or as an object, depending on the release.
#[derive(Deserialize)]
#[serde(untagged)]
enum RepositoryField {
    Name(String),
    Object { full_name: Option<String> },
}

/// One entry of the task list.
#[derive(Clone, Debug, Default, PartialEq, Eq, Deserialize)]
#[serde(from = "TaskEntry")]
pub(super) struct GiteaTask {
    pub(super) id: Option<i64>,
    pub(super) name: Option<String>,
    /// `owner/name`.
    pub(super) repository: Option<String>,
    pub(super) status: Option<String>,
    /// The runner that has it. Forgejo does not say.
    pub(super) runner_name: Option<String>,
    pub(super) git_ref: Option<String>,
    pub(super) sha: Option<String>,
    pub(super) url: Option<String>,
    /// What the web interface calls the run.
    pub(super) title: Option<String>,
    pub(super) run_number: Option<i64>,
    /// The id of the run. Only the list of jobs has it, and the attempt.
    run_id: Option<i64>,
    /// Which attempt of the run. The ids of jobs and of tasks are not the same, and this tells whose `id` is.
    run_attempt: Option<i64>,
    pub(super) created_at: Option<Timestamp>,
    pub(super) started_at: Option<Timestamp>,
    /// The last change, which is the end of a finished task.
    pub(super) updated_at: Option<Timestamp>,
}

impl GiteaTask {
    pub(super) fn is_finished(&self) -> bool {
        JobResult::is_finished_gitea(self.status.as_deref())
    }

    /// What finds the task later; `None` without an id. The number of the run stands for the run when that has no id.
    pub(super) fn correlation(&self) -> Option<JobCorrelation> {
        self.id.map(|id| JobCorrelation {
            run_id: self.run_id.or(self.run_number).map(|run| run.to_string()),
            run_attempt: self.run_attempt,
            job_id: Some(id.to_string()),
            job_name: self.name.clone(),
            repository: self.repository.clone(),
            enqueued_at: self.created_at,
            started_at: self.started_at,
            ..JobCorrelation::default()
        })
    }
}

/// A task as the server writes it. The lenient fields are only shown.
#[derive(Deserialize)]
struct TaskEntry {
    id: Option<i64>,
    name: Option<String>,
    title: Option<String>,
    status: Option<String>,
    runner_name: Option<String>,
    repo_full_name: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    repository: Option<RepositoryField>,
    #[serde(default, deserialize_with = "lenient")]
    head_branch: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    head_sha: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    url: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    display_title: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    run_number: Option<i64>,
    #[serde(default, deserialize_with = "lenient")]
    run_started_at: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    created_at: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    updated_at: Option<String>,
}

impl From<TaskEntry> for GiteaTask {
    fn from(entry: TaskEntry) -> Self {
        let named = match entry.repository {
            Some(RepositoryField::Object { full_name }) => full_name,
            // Without an owner it could be any repository of that name.
            Some(RepositoryField::Name(name)) => Some(name).filter(|name| name.contains('/')),
            None => None,
        };
        Self {
            id: entry.id,
            name: entry.name.or(entry.title),
            repository: entry.repo_full_name.or(named),
            status: entry.status,
            runner_name: entry.runner_name,
            git_ref: entry.head_branch,
            sha: entry.head_sha,
            url: entry.url,
            title: entry.display_title,
            run_number: entry.run_number,
            run_id: None,
            run_attempt: None,
            created_at: date(entry.created_at.as_deref()),
            started_at: date(entry.run_started_at.as_deref()),
            updated_at: date(entry.updated_at.as_deref()),
        }
    }
}

/// A server writes a moment that has not come, such as the end of a job that runs, as the first of 1970.
fn date(text: Option<&str>) -> Option<Timestamp> {
    let date = text.and_then(Timestamp::parse_iso8601);
    date.filter(|date| date.unix_seconds() > 0.0)
}

/// One page of the task list.
#[derive(Deserialize)]
#[serde(from = "TaskList")]
pub(super) struct TaskPage {
    pub(super) tasks: Vec<GiteaTask>,
    /// How many tasks the server listed.
    pub(super) entries: usize,
}

#[derive(Deserialize)]
struct TaskList {
    total_count: Option<i64>,
    entries: Option<Vec<GiteaTask>>,
    /// What current releases call the entries.
    workflow_runs: Option<Vec<GiteaTask>>,
}

impl From<TaskList> for TaskPage {
    fn from(list: TaskList) -> Self {
        let mut tasks = list.entries.or(list.workflow_runs).unwrap_or_default();
        let entries = tasks.len();
        if tasks.is_empty() {
            // Old releases only count. A task without a name is still one that needs a runner.
            let count = clamped_count(list.total_count.unwrap_or_default());
            tasks.resize(count, GiteaTask::default());
        }
        Self { tasks, entries }
    }
}

/// A job that waits for a runner.
#[derive(Deserialize)]
pub(super) struct QueuedJob {
    /// What tells two jobs of one workflow apart that was started twice. Swift does not read it.
    #[serde(default, deserialize_with = "lenient")]
    pub(super) id: Option<i64>,
    name: Option<String>,
    status: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    repository: Option<RepositoryField>,
    /// Gitea names the repository only in here.
    url: Option<String>,
    #[serde(rename = "ref")]
    git_ref: Option<String>,
    head_branch: Option<String>,
    sha: Option<String>,
    head_sha: Option<String>,
    /// What `runs-on` asks for, on Gitea.
    labels: Option<Vec<String>>,
    /// The same on Forgejo.
    runs_on: Option<Vec<String>>,
}

impl QueuedJob {
    pub(super) fn is_waiting(&self) -> bool {
        self.status.as_deref().is_none_or(|status| status == "waiting")
    }

    /// Whether a runner with the labels `served` can take it. The server wants every label, written exactly alike. With
    /// `has_sizes`, one that asks for a size the fleet does not serve is still its own job: its status says why it waits.
    pub(super) fn fits(&self, served: &BTreeSet<&str>, has_sizes: bool) -> bool {
        let mut asked = self.labels.iter().chain(&self.runs_on).flatten();
        asked.all(|label| served.contains(label.as_str()) || has_sizes && is_size_label(label))
    }

    /// `scope` is the repository all jobs of the account belong to, when it serves only one: Forgejo names none.
    pub(super) fn into_forge_job(self, scope: Option<&str>) -> ForgeJob {
        ForgeJob {
            repository: repository_of(self.repository, self.url.as_deref(), scope),
            labels: self.labels.or(self.runs_on),
            git_ref: self.git_ref.or(self.head_branch),
            sha: self.sha.or(self.head_sha),
            correlation: self.id.map(|id| JobCorrelation {
                job_id: Some(id.to_string()),
                ..JobCorrelation::default()
            }),
            ..ForgeJob::new(self.name.unwrap_or_else(|| "job".to_owned()))
        }
    }
}

/// The repository of a job, from the first that says it: its own field, its address and the scope of the account.
fn repository_of(field: Option<RepositoryField>, url: Option<&str>, scope: Option<&str>) -> Option<String> {
    let named = match field {
        Some(RepositoryField::Name(name)) => Some(name),
        Some(RepositoryField::Object { full_name }) => full_name,
        None => None,
    };
    named
        .or_else(|| repository_in(url?))
        .or_else(|| scope.map(str::to_owned))
}

/// `owner/name` from the address of a job, `…/api/v1/repos/<owner>/<name>/actions/jobs/<id>`.
fn repository_in(job_url: &str) -> Option<String> {
    let (_, address) = job_url.split_once("://")?;
    let (_, path) = address.split_once('/')?;
    let path = path.split(['?', '#']).next().unwrap_or_default();
    let path = percent_decode_str(path).decode_utf8().ok()?;
    let parts: Vec<_> = path
        .split('/')
        .filter(|part| !part.is_empty())
        .skip_while(|part| *part != "repos")
        .collect();
    match parts.as_slice() {
        [_, owner, name, "actions", ..] if ![owner, name].iter().any(|part| [".", ".."].contains(*part)) => {
            Some(format!("{owner}/{name}"))
        }
        _ => None,
    }
}

/// A job in the list of finished ones.
#[derive(Deserialize)]
pub(super) struct CompletedJob {
    status: Option<String>,
    pub(super) runner_name: Option<String>,
    conclusion: Option<String>,
    started_at: Option<String>,
    completed_at: Option<String>,
}

impl CompletedJob {
    pub(super) fn is_completed(&self) -> bool {
        self.status.as_deref() == Some("completed")
    }

    pub(super) fn outcome(&self) -> JobOutcome {
        JobOutcome {
            result: JobResult::from_gitea(self.conclusion.as_deref()),
            started_at: date(self.started_at.as_deref()),
            completed_at: date(self.completed_at.as_deref()),
            ..JobOutcome::default()
        }
    }
}

/// A job that a runner has or had, as Gitea shows it from 1.25.
#[derive(Deserialize)]
pub(super) struct ListedJob {
    pub(super) id: Option<i64>,
    run_id: Option<i64>,
    #[serde(default, deserialize_with = "lenient")]
    run_attempt: Option<i64>,
    pub(super) runner_name: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    head_branch: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    head_sha: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    html_url: Option<String>,
    name: Option<String>,
    status: Option<String>,
    conclusion: Option<String>,
    #[serde(default, deserialize_with = "lenient")]
    repository: Option<RepositoryField>,
    url: Option<String>,
    created_at: Option<String>,
    started_at: Option<String>,
    completed_at: Option<String>,
    steps: Option<Vec<ListedStep>>,
}

#[derive(Deserialize)]
struct ListedStep {
    name: String,
    number: Option<i64>,
    status: Option<String>,
    conclusion: Option<String>,
    started_at: Option<String>,
    completed_at: Option<String>,
}

impl ListedJob {
    pub(super) fn is_running(&self) -> bool {
        self.status.as_deref().is_none_or(|status| status == "in_progress")
    }

    /// It as the task that a runner has. `scope` is as in [`QueuedJob::into_forge_job`].
    pub(super) fn into_task(self, scope: Option<&str>) -> GiteaTask {
        GiteaTask {
            id: self.id,
            name: self.name,
            repository: repository_of(self.repository, self.url.as_deref(), scope),
            runner_name: self.runner_name,
            git_ref: self.head_branch,
            sha: self.head_sha,
            url: self.html_url,
            run_id: self.run_id,
            run_attempt: self.run_attempt.or(Some(1)),
            created_at: date(self.created_at.as_deref()),
            started_at: date(self.started_at.as_deref()),
            ..GiteaTask::default()
        }
    }

    /// How it went. Nothing is known yet while it has not ended.
    pub(super) fn outcome(self) -> JobOutcome {
        if self.status.as_deref() != Some("completed") {
            return JobOutcome::default();
        }
        let mut steps = self.steps.unwrap_or_default();
        steps.sort_by_key(|step| step.number.unwrap_or_default());
        JobOutcome {
            result: JobResult::from_gitea(self.conclusion.as_deref()),
            started_at: date(self.started_at.as_deref()),
            completed_at: date(self.completed_at.as_deref()),
            steps: steps.into_iter().map(Into::into).collect(),
        }
    }

    /// It as a job of the past; `None` when the server does not say which it is or how long it took. `scope` is as in
    /// [`QueuedJob::into_forge_job`].
    pub(super) fn into_finished(self, scope: Option<&str>) -> Option<FinishedJob> {
        let started_at = date(self.started_at.as_deref());
        let completed_at = date(self.completed_at.as_deref());
        let id = self.id.filter(|_| started_at.is_some() && completed_at.is_some())?;
        let mut steps = self.steps.unwrap_or_default();
        steps.sort_by_key(|step| step.number.unwrap_or_default());
        Some(FinishedJob {
            correlation: JobCorrelation {
                run_id: self.run_id.map(|id| id.to_string()),
                job_id: Some(id.to_string()),
                job_name: self.name,
                repository: repository_of(self.repository, self.url.as_deref(), scope),
                enqueued_at: date(self.created_at.as_deref()),
                started_at,
                completed_at,
                ..JobCorrelation::default()
            },
            outcome: JobOutcome {
                result: JobResult::from_gitea(self.conclusion.as_deref().or(self.status.as_deref())),
                started_at,
                completed_at,
                steps: steps.into_iter().map(Into::into).collect(),
            },
        })
    }
}

impl From<ListedStep> for PipelineStep {
    fn from(step: ListedStep) -> Self {
        let status = step.status.as_deref();
        let state = PipelineStepState::from_status(status, step.conclusion.as_deref().or(status));
        Self {
            started_at: date(step.started_at.as_deref()).map(Into::into),
            finished_at: date(step.completed_at.as_deref()).map(Into::into),
            ..Self::new(step.name, state)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // GiteaClientTests.testRunnerStatusNamesForgejoBusyRunners
    #[test]
    fn each_server_says_busy_in_its_own_way() {
        let json = r#"[{"id":1,"name":"a","status":"active"},{"id":2,"name":"b","status":"idle"},
            {"id":3,"name":"c","status":"offline"},{"id":4,"name":"d","status":"online","busy":true},
            {"id":5,"name":"e","status":"active","busy":false},{"id":6,"name":"f"}]"#;
        let runners: Vec<GiteaRunner> = serde_json::from_str(json).unwrap();
        let busy: Vec<_> = runners.iter().map(GiteaRunner::is_busy).collect();
        assert_eq!(busy, [true, false, false, true, false, false]);
        let idle: Vec<_> = runners.iter().map(GiteaRunner::reads_idle).collect();
        assert_eq!(idle, [false, true, false, false, true, true]);
    }

    // HostileForgeInputTests.testGiteaJobURLsWithEncodedDotsDoNotNameARepository;
    // ForgeTests.testGitea126QueuedJobShapeCarriesRepositoryRefAndSha, the short path
    #[test]
    fn only_a_plain_job_address_names_a_repository() {
        for (url, repository) in [
            ("https://g/api/v1/repos/acme/api/actions/jobs/1", Some("acme/api")),
            ("https://g/api/v1/repos/acme/a%20b/actions/jobs/1?x#y", Some("acme/a b")),
            ("https://repos/api/v1/repos/acme/api/actions/jobs/1", Some("acme/api")),
            ("https://g/api/v1/repos/%2e%2e/%2e%2e/actions/jobs/1", None),
            ("https://g/api/v1/repos/../x/actions/jobs/1", None),
            ("https://g/api/v1/repos/x/../actions/jobs/1", None),
            ("https://g/api/v1/repos/./x/actions/jobs/1", None),
            ("https://g/api/v1/repos//x/actions/jobs/1", None),
            ("https://g/api/v1/repos/%ff/x/actions/jobs/1", None),
            ("https://g/api/v1/repos/acme", None),
            ("https://g/api/v1/repos/acme/api/issues/1", None),
            ("https://g", None),
            ("acme/api", None),
        ] {
            assert_eq!(repository_in(url).as_deref(), repository, "{url}");
        }
    }

    // GiteaClientTests.testQueuedTasksParsesAttribution
    #[test]
    fn a_tasks_repository_comes_from_the_first_field_that_names_one() {
        for (fields, repository) in [
            (
                r#""repo_full_name":"acme/api","repository":"acme/web""#,
                Some("acme/api"),
            ),
            (r#""repository":{"full_name":"acme/web"}"#, Some("acme/web")),
            (r#""repository":{"id":3}"#, None),
            (r#""repository":"acme/web""#, Some("acme/web")),
            (r#""repository":"web""#, None),
            (r#""repository":[1]"#, None),
            (r#""name":"x""#, None),
        ] {
            let task: GiteaTask = serde_json::from_str(&format!("{{{fields}}}")).unwrap();
            assert_eq!(task.repository.as_deref(), repository, "{fields}");
        }
    }
}
