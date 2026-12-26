//! The jobs of the scope and their pipelines.
//!
//! GitLab has no list of a group's jobs, so they are read from each of its projects, within bounds.

use std::collections::BTreeSet;
use std::sync::atomic::Ordering;

use futures_util::future::try_join;
use futures_util::stream::{self, StreamExt as _, TryStreamExt as _};
use kinhin_domain::{FinishedJob, Timestamp};
use reqwest::Method;

use super::{FORGE, GitLabClient, PAGE_SIZE, encoded};
use crate::Error;
use crate::gitlab::models::{Job, JobEntry, JobState, Pipeline, PipelineEntry, Project, Scope};
use crate::history::newest;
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
    /// Also those that are being cancelled: their runner still runs the `after_script` and reports the end.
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
        self.read_or_skipped(self.project_jobs(status, project).await, project)
    }

    /// `jobs`, or why `project` is left out. An error that all projects would have is no reason.
    fn read_or_skipped<T>(&self, jobs: Result<T, Error>, project: &Project) -> Result<Result<T, Error>, Error> {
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
            Status::Running if self.has_canceling.load(Ordering::Relaxed) => "running&scope%5B%5D=canceling",
            Status::Running => "running",
        };
        let mut found = Vec::new();
        let mut seen = BTreeSet::new();
        for page in 1..=MAX_JOB_PAGES {
            let batch = self.job_page(project, status, page).await?;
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

    /// The jobs of the scope that went well and ended at `since` or later, the newest first, at most `limit`. A project of
    /// a group that cannot be read is left out as in [`jobs`](Self::jobs).
    pub(in crate::gitlab) async fn finished_jobs(
        &self,
        scope: &Scope,
        since: Timestamp,
        limit: usize,
    ) -> Result<Vec<FinishedJob>, Error> {
        let projects = match scope {
            Scope::Project(project) => return Ok(newest(self.passed_jobs(project, since).await?, since, limit)),
            Scope::Group(id) => self.projects(*id).await?,
        };
        let mut found = Vec::new();
        let mut failure = None;
        let mut has_read = false;
        for project in projects.iter().take(MAX_PROJECTS) {
            match self.read_or_skipped(self.passed_jobs(project, since).await, project)? {
                Ok(jobs) => {
                    has_read = true;
                    found.extend(jobs);
                }
                Err(error) => failure = failure.or(Some(error)),
            }
        }
        match failure.filter(|_| !has_read) {
            Some(error) => Err(error),
            None => Ok(newest(found, since, limit)),
        }
    }

    async fn passed_jobs(&self, project: &Project, since: Timestamp) -> Result<Vec<FinishedJob>, Error> {
        let mut found = Vec::new();
        for page in 1..=MAX_JOB_PAGES {
            let batch = self.job_page(project, "success", page).await?;
            // The last one made is the first in the list.
            let is_old = |job: &JobEntry| job.finished_at().is_some_and(|finished| finished < since);
            let is_last = batch.len() < PAGE_SIZE || batch.last().is_some_and(is_old);
            found.extend(batch.into_iter().filter_map(|job| job.into_finished(project)));
            if is_last {
                break;
            }
        }
        Ok(found)
    }

    async fn job_page(&self, project: &Project, status: &str, page: usize) -> Result<Vec<JobEntry>, Error> {
        let path = format!(
            "/projects/{}/jobs?scope%5B%5D={status}&per_page={PAGE_SIZE}&page={page}",
            project.id
        );
        self.get("jobs", &path).await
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
