//! What the engine asks of Azure DevOps. Ported from `AzureDevOpsForge.swift` and `AzureDevOpsForge+Outcome.swift`.

use std::collections::BTreeSet;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_domain::{
    AccountName, FinishedJobsForge, Forge, ForgeCredentials, ForgeError, ForgeExitSemantics, ForgeId, ForgeJob,
    ForgeRegistration, ForgeRunner, HeldJobsForge, InstanceId, JobCorrelation, JobOutcome, PipelineDetail, PipelineJob,
    PipelineLog, PipelineLogScope, PipelineStep, Secret,
};

use super::advice::{self, PoolAdvice};
use super::demands;
use super::memory::{Memory, is_agent_of};
use super::models::{BuildPlace, JobRequest, Pool};
use super::{AzureDevOpsClient, single_job};
use crate::Error;
use crate::log_text::clean_log;

/// How many finished jobs are looked through for the one whose result is wanted.
const RECENT: usize = 100;

/// How the fleet uses one account.
#[derive(Clone, Debug)]
pub struct AzureDevOpsSettings {
    /// The account's name in the fleet.
    pub account: AccountName,
    /// What its agents say they can do, `name` or `name=value`. A job that demands all of it is the fleet's.
    pub labels: Vec<String>,
    /// The warnings this process has given.
    pub advice: Arc<PoolAdvice>,
}

/// One account on Azure DevOps: an agent pool of an organization.
///
/// Azure has no token only for registering, so an agent registers with the account's own. It takes one job and
/// disconnects, but does not remove itself: for that it would have to keep the token while the job runs. So
/// [`runners`](Forge::runners) takes one that has disconnected for gone, and deletes its record.
pub struct AzureDevOpsForge {
    pub(super) client: AzureDevOpsClient,
    account: AccountName,
    labels: Vec<String>,
    pub(super) pool: Pool,
    pub(super) memory: Memory,
}

impl AzureDevOpsForge {
    /// Finds the pool, and warns when no job would ever wait in it.
    ///
    /// # Errors
    /// [`Error::UnknownAzurePool`] and [`Error::UnmanageableAzurePool`], and [`Error`] when Azure DevOps refuses the
    /// token or a request.
    pub async fn connect(client: AzureDevOpsClient, settings: AzureDevOpsSettings) -> Result<Self, Error> {
        let AzureDevOpsSettings {
            account,
            labels,
            advice,
        } = settings;
        let pool = client.resolve_pool().await?;
        // The account works without the answer.
        let agents = client.capable_agents(pool.id).await.ok();
        if let Some(text) = agents.and_then(|agents| advice::on_pool(&pool.name, &agents, &labels)) {
            let place = format!("{}|{}|{labels:?}", client.credentials().base, pool.id);
            if advice.is_first(place) {
                client.services().log.warn(account.as_str(), &text);
            }
        }
        Ok(Self {
            client,
            account,
            labels,
            pool,
            memory: Memory::default(),
        })
    }

    pub(super) fn is_ours(&self, request: &JobRequest) -> bool {
        demands::include(&request.demands(), &self.labels)
    }

    async fn requests(&self) -> Result<Vec<JobRequest>, Error> {
        self.client.requests(self.pool.id).await
    }

    /// Deletes an agent, after a look at how its last job went. The agent goes either way.
    pub(super) async fn delete_agent(&self, id: i64) -> Result<(), Error> {
        let agents = self.client.agents(self.pool.id).await.unwrap_or_default();
        let agent = agents.iter().find(|agent| agent.id == id);
        if let Some((agent, last)) = agent.and_then(|agent| Some((agent, agent.last_completed_request.as_ref()?))) {
            self.memory.remember(&agent.name, last);
        }
        let deleted = self.client.delete_agent(&self.pool, id).await;
        self.client.forget_agents();
        deleted
    }
}

#[async_trait]
impl Forge for AzureDevOpsForge {
    fn id(&self) -> ForgeId {
        ForgeId::AzureDevOps
    }

    fn name(&self) -> String {
        self.id().as_str().to_owned()
    }

    fn credentials(&self) -> &ForgeCredentials {
        &self.client.credentials().unified
    }

    fn account(&self) -> AccountName {
        self.account.clone()
    }

    fn labels(&self) -> Vec<String> {
        self.labels.clone()
    }

    fn registration(&self) -> ForgeRegistration {
        ForgeRegistration::SharedLongLived
    }

    fn exit_semantics(&self) -> ForgeExitSemantics {
        ForgeExitSemantics::Deregisters
    }

    /// The pipelines of every project in the organization can use one pool.
    fn attributes_by_repo(&self) -> bool {
        true
    }

    /// Azure reserves a job for an agent before the list of agents shows it. For that moment the job is no demand and the
    /// agent looks idle, but Azure does not delete it.
    fn refuses_to_remove_busy_runners(&self) -> bool {
        true
    }

    fn registration_url(&self) -> String {
        let instance = self.credentials().instance.as_deref().unwrap_or_default();
        instance.trim_end_matches('/').to_owned()
    }

    async fn mint_registration_token(&self) -> Result<Secret<String>, ForgeError> {
        Ok(self.credentials().token.clone())
    }

