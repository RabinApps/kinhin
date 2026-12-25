//! What the engine asks of Gitea and Forgejo. Ported from `GiteaForge.swift`.

use std::collections::BTreeSet;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

use async_trait::async_trait;
use kinhin_domain::{
    AccountName, FinishedJob, FinishedJobsForge, Forge, ForgeCredentials, ForgeError, ForgeExitSemantics, ForgeId,
    ForgeJob, ForgeRegistration, ForgeRunner, InstanceId, JobCorrelation, JobOutcome, JobResult, PipelineDetail,
    PipelineGranularity, PipelineJob, PipelineStepState, Secret, Timestamp,
};

use super::busy::{ActivityCache, BusyWatch};
use super::models::{CompletedJob, GiteaRunner, GiteaTask, ListedJob};
use super::server_support::{OneJobSupport, is_forgejo, limits_runners_to_one_job};
use super::{GiteaClient, GiteaServer};
use crate::Error;
use crate::cache::Absence;

/// How the fleet uses one account.
#[derive(Clone, Debug)]
pub struct GiteaSettings {
    /// The account's name in the fleet.
    pub account: AccountName,
    /// The labels jobs are matched against.
    pub labels: Vec<String>,
    /// Every label some pool registers runners with. A waiting job that asks for another one is not the fleet's.
    pub pool_labels: Vec<String>,
    /// How many jobs to report as waiting when a server that has no real queue reports none.
    pub demand_floor: usize,
}

/// One account on Gitea or Forgejo.
#[derive(Clone)]
pub struct GiteaForge {
    settings: GiteaSettings,
    /// The same for the copies [`Forge::relabeled`] makes.
    shared: Arc<Shared>,
}

struct Shared {
    client: GiteaClient,
    /// Good for a long time, so one is enough for all runners.
    registration_token: Secret<String>,
    /// The runner list, which Gitea has from 1.24 and Forgejo from 15.
    runner_list: Absence,
    activity: ActivityCache,
    busy: BusyWatch,
    one_job: OneJobSupport,
    /// The account is one for Gitea, but the server is Forgejo.
    is_forgejo_as_gitea: AtomicBool,
}

impl GiteaForge {
    /// Gets a registration token, which also shows that the account's token has the permissions it needs, and reads the
    /// server's release.
    ///
    /// # Errors
    /// [`Error`] when the server gives no token. A release that cannot be read is no error.
    pub async fn connect(client: GiteaClient, settings: GiteaSettings) -> Result<Self, Error> {
        let registration_token = client.fetch_registration_token().await?;
        let shared = Shared {
            client,
            registration_token,
            runner_list: Absence::default(),
            activity: ActivityCache::default(),
            busy: BusyWatch::default(),
            one_job: OneJobSupport::default(),
            is_forgejo_as_gitea: AtomicBool::new(false),
        };
        shared.ask_one_job().await;
        let forge = Self {
            settings,
            shared: Arc::new(shared),
        };
        if forge.is_forgejo_as_gitea() {
            let text = forge.forgejo_as_gitea().to_string();
            forge.client().services().log.warn(&forge.name(), &text);
        }
        Ok(forge)
    }

    fn client(&self) -> &GiteaClient {
        &self.shared.client
    }

    fn is_forgejo_as_gitea(&self) -> bool {
        self.shared.is_forgejo_as_gitea.load(Ordering::Relaxed)
    }

    fn forgejo_as_gitea(&self) -> Error {
        Error::ForgejoAsGitea(self.settings.account.clone())
    }

    /// The labels the runners have.
    fn served_labels(&self) -> &[String] {
        let GiteaSettings {
            labels, pool_labels, ..
        } = &self.settings;
        if pool_labels.is_empty() { labels } else { pool_labels }
    }

    /// The labels the queue is asked about.
    fn demand_labels(&self) -> Vec<String> {
        let mut labels = self.settings.labels.clone();
        for label in &self.settings.pool_labels {
            if !labels.contains(label) {
                labels.push(label.clone());
            }
        }
        labels
    }

    /// What the runners have now, from the best list the server has, and whether that is the one of jobs. It names the
    /// runner of each, which the list of tasks does not do on a Gitea from 1.23 or on any Forgejo.
    async fn running(&self) -> Result<(Vec<GiteaTask>, bool), Error> {
        let client = self.client();
        if let Some(running) = self.shared.busy.jobs_in_progress(client).await? {
            let scope = client.credentials().repository();
            let jobs = running.jobs.into_iter().map(|job| job.into_task(scope));
            return Ok((jobs.collect(), true));
        }
        Ok((client.running_tasks().await?, false))
    }

    /// The name of a job when the server gives none.
    fn task_name(&self) -> String {
        format!("{}-task", self.name())
    }

