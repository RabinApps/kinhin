//! What the engine asks of GitLab. Ported from `GitLabForge.swift`.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{
    AccountName, FinishedJob, FinishedJobsForge, Forge, ForgeCredentials, ForgeError, ForgeExitSemantics, ForgeId,
    ForgeJob, ForgeRateLimit, ForgeRegistration, ForgeRunner, JobCorrelation, JobOutcome, JobResources, PipelineDetail,
    PipelineGranularity, PipelineJob, PipelineLog, PipelineLogScope, PipelineStep, RedactedText, Secret, Timestamp,
    is_size_label,
};

use super::GitLabClient;
use super::client::Status;
use super::memory::{Memory, job_of};
use super::models::{Job, Scope};
use crate::Error;
use crate::log_text::clean_log;

/// How the fleet uses one account.
#[derive(Clone, Debug)]
pub struct GitLabSettings {
    /// The account's name in the fleet.
    pub account: AccountName,
    /// The tags of a runner for which the engine names none.
    pub labels: Vec<String>,
    /// Every label some pool registers runners with. A job whose tags are all among them is the fleet's.
    pub pool_labels: Vec<String>,
}

/// One account on GitLab. Each runner is created with a token of its own, takes one job and then deletes itself.
#[derive(Clone)]
pub struct GitLabForge {
    settings: GitLabSettings,
    /// The same for the copies [`Forge::relabeled`] makes.
    shared: Arc<Shared>,
}

struct Shared {
    client: GitLabClient,
    scope: Scope,
    memory: Memory,
}

impl GitLabForge {
    /// Asks whether the scope is a project or a group, and checks that the server and the token do what the fleet needs.
    ///
    /// # Errors
    /// [`Error::UnsupportedGitLab`] and [`Error::InsufficientGitLabScopes`] when they do not, and [`Error`] when the
    /// server refuses the token or does not know the scope.
    pub async fn connect(client: GitLabClient, settings: GitLabSettings) -> Result<Self, Error> {
        client.check().await?;
        let scope = client.resolve_scope().await?;
        let shared = Shared {
            client,
            scope,
            memory: Memory::default(),
        };
        Ok(Self {
            settings,
            shared: Arc::new(shared),
        })
    }

    fn client(&self) -> &GitLabClient {
        &self.shared.client
    }

    fn elapsed(&self) -> Duration {
        self.client().services().clock.elapsed()
    }

    /// Reads the running jobs of the scope, which also show which runners are busy.
    async fn read_running(&self) -> Result<Vec<Job>, Error> {
        let Shared { client, scope, memory } = &*self.shared;
        let jobs = client.jobs(Status::Running, scope).await?;
        memory.set_running(&jobs, self.elapsed());
        Ok(jobs)
    }

    async fn job_of(&self, runner: &str) -> Result<Option<Job>, Error> {
        if let Some(job) = self.shared.memory.recent_job(runner, self.elapsed()) {
            return Ok(Some(job));
        }
        Ok(job_of(runner, &self.read_running().await?).cloned())
    }

    /// GitLab gives a job to a runner that has all of its tags. Kinhin's runners take no job without tags.
    fn serves(&self, job: &Job) -> bool {
        let GitLabSettings {
            labels, pool_labels, ..
        } = &self.settings;
        let served = if pool_labels.is_empty() { labels } else { pool_labels };
        // A size that the fleet does not serve is still its own job, and its status says why it waits.
        let has_sizes = JobResources::are_served(served);
        let is_served = |tag: &String| {
            served.iter().any(|label| label.to_lowercase() == tag.to_lowercase()) || has_sizes && is_size_label(tag)
        };
        !job.tags.is_empty() && job.tags.iter().all(is_served)
    }

