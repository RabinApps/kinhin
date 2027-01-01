//! The scope's jobs, on servers that list them: Gitea from 1.25, Forgejo from 11 (only the waiting ones).

use std::collections::BTreeSet;
use std::ops::ControlFlow;

use kinhin_domain::{ForgeId, ForgeJob, JobResources};
use percent_encoding::{AsciiSet, utf8_percent_encode};
use serde::Deserialize;

use super::repositories::checked;
use super::tasks::MAX_PAGES;
use super::{FORGE, GiteaClient, PAGE_SIZE, QUERY_VALUE};
use crate::Error;
use crate::gitea::GiteaServer;
use crate::gitea::models::{CompletedJob, ListedJob, QueuedJob};
use crate::http::pagination;
use crate::json::decode;

/// The labels kinhin's pools add to the ones the user gives them.
const POOL_MARKERS: [&str; 3] = ["kinhin-container", "kinhin-docker", "kinhin-host"];
/// A comma separates the labels in the query.
const LABEL_LIST: &AsciiSet = &QUERY_VALUE.remove(b',');

#[derive(Deserialize)]
struct Jobs<T> {
    jobs: Option<Vec<T>>,
}

#[derive(Deserialize)]
struct QueuedPage {
    total_count: Option<usize>,
    jobs: Option<Vec<QueuedJob>>,
}

#[derive(Deserialize)]
struct RunningPage {
    total_count: i64,
    jobs: Option<Vec<ListedJob>>,
}

/// The jobs that run now.
pub(in crate::gitea) struct InProgress {
    pub(in crate::gitea) jobs: Vec<ListedJob>,
    /// Whether that is all of them: the walk ends after a number of pages.
    pub(in crate::gitea) is_complete: bool,
}

impl GiteaClient {
    /// The jobs no runner has taken yet, from the server's own queue. `None` when it lists nothing at all, and an error
    /// when the server has no queue: the caller then asks for the waiting tasks.
    ///
    /// `asked` are the labels Forgejo is asked about: it returns only jobs whose `runs-on` fits inside them. Gitea returns
    /// every job, also those for other runners. Of these only the ones that a runner with the labels `served` can take are
    /// in the answer.
    pub(in crate::gitea) async fn queued_jobs(
        &self,
        asked: &[String],
        served: &[String],
    ) -> Result<Option<Vec<ForgeJob>>, Error> {
        let jobs = match self.credentials.server {
            GiteaServer::Gitea => self.gitea_queue(served).await?,
            GiteaServer::Forgejo => Some(self.forgejo_queue(asked).await?).filter(|jobs| !jobs.is_empty()),
        };
        let repository = self.credentials.repository();
        let named = |jobs: Vec<QueuedJob>| jobs.into_iter().map(|job| job.into_forge_job(repository)).collect();
        Ok(jobs.map(named))
    }

    /// Waiting jobs have the status `queued` here; `waiting` matches none. Reads on until it has a page of jobs that fit,
    /// so that those for other runners do not hide them.
    async fn gitea_queue(&self, served: &[String]) -> Result<Option<Vec<QueuedJob>>, Error> {
        let path = format!("{}/jobs", self.actions);
        let has_sizes = JobResources::are_served(served);
        let served: BTreeSet<_> = served.iter().map(|label| name_of(label)).collect();
        let (mut fitting, mut seen, mut read) = (Vec::new(), BTreeSet::new(), 0);
        for page in pagination::PAGES {
            let query = format!("status=queued&page={page}&limit={PAGE_SIZE}");
            let body = match self.get(&path, Some(&query)).await {
                Ok(body) => body,
                // What was read is still true.
                Err(_) if read > 0 => break,
                Err(error) => return Err(error),
            };
            let answer: QueuedPage = decode(FORGE, "jobs", &body)?;
            let jobs = answer.jobs.unwrap_or_default();
            let count = jobs.len();
            read += count;
            // Pages shift when a job starts, so one can be on two of them.
            let new = jobs.into_iter().filter(|job| job.id.is_none_or(|id| seen.insert(id)));
            fitting.extend(new.filter(|job| job.fits(&served, has_sizes)));
            let is_last = answer.total_count.map_or(count < PAGE_SIZE, |total| total <= read);
            if is_last || count == 0 || fitting.len() >= PAGE_SIZE {
                break;
            }
        }
        Ok((read > 0).then_some(fitting))
    }

    async fn forgejo_queue(&self, labels: &[String]) -> Result<Vec<QueuedJob>, Error> {
        let labels = runner_labels(labels);
        let query = format!("labels={}", utf8_percent_encode(&labels, LABEL_LIST));
        let body = self
            .get(&format!("{}/runners/jobs", self.actions), Some(&query))
            .await?;
        // `null` when nothing waits.
        let jobs: Option<Vec<QueuedJob>> = decode(ForgeId::Forgejo, "runner jobs", &body)?;
        let mut jobs = jobs.unwrap_or_default();
        jobs.retain(QueuedJob::is_waiting);
        Ok(jobs)
    }

