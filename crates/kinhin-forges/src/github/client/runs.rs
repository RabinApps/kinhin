//! Workflow runs and their jobs. Ported from `GitHubClient+Runs.swift`.
//!
//! GitHub has no list of an organization's runs, so they are read from each of its repositories, within bounds.

use std::cmp::Reverse;
use std::collections::{BTreeMap, BTreeSet};

use futures_util::future::try_join;
use futures_util::stream::{self, StreamExt as _, TryStreamExt as _};
use kinhin_domain::{
    FinishedJob, ForgeId, ForgeJob, ForgeRateLimit, JobCorrelation, JobOutcome, PipelineDetail, Timestamp,
};

use super::{GitHubClient, PARALLEL_READS};
use crate::Error;
use crate::github::credentials::is_repository;
use crate::github::demand::Demand;
use crate::github::models::{Job, JobPage, PAGE_SIZE, RepositoryName, Run, RunPage};
use crate::history::{is_since, newest};

/// The most repositories of an organization whose runs are read.
const MAX_REPOSITORIES: usize = 20;
/// The most runs whose jobs are read for one poll.
const MAX_RUNS: usize = 50;
/// The most pages of jobs of one run. Its 1,000 jobs are more than GitHub lets a run have.
const MAX_JOB_PAGES: usize = 10;
/// In how many of the newest runs a finished job is looked for.
const RECENT_RUNS: usize = 20;

impl GitHubClient {
    /// The jobs that wait for a runner and are the fleet's, each with the run it is in.
    ///
    /// GitHub calls a run `in_progress` as soon as one of its jobs starts, while others still wait, so those runs are
    /// read too.
    pub(in crate::github) async fn queued_jobs(&self, demand: &Demand) -> Result<Vec<(i64, ForgeJob)>, Error> {
        let mut found = Vec::new();
        for (run, jobs) in self.jobs_of(&self.active_runs().await?).await? {
            for job in jobs.into_iter().filter(Job::is_queued) {
                let labels: BTreeSet<_> = job.labels.iter().flatten().cloned().collect();
                let labels: Vec<_> = labels.into_iter().collect();
                if demand.includes(&labels) {
                    let queued = ForgeJob {
                        labels: Some(labels),
                        git_ref: run.git_ref.clone(),
                        sha: run.sha.clone(),
                        is_fork: run.is_fork.unwrap_or_default(),
                        fork_known: run.is_fork.is_some(),
                        ..forge_job(run, &job)
                    };
                    found.push((run.id, queued));
                }
            }
        }
        Ok(found)
    }

    /// The jobs that runners of the scope have now, whoever's runners they are.
    pub(in crate::github) async fn running_jobs(&self) -> Result<Vec<ForgeJob>, Error> {
        let runs = self.active_runs().await?;
        let jobs = self.jobs_of(&runs).await?.into_iter().flat_map(|(run, jobs)| {
            let running = jobs.into_iter().filter(Job::is_running);
            running.map(|mut job| ForgeJob {
                runner_name: job.runner_name.take(),
                ..forge_job(run, &job)
            })
        });
        Ok(jobs.collect())
    }

    /// The run that `runner` has a job of, with all its jobs and their steps.
    pub(in crate::github) async fn pipeline_detail(&self, runner: &str) -> Result<Option<PipelineDetail>, Error> {
        let has_runner = |job: &Job| job.is_running() && job.runner_name.as_deref() == Some(runner);
        // A few at a time: the run is most often one of the first.
        for runs in self.active_runs().await?.chunks(PARALLEL_READS) {
            let jobs = self.jobs_of(runs).await?;
            let found = jobs.iter().find(|(_, jobs)| jobs.iter().any(has_runner));
            if let Some(((run, jobs), now)) = found.zip(self.services().now()) {
                let first = jobs.first();
                let title = first.map(|job| job.workflow_name.as_ref().unwrap_or(&job.name).clone());
                let url = first.and_then(|job| job.html_url.clone());
                let jobs: Vec<_> = jobs
                    .iter()
                    .map(|job| job.pipeline_job(runner, &run.repository))
                    .collect();
                return Ok(Some(PipelineDetail {
                    repository: Some(run.repository.clone()),
                    git_ref: run.git_ref.clone(),
                    sha: run.sha.clone(),
                    url,
                    started_at: jobs.iter().filter_map(|job| job.started_at).min(),
                    ..PipelineDetail::new(ForgeId::GitHub, title.unwrap_or_default(), jobs, now)
                }));
            }
        }
        Ok(None)
    }

