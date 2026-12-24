//! The jobs of the scope and their pipelines.
//!
//! GitLab has no list of a group's jobs, so they are read from each of its projects, within bounds.

use std::collections::BTreeSet;

use futures_util::future::try_join;
use futures_util::stream::{self, StreamExt as _, TryStreamExt as _};
use kinhin_domain::Timestamp;
use reqwest::Method;

use super::{FORGE, GitLabClient, PAGE_SIZE, encoded};
use crate::Error;
use crate::gitlab::models::{Job, JobEntry, JobState, Pipeline, PipelineEntry, Project, Scope};
use crate::http::{Call, MAX_RESPONSE_BYTES};

/// The most projects of a group whose jobs are read.
const MAX_PROJECTS: usize = 50;
/// The projects that are read at the same time.
const PARALLEL_READS: usize = 8;
/// The most pages of one project's jobs in one state: far more than any fleet serves.
const MAX_JOB_PAGES: usize = 5;
/// A project without activity for this many seconds has no jobs that wait.
const ACTIVITY_SECONDS: f64 = 24.0 * 3600.0;

/// Which jobs are asked for.
#[derive(Clone, Copy)]
pub(in crate::gitlab) enum Status {
    Pending,
    Running,
}

impl GitLabClient {
    /// The jobs of the scope with a status, the oldest first.
    ///
    /// A single project that cannot be read is an error: it would look like an empty queue. In a group it must not hide
    /// the jobs of the others, so it is left out with a warning, unless no project can be read, the token is refused or
    /// the server does not answer.
    pub(in crate::gitlab) async fn jobs(&self, status: Status, scope: &Scope) -> Result<Vec<Job>, Error> {
        let projects = match scope {
            Scope::Project(project) => return self.project_jobs(status, project).await.map(sorted),
            Scope::Group(id) => self.projects(*id).await?,
        };
        // Collected first: the compiler cannot tell that a stream of borrowing closures may move between threads.
        let reads: Vec<_> = projects
            .iter()
            .take(MAX_PROJECTS)
            .map(|project| self.group_member_jobs(status, project))
            .collect();
        let reads: Vec<Result<Vec<Job>, Error>> = stream::iter(reads).buffered(PARALLEL_READS).try_collect().await?;
        if reads.iter().any(Result::is_ok) {
            return Ok(sorted(reads.into_iter().flatten().flatten().collect()));
        }
        // Without any project there is no error, and no job.
        reads.into_iter().next().unwrap_or(Ok(Vec::new()))
    }

    /// The jobs of one project of a group, or why it is left out.
    async fn group_member_jobs(&self, status: Status, project: &Project) -> Result<Result<Vec<Job>, Error>, Error> {
        let jobs = self.project_jobs(status, project).await;
        match &jobs {
            Err(Error::Unauthorized { .. } | Error::Network { .. } | Error::TooLarge { .. }) => return jobs.map(Ok),
            Err(error) => {
                let text = format!("skipping jobs of {}: {error}", project.path);
                self.services().log.warn(FORGE.as_str(), &text);
            }
            Ok(_) => {}
        }
        Ok(jobs)
    }

    async fn project_jobs(&self, status: Status, project: &Project) -> Result<Vec<Job>, Error> {
        let status = match status {
            Status::Pending => "pending",
            Status::Running => "running",
        };
        let mut found = Vec::new();
        let mut seen = BTreeSet::new();
        for page in 1..=MAX_JOB_PAGES {
            let path = format!(
                "/projects/{}/jobs?scope%5B%5D={status}&per_page={PAGE_SIZE}&page={page}",
                project.id
            );
            let batch: Vec<JobEntry> = self.get("jobs", &path).await?;
            let is_last = batch.len() < PAGE_SIZE;
            // The pages move while jobs change their state, so one can be on two of them.
            let new = batch.into_iter().filter(|job| seen.insert(job.id));
            found.extend(new.map(|job| job.read_from(project)));
            if is_last {
                break;
            }
        }
        Ok(found)
    }

    /// The projects of a group and its subgroups where something happened lately. Those that are only shared with the
    /// group are not its to serve.
    async fn projects(&self, group: i64) -> Result<Vec<Project>, Error> {
        let services = self.services();
        let since = services.now().map(|now| now.unix_seconds() - ACTIVITY_SECONDS);
        let since = since.and_then(|since| Timestamp::from_unix_seconds(since).ok());
        let since = since.map_or_else(String::new, |since| {
            format!("&last_activity_after={}", encoded(&since.to_iso8601()))
        });
        let path = format!(
            "/groups/{group}/projects?include_subgroups=true&archived=false&with_shared=false&simple=true\
             &order_by=last_activity_at{since}"
        );
        self.projects
            .get(&*services.clock, self.paged("group projects", &path))
            .await
    }

    /// The pipeline of `job` and its jobs in the order they were made; `None` when GitLab did not name it.
    pub(in crate::gitlab) async fn pipeline(
        &self,
        job: &Job,
    ) -> Result<Option<(i64, Pipeline, Vec<PipelineEntry>)>, Error> {
        let Some(id) = job.pipeline else {
            return Ok(None);
        };
        let path = format!("/projects/{}/pipelines/{id}", job.project.id);
        let jobs = format!("{path}/jobs?per_page={PAGE_SIZE}");
        let (pipeline, mut jobs): (_, Vec<PipelineEntry>) =
            try_join(self.get("pipeline", &path), self.get("pipeline jobs", &jobs)).await?;
        jobs.sort_by_key(|job| job.id);
        Ok(Some((id, pipeline, jobs)))
    }

    pub(in crate::gitlab) async fn job(&self, project: &str, id: i64) -> Result<JobState, Error> {
        self.get("job", &format!("/projects/{}/jobs/{id}", encoded(project)))
            .await
    }

    /// The log of a job as far as there is one.
    pub(in crate::gitlab) async fn trace(&self, project: i64, job: i64) -> Result<String, Error> {
        let url = self.url(&format!("/projects/{project}/jobs/{job}/trace"));
        let call = Call::new(Method::GET, url, MAX_RESPONSE_BYTES).accepting("text/plain");
        let trace = self.send(call).await?;
        Ok(String::from_utf8_lossy(&trace.body).into_owned())
    }
}

fn sorted(mut jobs: Vec<Job>) -> Vec<Job> {
    jobs.sort_by_key(|job| job.id);
    jobs
}