    /// The jobs that a runner has now, each with its runner.
    pub(in crate::gitea) async fn jobs_in_progress(&self) -> Result<InProgress, Error> {
        let path = format!("{}/jobs", self.actions);
        let mut found = InProgress {
            jobs: Vec::new(),
            is_complete: false,
        };
        let mut seen = BTreeSet::new();
        let mut read = 0;
        for page in pagination::PAGES {
            let query = format!("status=in_progress&page={page}&limit={PAGE_SIZE}");
            let answer: RunningPage = decode(FORGE, "jobs", &self.get(&path, Some(&query)).await?)?;
            let jobs = answer.jobs.unwrap_or_default();
            let count = jobs.len();
            read += count;
            // Pages shift when a job ends, so one can be on two of them.
            let running = jobs.into_iter().filter(ListedJob::is_running);
            found
                .jobs
                .extend(running.filter(|job| job.id.is_none_or(|id| seen.insert(id))));
            found.is_complete = usize::try_from(answer.total_count).unwrap_or_default() <= read;
            if found.is_complete || count == 0 {
                break;
            }
        }
        Ok(found)
    }

    /// The job `id` of `repository`. `None` when there is none.
    pub(in crate::gitea) async fn job(&self, repository: &str, id: i64) -> Result<Option<ListedJob>, Error> {
        let path = format!("/api/v1/repos/{}/actions/jobs/{id}", checked(repository)?);
        match self.get(&path, None).await {
            Ok(body) => decode(FORGE, "job", &body).map(Some),
            Err(Error::NotFound { .. }) => Ok(None),
            Err(error) => Err(error),
        }
    }

    /// The ones of `names` whose runner finished a job. A runner that takes one job can come and go between two reads of
    /// the runner list, and this is the evidence that it ran. Only Gitea 1.25 is known to name the runner of a finished
    /// job; elsewhere nothing is found.
    pub(in crate::gitea) async fn finished_runner_names(&self, names: &[String]) -> Result<BTreeSet<String>, Error> {
        let mut found = BTreeSet::new();
        self.walk_completed_jobs(|job| {
            found.extend(job.runner_name.filter(|runner| names.contains(runner)));
            ControlFlow::Continue(())
        })
        .await?;
        Ok(found)
    }

    /// The last finished job of the instance `vm`. Its runner has the name of the instance, or `<vm>-r<n>` when it has
    /// several.
    pub(in crate::gitea) async fn finished_job_of(&self, vm: &str) -> Result<Option<CompletedJob>, Error> {
        let several = format!("{vm}-r");
        let mut found = None;
        self.walk_completed_jobs(|job| {
            let runner = job.runner_name.as_deref().unwrap_or_default();
            if runner == vm || runner.starts_with(&several) {
                found = Some(job);
                ControlFlow::Break(())
            } else {
                ControlFlow::Continue(())
            }
        })
        .await?;
        Ok(found)
    }

    /// Hands `visit` the finished jobs, newest first, until it breaks off or enough pages are read.
    async fn walk_completed_jobs(
        &self,
        mut visit: impl FnMut(CompletedJob) -> ControlFlow<()> + Send,
    ) -> Result<(), Error> {
        let path = format!("{}/jobs", self.actions);
        for page in 1..=MAX_PAGES {
            let query = format!("status=completed&page={page}&limit={PAGE_SIZE}");
            let body = self.get(&path, Some(&query)).await?;
            let answer: Jobs<CompletedJob> = decode(FORGE, "completed jobs", &body)?;
            let jobs = answer.jobs.unwrap_or_default();
            let is_last = jobs.len() < PAGE_SIZE;
            let mut completed = jobs.into_iter().filter(CompletedJob::is_completed);
            if completed.try_for_each(&mut visit).is_break() || is_last {
                break;
            }
        }
        Ok(())
    }
}

/// What the server compares with `runs-on`: the label without Gitea's `:host` or `:docker://…`.
fn name_of(label: &str) -> &str {
    label.split(':').find(|part| !part.is_empty()).unwrap_or(label)
}

/// What the fleet's runners answer to, as the server compares it with `runs-on`: the labels without Gitea's `:host` or
/// `:docker://…`, and the markers of kinhin's pools.
fn runner_labels(labels: &[String]) -> String {
    let labels = labels.iter().map(String::as_str).chain(POOL_MARKERS);
    let mut names: Vec<&str> = Vec::new();
    for label in labels {
        let name = name_of(label);
        if !name.is_empty() && !names.contains(&name) {
            names.push(name);
        }
    }
    names.join(",")
}

#[cfg(test)]
mod tests {
    use super::*;

    // ForgeTests.testRunnerLabelQueryStripsSchemesAndAddsPoolMarkers
    #[test]
    fn labels_lose_their_scheme_and_gain_the_pool_markers() {
        let labels = ["macos:host", "ubuntu:docker://node:20", "", "macos:host", ":arm64"].map(str::to_owned);
        assert_eq!(
            runner_labels(&labels),
            "macos,ubuntu,arm64,kinhin-container,kinhin-docker,kinhin-host"
        );
    }
}