    /// Deletes `runner` when its job is over. Returns whether it is gone.
    async fn retire(&self, runner: &ForgeRunner) -> Result<bool, Error> {
        let Shared { client, memory, .. } = &*self.shared;
        let Ok(id) = runner.id.parse() else {
            return Ok(false);
        };
        if !memory.claims_check(&runner.id, self.elapsed()) || !client.has_finished(id).await? {
            return Ok(false);
        }
        match client.delete_runner(id).await {
            // Gone already, which is what deleting is for.
            Ok(()) | Err(Error::NotFound { .. }) => {}
            Err(error) => return Err(error),
        }
        memory.retire(&runner.id, &runner.name);
        Ok(true)
    }
}

#[async_trait]
impl Forge for GitLabForge {
    fn id(&self) -> ForgeId {
        ForgeId::GitLab
    }

    fn name(&self) -> String {
        self.id().as_str().to_owned()
    }

    fn credentials(&self) -> &ForgeCredentials {
        &self.client().credentials().unified
    }

    fn account(&self) -> AccountName {
        self.settings.account.clone()
    }

    fn labels(&self) -> Vec<String> {
        self.settings.labels.clone()
    }

    fn registration(&self) -> ForgeRegistration {
        ForgeRegistration::PerRunner
    }

    fn exit_semantics(&self) -> ForgeExitSemantics {
        ForgeExitSemantics::Deregisters
    }

    /// The path does not tell a project from a group.
    fn attributes_by_repo(&self) -> bool {
        self.shared.scope.is_group()
    }

    fn covers_many_repositories(&self) -> bool {
        self.shared.scope.is_group()
    }

    fn registration_url(&self) -> String {
        self.client().credentials().instance.clone()
    }

    async fn mint_registration_token(&self) -> Result<Secret<String>, ForgeError> {
        let why = "GitLab has no shared registration token; runners are created per instance";
        let why = RedactedText::new(why, &*self.client().services().redactor);
        Err(ForgeError::registration_failed(&self.account(), why))
    }

    /// The tags are the pool's alone: the account's could hold what the pool is not, such as `macos` for a container.
    async fn registration_tokens(
        &self,
        runner_names: &[String],
        labels: &[String],
    ) -> Result<BTreeMap<String, Secret<String>>, ForgeError> {
        let tags = if labels.is_empty() {
            &self.settings.labels
        } else {
            labels
        };
        let mut tokens = BTreeMap::new();
        for name in runner_names {
            let token = self.client().create_runner(&self.shared.scope, name, tags).await?;
            tokens.insert(name.clone(), token);
        }
        Ok(tokens)
    }