    fn forge_job(&self, task: GiteaTask) -> ForgeJob {
        ForgeJob {
            correlation: task.correlation(),
            repository: task.repository,
            ..ForgeJob::new(task.name.unwrap_or_else(|| self.task_name()))
        }
    }
}

impl Shared {
    /// Reads the release. One that cannot be read leaves nothing known.
    async fn ask_one_job(&self) {
        let supported = self.read_release().await;
        self.one_job.record(supported, self.client.services().clock.elapsed());
    }

    /// Whether the server holds a runner to one job; `None` when its release cannot be read.
    async fn read_release(&self) -> Option<bool> {
        let server = self.client.credentials().server;
        match self.client.server_version().await {
            Ok(version) => {
                let is_mistaken = server == GiteaServer::Gitea && is_forgejo(&version);
                self.is_forgejo_as_gitea.store(is_mistaken, Ordering::Relaxed);
                limits_runners_to_one_job(&version, server)
            }
            Err(error) => {
                self.client.note(&format!("could not read the server version: {error}"));
                None
            }
        }
    }

    /// The runner list; `None` when the server has none.
    async fn listed_runners(&self) -> Result<Option<Vec<GiteaRunner>>, Error> {
        let services = self.client.services();
        if self.runner_list.is_known(services.clock.elapsed()) {
            return Ok(None);
        }
        match self.client.list_runners().await {
            Err(Error::NotFound { .. }) => {
                self.runner_list.record(services.clock.elapsed());
                let text = "this server has no runner list (Gitea < 1.24, Forgejo); watching running tasks instead";
                services
                    .log
                    .info(self.client.credentials().server.forge().as_str(), text);
                Ok(None)
            }
            answer => answer.map(Some),
        }
    }
}

#[async_trait]
impl Forge for GiteaForge {
    fn id(&self) -> ForgeId {
        self.credentials().forge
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
        ForgeRegistration::SharedLongLived
    }

    fn exit_semantics(&self) -> ForgeExitSemantics {
        ForgeExitSemantics::IdleGrace
    }

    /// Gitea from 1.24 and Forgejo from 15 do. The others never do, and those without a runner list report every runner as
    /// present, so there it changes nothing.
    fn removes_one_job_runners(&self) -> bool {
        true
    }

    fn runners_limited_to_one_job(&self) -> Option<bool> {
        self.shared.one_job.supported()
    }

    fn one_job_depends_on_release(&self) -> bool {
        true
    }

    async fn read_one_job_support(&self) {
        self.shared.ask_one_job().await;
    }

    fn mark_runners_not_limited_to_one_job(&self) {
        let now = self.client().services().clock.elapsed();
        self.shared.one_job.record(Some(false), now);
    }

    fn registration_url(&self) -> String {
        self.credentials().instance.clone().unwrap_or_default()
    }

    async fn mint_registration_token(&self) -> Result<Secret<String>, ForgeError> {
        Ok(self.shared.registration_token.clone())
    }