    async fn runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        let agents = self.client.agents(self.pool.id).await?;
        let services = self.client.services();
        let (agents, ended) = self.memory.observe(agents, services.clock.elapsed());
        for agent in ended {
            if let Err(error) = self.delete_agent(agent.id).await {
                let text = format!("deleting the stale offline agent {} failed: {error}", agent.name);
                services.log.warn(ForgeId::AzureDevOps.as_str(), &text);
            }
        }
        Ok(agents.into_iter().map(Into::into).collect())
    }

    async fn fresh_runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        self.client.forget_agents();
        self.runners().await
    }

    async fn runners_reported_finished(&self, names: &[String]) -> BTreeSet<String> {
        self.memory.retired(names)
    }

    async fn retire_single_job_runners(&self, runners: &[ForgeRunner]) -> BTreeSet<String> {
        single_job::retire(self, runners).await
    }

    async fn delete_runner(&self, id: &str) -> Result<(), ForgeError> {
        let id = self.id().numeric_runner_id(id)?;
        Ok(self.delete_agent(id).await?)
    }

    async fn queued_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        let is_demand = |request: &JobRequest| {
            request.is_queued() && self.is_ours(request) && demands::guest_can_satisfy(&request.demands())
        };
        let queued = self.requests().await?.into_iter().filter(is_demand);
        Ok(queued.map(Into::into).collect())
    }

    async fn running_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        let requests = self.requests().await?.into_iter();
        let running = requests.filter(|request| request.is_running() && self.is_ours(request));
        let running = running.filter_map(|request| {
            let runner_name = Some(request.agent()?.to_owned());
            Some(ForgeJob {
                runner_name,
                ..request.into()
            })
        });
        Ok(running.collect())
    }

    /// Azure does not document how a job leads to its build, so without that there is no detail.
    async fn pipeline_detail(
        &self,
        runner_name: &str,
        _repository: Option<&str>,
    ) -> Result<Option<PipelineDetail>, ForgeError> {
        let requests = self.requests().await?;
        let mut running = requests.iter().filter(|request| request.is_running());
        let mine = running.find(|request| request.agent() == Some(runner_name));
        let Some((mine, place)) = mine.and_then(|mine| Some((mine, mine.place()?))) else {
            return Ok(None);
        };
        let (timeline, build) = self.client.build(&place).await?;
        let jobs = timeline.jobs(mine, &place, runner_name);
        let now = self.client.services().now().filter(|_| !jobs.is_empty());
        Ok(now.map(|now| PipelineDetail {
            repository: mine.pipeline().map(str::to_owned),
            git_ref: build.source_branch.clone(),
            sha: build.source_version.clone(),
            url: build.page(),
            started_at: jobs.iter().filter_map(|job| job.started_at).min(),
            ..PipelineDetail::new(self.id(), build.title(mine.pipeline()), jobs, now)
        }))
    }

    async fn job_outcome(&self, job: &JobCorrelation) -> Result<Option<JobOutcome>, ForgeError> {
        let Some(id) = job.job_id.as_deref().and_then(|id| id.parse().ok()) else {
            return Ok(None);
        };
        if let Some(known) = self.memory.outcome_of_request(id) {
            return Ok(Some(known));
        }
        let recent = self.client.recent_requests(self.pool.id, RECENT).await?;
        let request = recent.iter().find(|request| request.id == id);
        Ok(request.map(JobRequest::outcome))
    }

    /// For a job that started and ended between two polls.
    async fn job_outcome_of_instance(&self, instance: &InstanceId) -> Result<Option<JobOutcome>, ForgeError> {
        if let Some(known) = self.memory.outcome_of_instance(instance.as_str()) {
            return Ok(Some(known));
        }
        let recent = self.client.recent_requests(self.pool.id, RECENT).await?;
        let is_its = |request: &&JobRequest| {
            request
                .agent()
                .is_some_and(|agent| is_agent_of(agent, instance.as_str()))
        };
        let newest = recent.iter().filter(is_its).max_by_key(|request| request.id);
        Ok(newest.map(JobRequest::outcome))
    }

    async fn pipeline_log(
        &self,
        job: &PipelineJob,
        step: Option<&PipelineStep>,
    ) -> Result<Option<PipelineLog>, ForgeError> {
        let (place, scope) = match step {
            Some(step) => (&step.log_ref, PipelineLogScope::Step),
            None => (&job.log_ref, PipelineLogScope::Job),
        };
        let place = place.as_deref().and_then(|place| {
            let (project, rest) = place.split_once('|')?;
            let (build, log) = rest.split_once('|')?;
            let build = build.parse().ok()?;
            Some((BuildPlace { project, build }, log.parse().ok()?))
        });
        let Some(((place, log), now)) = place.zip(self.client.services().now()) else {
            return Ok(None);
        };
        let (text, truncated) = clean_log(&self.client.build_log(&place, log).await?);
        Ok(Some(PipelineLog {
            text,
            scope,
            truncated,
            fetched_at: now.into(),
        }))
    }

    fn history(&self) -> Option<&dyn FinishedJobsForge> {
        Some(self)
    }

    fn held_jobs(&self) -> Option<&dyn HeldJobsForge> {
        Some(self)
    }
}