    async fn runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        let runners = self.client().runners(&self.shared.scope).await?;
        let busy = self.shared.memory.busy();
        let runners = runners.into_iter().filter_map(|runner| {
            let online = runner.has_contacted();
            let name = runner.description?;
            let busy = busy.contains(&name);
            Some(ForgeRunner {
                online,
                ..ForgeRunner::online(runner.id.to_string(), name, busy)
            })
        });
        Ok(runners.collect())
    }

    /// The runner list does not say who is busy, so the running jobs are read again too: a runner that has just taken a
    /// job must not pass for an idle one.
    async fn fresh_runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        self.client().forget_runners();
        self.read_running().await?;
        self.runners().await
    }

    async fn runners_reported_finished(&self, names: &[String]) -> BTreeSet<String> {
        self.shared.memory.retired(names)
    }

    /// The token of a `strict` runner is revoked before its job, so it cannot delete itself.
    async fn retire_single_job_runners(&self, runners: &[ForgeRunner]) -> BTreeSet<String> {
        let mut retired = BTreeSet::new();
        for runner in runners.iter().filter(|runner| runner.online) {
            let is_gone = self.shared.memory.is_retired(&runner.id)
                || self.retire(runner).await.unwrap_or_else(|error| {
                    // Tried again at the next check. Until then the runner is there.
                    let text = format!("could not retire runner {}: {error}", runner.name);
                    self.client().services().log.warn(self.settings.account.as_str(), &text);
                    false
                });
            if is_gone {
                retired.insert(runner.id.clone());
            }
        }
        retired
    }

    async fn delete_runner(&self, id: &str) -> Result<(), ForgeError> {
        let id = self.id().numeric_runner_id(id)?;
        Ok(self.client().delete_runner(id).await?)
    }

    async fn queued_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        let jobs = self.client().jobs(Status::Pending, &self.shared.scope).await?;
        let own = jobs.into_iter().filter(|job| self.serves(job));
        let queued = own.map(|mut job| ForgeJob {
            git_ref: job.git_ref.take(),
            sha: job.sha.take(),
            ..job.into()
        });
        Ok(queued.collect())
    }

    async fn running_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        let jobs = self.read_running().await?;
        let own = jobs.into_iter().filter(|job| self.serves(job));
        let running = own.map(|mut job| ForgeJob {
            runner_name: job.runner.take(),
            ..job.into()
        });
        Ok(running.collect())
    }

    fn rate_limit(&self) -> Option<ForgeRateLimit> {
        self.client().rate_limit()
    }

    async fn project_file(&self, repository: &str, git_ref: Option<&str>) -> Result<Option<Vec<u8>>, ForgeError> {
        Ok(self.client().project_file(repository, git_ref).await?)
    }

    /// GitLab has no steps below a job.
    async fn pipeline_detail(
        &self,
        runner_name: &str,
        _repository: Option<&str>,
    ) -> Result<Option<PipelineDetail>, ForgeError> {
        let Some(mine) = self.job_of(runner_name).await? else {
            return Ok(None);
        };
        let pipeline = self.client().pipeline(&mine).await?;
        let Some(((id, pipeline, jobs), now)) = pipeline.zip(self.client().services().now()) else {
            return Ok(None);
        };
        let jobs = jobs.into_iter().map(|job| job.job(&mine)).collect();
        Ok(Some(PipelineDetail {
            state: pipeline.state(),
            started_at: pipeline.started_at(),
            repository: Some(mine.project.path),
            git_ref: pipeline.git_ref.or(mine.git_ref),
            sha: pipeline.sha.or(mine.sha),
            url: pipeline.web_url,
            granularity: PipelineGranularity::Job,
            ..PipelineDetail::new(self.id(), format!("Pipeline #{id}"), jobs, now)
        }))
    }

    async fn job_outcome(&self, job: &JobCorrelation) -> Result<Option<JobOutcome>, ForgeError> {
        let id = job.job_id.as_deref().and_then(|id| id.parse().ok());
        let Some((id, project)) = id.zip(job.repository.as_deref()) else {
            return Ok(None);
        };
        Ok(Some(self.client().job(project, id).await?.outcome()))
    }

    /// The log of the whole job, whatever the step.
    async fn pipeline_log(
        &self,
        job: &PipelineJob,
        _step: Option<&PipelineStep>,
    ) -> Result<Option<PipelineLog>, ForgeError> {
        let place = job.log_ref.as_deref().and_then(|place| place.split_once('|'));
        let place = place.and_then(|(project, job)| Some((project.parse().ok()?, job.parse().ok()?)));
        let Some(((project, job), now)) = place.zip(self.client().services().now()) else {
            return Ok(None);
        };
        let (text, truncated) = clean_log(&self.client().trace(project, job).await?);
        Ok(Some(PipelineLog {
            text,
            scope: PipelineLogScope::Job,
            truncated,
            fetched_at: now.into(),
        }))
    }

    fn relabeled(&self, _fleet_labels: &[String], served_labels: &[String]) -> Option<Arc<dyn Forge>> {
        let mut forge = self.clone();
        forge.settings.pool_labels = served_labels.to_vec();
        Some(Arc::new(forge))
    }

    fn history(&self) -> Option<&dyn FinishedJobsForge> {
        Some(self)
    }
}

#[async_trait]
impl FinishedJobsForge for GitLabForge {
    async fn finished_jobs(&self, since: Timestamp, limit: usize) -> Result<Option<Vec<FinishedJob>>, ForgeError> {
        if limit == 0 {
            return Ok(Some(Vec::new()));
        }
        Ok(Some(
            self.client().finished_jobs(&self.shared.scope, since, limit).await?,
        ))
    }
}