    /// None on a server without a runner list: the engine then asks for
    /// [`unlisted_runner_activity`](Forge::unlisted_runner_activity).
    async fn runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        let listed = self.shared.listed_runners().await?.unwrap_or_default();
        let busy = self.shared.busy.busy(self.client(), &listed).await;
        let runners = listed.into_iter();
        Ok(runners
            .map(|runner| ForgeRunner::online(runner.id.to_string(), runner.name, busy.contains(&runner.id)))
            .collect())
    }

    /// The count is for the whole scope, because a Forgejo task does not say which runner has it.
    async fn unlisted_runner_activity(&self, fresh: bool) -> Result<Option<usize>, ForgeError> {
        let Shared {
            client,
            runner_list,
            activity,
            ..
        } = &*self.shared;
        let now = client.services().clock.elapsed();
        if !runner_list.is_known(now) {
            return Ok(None);
        }
        if let Some(count) = activity.get(now).filter(|_| !fresh) {
            return Ok(Some(count));
        }
        let count = client.active_task_count().await?;
        activity.store(count, client.services().clock.elapsed());
        Ok(Some(count))
    }

    async fn runners_reported_finished(&self, names: &[String]) -> BTreeSet<String> {
        if names.is_empty() {
            return BTreeSet::new();
        }
        let finished = self.client().finished_runner_names(names).await;
        finished.unwrap_or_else(|error| {
            self.client()
                .note(&format!("could not read the finished tasks: {error}"));
            BTreeSet::new()
        })
    }

    async fn delete_runner(&self, id: &str) -> Result<(), ForgeError> {
        let id = self.id().numeric_runner_id(id)?;
        Ok(self.client().delete_runner(id).await?)
    }

    async fn queued_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        let client = self.client();
        if self.shared.one_job.needs_recheck(client.services().clock.elapsed()) {
            let supported = self.shared.read_release().await;
            let now = client.services().clock.elapsed();
            self.shared.one_job.recheck(supported, now);
        }
        // Servers without a queue fail here, each in its own way. An empty queue may also be one that was not filled in.
        let queue = client.queued_jobs(&self.demand_labels(), self.served_labels()).await;
        let has_no_queue = matches!(queue, Err(Error::NotFound { .. }));
        // When none of the listed jobs is for these runners, that is the answer: the tasks do not say what they ask for.
        if let Ok(Some(queued)) = queue {
            return Ok(queued);
        }
        let tasks = client.queued_tasks().await?;
        if tasks.is_empty() {
            // Forgejo lists no waiting tasks, so this says nothing. With a floor the runners are there all the same.
            if has_no_queue && self.is_forgejo_as_gitea() && self.settings.demand_floor == 0 {
                return Err(self.forgejo_as_gitea().into());
            }
            return Ok(vec![ForgeJob::new(self.task_name()); self.settings.demand_floor]);
        }
        let jobs = tasks.into_iter().map(|mut task| ForgeJob {
            git_ref: task.git_ref.take(),
            sha: task.sha.take(),
            ..self.forge_job(task)
        });
        Ok(jobs.collect())
    }

    async fn running_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        let (tasks, are_jobs) = self.running().await?;
        let jobs: Vec<_> = tasks
            .into_iter()
            .filter(|task| task.runner_name.is_some())
            .map(|mut task| ForgeJob {
                runner_name: task.runner_name.take(),
                ..self.forge_job(task)
            })
            .collect();
        if are_jobs || !jobs.is_empty() {
            return Ok(jobs);
        }
        // Where tasks do not name their runner, a busy runner still shows that it has some job.
        let listed = self.shared.listed_runners().await?.unwrap_or_default();
        let busy = listed.into_iter().filter(GiteaRunner::is_busy);
        Ok(busy
            .map(|runner| ForgeJob {
                runner_name: Some(runner.name),
                ..ForgeJob::new(self.task_name())
            })
            .collect())
    }

    async fn project_file(&self, repository: &str, git_ref: Option<&str>) -> Result<Option<Vec<u8>>, ForgeError> {
        Ok(self.client().project_file(repository, git_ref).await?)
    }

    /// The one job the runner has, without its steps: Forgejo lists none.
    async fn pipeline_detail(
        &self,
        runner_name: &str,
        _repository: Option<&str>,
    ) -> Result<Option<PipelineDetail>, ForgeError> {
        let (tasks, _) = self.running().await?;
        let task = tasks
            .into_iter()
            .find(|task| task.runner_name.as_deref() == Some(runner_name));
        let Some((task, now)) = task.zip(self.client().services().now()) else {
            return Ok(None);
        };
        let name = task.name.unwrap_or_else(|| self.task_name());
        let id = task.id.map_or_else(|| name.clone(), |id| id.to_string());
        let started_at = task.started_at.map(Into::into);
        let run = task.run_number.map(|number| format!("Run #{number}"));
        let title = task.title.or(run).unwrap_or_else(|| name.clone());
        let job = PipelineJob {
            started_at,
            url: task.url.clone(),
            is_current: true,
            ..PipelineJob::new(id, name, PipelineStepState::Running)
        };
        Ok(Some(PipelineDetail {
            repository: task.repository,
            git_ref: task.git_ref,
            sha: task.sha,
            url: task.url,
            started_at,
            granularity: PipelineGranularity::Job,
            ..PipelineDetail::new(self.id(), title, vec![job], now)
        }))
    }

    async fn job_outcome(&self, job: &JobCorrelation) -> Result<Option<JobOutcome>, ForgeError> {
        let Some(id) = job.job_id.as_deref().and_then(|id| id.parse().ok()) else {
            return Ok(None);
        };
        // Only a job from the list of jobs has an attempt, and its id is not that of its task.
        if job.run_attempt.is_some() {
            let Some(repository) = &job.repository else {
                return Ok(None);
            };
            let job = self.client().job(repository, id).await?;
            return Ok(job.map(ListedJob::outcome));
        }
        let task = self.client().task(id).await?;
        Ok(task.map(|task| {
            if !task.is_finished() {
                return JobOutcome::default();
            }
            JobOutcome {
                result: JobResult::from_gitea(task.status.as_deref()),
                started_at: task.started_at,
                completed_at: task.updated_at,
                ..JobOutcome::default()
            }
        }))
    }

    async fn job_outcome_of_instance(&self, instance: &InstanceId) -> Result<Option<JobOutcome>, ForgeError> {
        let job = self.client().finished_job_of(instance.as_str()).await?;
        Ok(job.as_ref().map(CompletedJob::outcome))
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
impl FinishedJobsForge for GiteaForge {
    async fn finished_jobs(&self, since: Timestamp, limit: usize) -> Result<Option<Vec<FinishedJob>>, ForgeError> {
        if limit == 0 {
            return Ok(Some(Vec::new()));
        }
        Ok(self.client().finished_jobs(since, limit).await?)
    }
}