    /// Those of `names` whose job ended in one of the newest runs. A runner can take its one job and be gone between
    /// two reads of the runner list, and this is the evidence that it ran.
    pub(in crate::github) async fn finished_runner_names(&self, names: &[String]) -> Result<BTreeSet<String>, Error> {
        // The poll and the removal of runners need what is left more. A budget that was reset since is not low any more.
        let is_low = |limit: ForgeRateLimit| limit.is_low() && self.services().now() < Some(limit.reset_at);
        if self.rate_limit().is_some_and(is_low) {
            return Ok(BTreeSet::new());
        }
        let mut recent = self.runs("in_progress", PAGE_SIZE).await?;
        let mut completed = self.runs("completed", RECENT_RUNS).await?;
        // An organization's come repository by repository, and the job can have run in any of them.
        completed.sort_by_key(|run| Reverse(run.updated_at));
        recent.append(&mut completed);
        recent.truncate(RECENT_RUNS);
        let mut found = BTreeSet::new();
        for run in &recent {
            let completed = self.run_jobs(run).await?.into_iter().filter(Job::is_completed);
            let runners = completed.filter_map(|job| job.runner_name);
            found.extend(runners.filter(|runner| names.contains(runner)));
            if names.iter().all(|name| found.contains(name)) {
                break;
            }
        }
        Ok(found)
    }

    /// The last jobs that ended at `since` or later, the newest first, at most `limit`.
    pub(in crate::github) async fn finished_jobs(
        &self,
        since: Timestamp,
        limit: usize,
    ) -> Result<Vec<FinishedJob>, Error> {
        let runs = self.runs("completed", PAGE_SIZE).await?;
        // Nothing in a run ends after its last change, so the jobs of an old one cost no request.
        let recent = runs
            .iter()
            .filter(|run| run.updated_at.is_none_or(|updated| updated >= since));
        let mut found = Vec::new();
        for run in recent {
            let jobs = self.run_jobs(run).await?;
            let jobs = jobs.iter().filter_map(|job| job.finished(&run.repository));
            found.extend(jobs.filter(|job| is_since(job, since)));
            if found.len() >= limit {
                break;
            }
        }
        Ok(newest(found, since, limit))
    }

    /// How `job` ended. `None` when it does not say which job of which repository it is.
    pub(in crate::github) async fn job_outcome(&self, job: &JobCorrelation) -> Result<Option<JobOutcome>, Error> {
        let id = job.job_id.as_deref().and_then(|id| id.parse::<i64>().ok());
        let repository = job.repository.as_deref().or(self.credentials.repository());
        let Some((id, repository)) = id.zip(repository.filter(|repository| is_repository(repository))) else {
            return Ok(None);
        };
        let job: Job = self
            .get("job", &format!("/repos/{repository}/actions/jobs/{id}"))
            .await?;
        Ok(Some(job.outcome()))
    }

    /// The runs that can have a job which waits or runs. A run can be `queued` while one of its jobs already runs.
    async fn active_runs(&self) -> Result<Vec<Run>, Error> {
        let (queued, active) = try_join(self.runs("queued", PAGE_SIZE), self.runs("in_progress", PAGE_SIZE)).await?;
        Ok(select(queued, active, MAX_RUNS))
    }

    /// The runs of the scope that have `status`: the `newest` of each repository, at most a page, the last one first.
    pub(super) async fn runs(&self, status: &str, newest: usize) -> Result<Vec<Run>, Error> {
        if let Some(repository) = self.credentials.repository() {
            return self.runs_in(repository, status, newest).await;
        }
        let repositories = self.organization_repositories().await?;
        let reads: Vec<_> = repositories
            .iter()
            .take(MAX_REPOSITORIES)
            .map(|repository| async move {
                match self.runs_in(repository, status, newest).await {
                    // The token may not read this one.
                    Err(Error::NotFound { .. }) => Ok(None),
                    runs => runs.map(Some),
                }
            })
            .collect();
        let read: Vec<_> = stream::iter(reads).buffered(PARALLEL_READS).try_collect().await?;
        // Without this, a token that may read none would look like a queue that is always empty.
        if !read.is_empty() && read.iter().all(Option::is_none) {
            return Err(Error::NotFound {
                forge: ForgeId::GitHub,
                what: format!("/repos/{}/*/actions/runs", self.credentials.owner()),
            });
        }
        Ok(read.into_iter().flatten().flatten().collect())
    }

    async fn runs_in(&self, repository: &str, status: &str, newest: usize) -> Result<Vec<Run>, Error> {
        // One page holds more runs than any caller looks at.
        let path = format!("/repos/{repository}/actions/runs?status={status}&per_page={newest}&page=1");
        let runs = self.get::<RunPage>("runs", &path).await?.workflow_runs;
        Ok(runs.into_iter().map(|run| run.read_from(repository)).collect())
    }

    /// The names of the organization's repositories, the last changed first: those are the ones with jobs.
    async fn organization_repositories(&self) -> Result<Vec<String>, Error> {
        let fetch = async {
            let path = format!("/orgs/{}/repos?sort=pushed&direction=desc", self.credentials.scope());
            match self.repository_names(&path).await {
                // The list needs a permission that the rest does not. The token's own list shows the same repositories.
                Err(Error::NotFound { .. }) => {
                    let affiliation = "owner,collaborator,organization_member";
                    let path = format!("/user/repos?affiliation={affiliation}&sort=pushed&direction=desc");
                    let mut names = self.repository_names(&path).await?;
                    let prefix = format!("{}/", self.credentials.owner());
                    names.retain(|name| name.starts_with(&prefix));
                    Ok(names)
                }
                names => names,
            }
        };
        self.repositories.get(&*self.services().clock, fetch).await
    }

