//! What the engine asks of Buildkite. Ported from `BuildkiteForge.swift`.

use std::collections::BTreeSet;

use async_trait::async_trait;
use kinhin_bootstrap::buildkite_tags;
use kinhin_domain::{
    AccountName, FinishedJob, FinishedJobsForge, Forge, ForgeCredentials, ForgeError, ForgeExitSemantics, ForgeId,
    ForgeJob, ForgeRegistration, ForgeRunner, JobAcquisition, JobAcquisitionForge, JobCorrelation, JobOutcome,
    PipelineDetail, PipelineJob, PipelineLog, PipelineLogScope, PipelineStep, Secret, Timestamp, is_size_label,
};

use super::claims::JobClaims;
use super::models::{Build, BuildJob, Cluster, Job};
use super::rules::{queue_of, satisfies};
use super::{BuildkiteClient, EngineProcess};
use crate::Error;
use crate::history::newest;
use crate::log_text::clean_log;

/// The queue without a name in a cluster that does not say which one it is.
const DEFAULT_QUEUE: &str = "default";

/// How the fleet uses one account.
#[derive(Clone, Debug)]
pub struct BuildkiteSettings {
    /// The account's name in the fleet.
    pub account: AccountName,
    /// The tags of its agents, `key=value`. A job whose rules they satisfy is the fleet's.
    pub labels: Vec<String>,
    /// `job_resources:` is on: a job can ask for the size of its instance with `kinhin-cpu=8`.
    pub serves_sizes: bool,
    /// The process that uses the account.
    pub engine: EngineProcess,
}

/// One account on Buildkite: a cluster of an organization. All its agents register with one token, which this process
/// made for itself. An agent disconnects after its one job, and is then no longer listed.
pub struct BuildkiteForge {
    client: BuildkiteClient,
    account: AccountName,
    labels: Vec<String>,
    serves_sizes: bool,
    /// The id of the cluster.
    cluster: String,
    /// The queue of jobs and agents that name none.
    default_queue: String,
    agent_token: Secret<String>,
    claims: JobClaims,
}

impl BuildkiteForge {
    /// The labels of an account that names none.
    #[must_use]
    pub fn default_labels() -> Vec<String> {
        vec!["queue=kinhin".to_owned()]
    }

    /// Checks the token and finds the cluster and the queue. Then it makes a token for the agents, after revoking those
    /// that processes of this account on this machine left behind. The agents which registered with them stay connected.
    ///
    /// # Errors
    /// [`Error::InsufficientBuildkiteScopes`], [`Error::UnknownBuildkiteCluster`] and [`Error::UnknownBuildkiteQueue`],
    /// and [`Error`] when Buildkite refuses the token or a request.
    pub async fn connect(client: BuildkiteClient, settings: BuildkiteSettings) -> Result<Self, Error> {
        let BuildkiteSettings {
            account,
            labels,
            serves_sizes,
            engine,
        } = settings;
        client.check_scopes().await?;
        let cluster = client.resolve_cluster().await?;
        let queues = client.queues(&cluster).await?;
        let default = queues
            .iter()
            .find(|queue| Some(&queue.id) == cluster.default_queue_id.as_ref());
        let default_queue = default.map_or_else(|| DEFAULT_QUEUE.to_owned(), |queue| queue.key.clone());
        let queue = queue_of(&labels, &default_queue);
        // In a queue that is not there the agents would wait for ever, and so would the jobs.
        if !queues.iter().any(|known| known.key == queue) {
            return Err(Error::UnknownBuildkiteQueue {
                cluster: cluster.name,
                queue: queue.to_owned(),
                available: queues.into_iter().map(|queue| queue.key).collect(),
            });
        }
        revoke_leftovers(&client, &cluster, &account, &engine).await?;
        let agent_token = client
            .create_agent_token(&cluster, &engine.description(&account))
            .await?;
        let claims = JobClaims::new(client.stacks(&agent_token)?, &account, &engine.host);
        Ok(Self {
            client,
            account,
            labels,
            serves_sizes,
            cluster: cluster.id,
            default_queue,
            agent_token,
            claims,
        })
    }

    /// The jobs of the fleet that are not over.
    async fn jobs(&self) -> Result<impl Iterator<Item = BuildJob>, Error> {
        let is_ours = |job: &BuildJob| {
            let rules = job.rules_in(&self.cluster);
            rules.is_some_and(|rules| {
                // The size is for the agent of its own instance to satisfy.
                let is_size = |rule: &&String| self.serves_sizes && is_size_label(rule);
                let rules: Vec<_> = rules.iter().filter(|rule| !is_size(rule)).cloned().collect();
                satisfies(&self.labels, &rules, &self.default_queue)
            })
        };
        let jobs = self.client.builds().await?.into_iter().flat_map(Build::into_jobs);
        Ok(jobs.filter(is_ours))
    }

    /// The job `id` when it is not over. A pool can take jobs that the account's own labels do not.
    async fn job(&self, id: &str) -> Result<Option<BuildJob>, Error> {
        let mut jobs = self.client.builds().await?.into_iter().flat_map(Build::into_jobs);
        Ok(jobs.find(|job| job.id() == id))
    }
}

/// Revokes the tokens that no process uses any more. One that stays is tried again by the next engine.
async fn revoke_leftovers(
    client: &BuildkiteClient,
    cluster: &Cluster,
    account: &AccountName,
    engine: &EngineProcess,
) -> Result<(), Error> {
    for token in client.agent_tokens(cluster).await? {
        let description = token.description.as_deref().unwrap_or_default();
        if let Some(pid) = engine.left_by(description, account)
            && let Err(error) = client.delete_agent_token(cluster, &token).await
        {
            let text = format!("revoking the agent token left by process {pid} failed: {error}");
            client.services().log.warn(ForgeId::Buildkite.as_str(), &text);
        }
    }
    Ok(())
}