    async fn repository_names(&self, path: &str) -> Result<Vec<String>, Error> {
        let repositories: Vec<RepositoryName> = self.listed("repos", path).await?;
        // They become part of paths, which a hostile server's name must not change.
        let names = repositories.into_iter().map(|repository| repository.full_name);
        Ok(names.filter(|name| is_repository(name)).collect())
    }

    /// Each of `runs` with its jobs.
    async fn jobs_of<'run>(&self, runs: &'run [Run]) -> Result<Vec<(&'run Run, Vec<Job>)>, Error> {
        let reads: Vec<_> = runs
            .iter()
            .map(|run| async move { Ok((run, self.run_jobs(run).await?)) })
            .collect();
        stream::iter(reads).buffered(PARALLEL_READS).try_collect().await
    }

    pub(super) async fn run_jobs(&self, run: &Run) -> Result<Vec<Job>, Error> {
        let mut jobs: Vec<Job> = Vec::new();
        let mut seen = BTreeSet::new();
        for page in 1..=MAX_JOB_PAGES {
            let Run { id, read_from, .. } = run;
            let path = format!("/repos/{read_from}/actions/runs/{id}/jobs?per_page={PAGE_SIZE}&page={page}");
            let batch = self.get::<JobPage>("jobs", &path).await?.jobs;
            let is_last = batch.len() < PAGE_SIZE;
            // The pages move while jobs change, so that a job can be on two of them.
            jobs.extend(batch.into_iter().filter(|job| seen.insert(job.id)));
            if is_last {
                break;
            }
        }
        Ok(jobs)
    }
}

fn forge_job(run: &Run, job: &Job) -> ForgeJob {
    ForgeJob {
        repository: Some(run.repository.clone()),
        correlation: Some(job.correlation(&run.repository)),
        ..ForgeJob::new(job.name.clone())
    }
}

/// Up to `limit` runs, each once, the queued ones first. Half the places are for each kind, and one kind can have what
/// the other leaves: many queued runs of others must not hide the running ones, nor the other way round. The
/// repositories share the places of each kind.
fn select(queued: Vec<Run>, mut active: Vec<Run>, limit: usize) -> Vec<Run> {
    let known: BTreeSet<_> = queued.iter().map(|run| run.id).collect();
    active.retain(|run| !known.contains(&run.id));
    let mut selected = share(queued, (limit / 2).max(limit.saturating_sub(active.len())));
    let left = limit.saturating_sub(selected.len());
    selected.append(&mut share(active, left));
    selected
}

/// At most `limit` of `runs`, in their order. The repositories take turns, so that one with many runs does not hide the
/// others, and what one does not need goes to the rest.
fn share(runs: Vec<Run>, limit: usize) -> Vec<Run> {
    let mut taken: BTreeMap<&str, usize> = BTreeMap::new();
    // Each run by its place within its own repository: all the first ones go before any second one.
    let mut turns = Vec::new();
    for (index, run) in runs.iter().enumerate() {
        let turn = taken.entry(&run.read_from).or_default();
        turns.push((*turn, index));
        *turn += 1;
    }
    turns.sort_unstable();
    let kept: BTreeSet<_> = turns.into_iter().take(limit).map(|(_, index)| index).collect();
    let runs = runs.into_iter().enumerate().filter(|(index, _)| kept.contains(index));
    runs.map(|(_, run)| run).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn runs(read_from: &str, ids: std::ops::Range<i64>) -> Vec<Run> {
        let run = |id| Run {
            id,
            read_from: read_from.to_owned(),
            repository: String::new(),
            git_ref: None,
            sha: None,
            is_fork: None,
            updated_at: None,
        };
        ids.map(run).collect()
    }

    fn selected(queued: Vec<Run>, active: Vec<Run>, limit: usize) -> Vec<i64> {
        select(queued, active, limit).iter().map(|run| run.id).collect()
    }

    // GitHubClientTests, selectRuns
    #[test]
    fn neither_kind_of_run_hides_the_other() {
        for (queued, active, expected) in [
            (0..9, 10..19, vec![0, 1, 10, 11]),
            (0..1, 10..19, vec![0, 10, 11, 12]),
            (0..9, 10..11, vec![0, 1, 2, 10]),
            (0..2, 1..3, vec![0, 1, 2]),
            (0..0, 0..0, vec![]),
        ] {
            assert_eq!(selected(runs("a", queued), runs("a", active), 4), expected);
        }
    }

    #[test]
    fn repositories_take_turns_for_the_places() {
        let queued = runs("a", 1..6).into_iter().chain(runs("b", 6..7)).collect();
        let active = runs("c", 11..16).into_iter().chain(runs("d", 16..17)).collect();
        assert_eq!(selected(queued, active, 8), [1, 2, 3, 6, 11, 12, 13, 16]);
    }
}