#[async_trait]
impl Forge for BuildkiteForge {
    fn id(&self) -> ForgeId {
        ForgeId::Buildkite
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

    /// The pipelines of a whole organization can use one cluster.
    fn attributes_by_repo(&self) -> bool {
        true
    }

    /// The agent knows it by itself.
    fn registration_url(&self) -> String {
        "https://agent.buildkite.com/v3".to_owned()
    }

    async fn mint_registration_token(&self) -> Result<Secret<String>, ForgeError> {
        Ok(self.agent_token.clone())
    }

    async fn runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        let agents = self.client.agents().await?;
        Ok(agents.into_iter().map(Into::into).collect())
    }

    async fn fresh_runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        self.client.forget_agents();
        self.runners().await
    }

    /// A short job can start and end between two reads of the agents.
    async fn runners_reported_finished(&self, names: &[String]) -> BTreeSet<String> {
        self.claims.finished(names).await
    }

    async fn delete_runner(&self, id: &str) -> Result<(), ForgeError> {
        Ok(self.client.stop_agent(id).await?)
    }

    async fn queued_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        let held = self.claims.held();
        // Until its runner has it, a job that is held still waits. The instance for it would look like one too many.
        let waits = |job: &BuildJob| job.is_queued() || job.is_reserved() && held.contains(job.id());
        let queued = self.jobs().await?.filter(waits);
        Ok(queued.map(Into::into).collect())
    }

    async fn running_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        let running = self.jobs().await?.filter(BuildJob::is_running);
        Ok(running.map(Into::into).collect())
    }

    /// The API has no steps below a job.
    async fn pipeline_detail(
        &self,
        runner_name: &str,
        _repository: Option<&str>,
    ) -> Result<Option<PipelineDetail>, ForgeError> {
        let builds = self.client.builds().await?;
        let build = builds.into_iter().find(|build| build.is_on(runner_name));
        let found = build.zip(self.client.services().now());
        Ok(found.map(|(build, now)| build.detail(runner_name, now)))
    }

    async fn job_outcome(&self, job: &JobCorrelation) -> Result<Option<JobOutcome>, ForgeError> {
        let number = job.run_id.as_deref().and_then(|number| number.parse().ok());
        let Some(((id, pipeline), number)) = job.job_id.as_deref().zip(job.repository.as_deref()).zip(number) else {
            return Ok(None);
        };
        let build = self.client.build(pipeline, number).await?;
        Ok(build.job(id).map(Job::outcome))
    }

    /// The log of the whole job, whatever the step.
    async fn pipeline_log(
        &self,
        job: &PipelineJob,
        _step: Option<&PipelineStep>,
    ) -> Result<Option<PipelineLog>, ForgeError> {
        let place = job.log_ref.as_deref().and_then(|place| {
            let (pipeline, rest) = place.split_once('|')?;
            let (build, job) = rest.split_once('|')?;
            Some((pipeline, build.parse().ok()?, job))
        });
        let Some(((pipeline, build, job), now)) = place.zip(self.client.services().now()) else {
            return Ok(None);
        };
        let (text, truncated) = clean_log(&self.client.job_log(pipeline, build, job).await?);
        Ok(Some(PipelineLog {
            text,
            scope: PipelineLogScope::Job,
            truncated,
            fetched_at: now.into(),
        }))
    }

    fn job_acquisition(&self) -> Option<&dyn JobAcquisitionForge> {
        Some(self)
    }

    fn history(&self) -> Option<&dyn FinishedJobsForge> {
        Some(self)
    }
}

/// A `strict` runner starts with a token for one job. The token of the cluster could register more agents, which take any
/// job. See <https://buildkite.com/docs/agent/self-hosted/job-acquisition-tokens>.
#[async_trait]
impl JobAcquisitionForge for BuildkiteForge {
    async fn acquire_job(
        &self,
        runner_name: &str,
        labels: Option<&[String]>,
    ) -> Result<Option<JobAcquisition>, ForgeError> {
        let tags = buildkite_tags(&self.labels, labels.unwrap_or_default());
        let queue = queue_of(&tags, &self.default_queue);
        let has_size = |tags: &[String]| tags.iter().any(|tag| is_size_label(tag));
        // An instance that was made for the size of one job is left to a job that asks for it.
        let can_take =
            |rules: &[String]| satisfies(&tags, rules, &self.default_queue) && (!has_size(&tags) || has_size(rules));
        Ok(self.claims.acquire(runner_name, queue, can_take).await?)
    }

    async fn job_correlation(&self, job_id: &str) -> Result<Option<JobCorrelation>, ForgeError> {
        let mut job = self.job(job_id).await?;
        if job.is_none() {
            // The builds that are remembered can be older than the job.
            self.client.forget_builds();
            job = self.job(job_id).await?;
        }
        Ok(job.map(BuildJob::into_correlation))
    }
}

#[async_trait]
impl FinishedJobsForge for BuildkiteForge {
    async fn finished_jobs(&self, since: Timestamp, limit: usize) -> Result<Option<Vec<FinishedJob>>, ForgeError> {
        if limit == 0 {
            return Ok(Some(Vec::new()));
        }
        let builds = self.client.passed_builds(since).await?.into_iter();
        let jobs = builds
            .flat_map(Build::into_jobs)
            .filter(|job| job.rules_in(&self.cluster).is_some());
        Ok(Some(newest(jobs.filter_map(BuildJob::into_passed), since, limit)))
    }
}
