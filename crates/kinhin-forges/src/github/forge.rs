//! What the engine asks of GitHub. Ported from `GitHubForge.swift`.

use std::collections::BTreeSet;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_domain::{
    AccountName, FinishedJob, FinishedJobsForge, Forge, ForgeCredentials, ForgeError, ForgeExitSemantics, ForgeId,
    ForgeJob, ForgeRateLimit, ForgeRegistration, ForgeRunner, JobCorrelation, JobOutcome, PipelineDetail, PipelineJob,
    PipelineLog, PipelineLogScope, PipelineStep, QueueActionsForge, RedactedText, RegistrationToken, Secret, Timestamp,
};

use super::GitHubClient;
use super::client::QueueAction;
use super::demand::Demand;
use super::verify::{cannot_register, cannot_see_jobs};
use crate::Error;
use crate::cache::RegistrationCache;
use crate::log_text::{clean_log, lines_of_step};

/// How the fleet uses one account.
#[derive(Clone, Debug)]
pub struct GitHubSettings {
    /// The account's name in the fleet.
    pub account: AccountName,
    /// The fleet's labels. A job that asks for all of them is the fleet's.
    pub labels: Vec<String>,
    /// Every label some pool registers runners with.
    pub served_labels: Vec<String>,
}

/// One account on GitHub, with runners that register themselves, take one job and are then removed by GitHub.
#[derive(Clone)]
pub struct GitHubForge {
    account: AccountName,
    labels: Vec<String>,
    demand: Demand,
    /// The same for the copies [`Forge::relabeled`] makes.
    shared: Arc<Shared>,
}

struct Shared {
    client: GitHubClient,
    registration_token: RegistrationCache,
}

impl GitHubForge {
    /// Takes the token as it is.
    #[must_use]
    pub fn new(client: GitHubClient, settings: GitHubSettings) -> Self {
        Self {
            demand: Demand::new(&settings.labels, &settings.served_labels),
            account: settings.account,
            labels: settings.labels,
            shared: Arc::new(Shared {
                client,
                registration_token: RegistrationCache::default(),
            }),
        }
    }

    /// Checks first that the token can do the two things the fleet needs: get a registration token, and see the jobs.
    ///
    /// # Errors
    /// [`Error::Unverified`], which says what to change.
    pub async fn connect(client: GitHubClient, settings: GitHubSettings) -> Result<Self, Error> {
        let forge = Self::new(client, settings);
        let credentials = forge.client().credentials();
        if let Err(error) = forge.registration_token().await {
            let message = cannot_register(credentials, &forge.account, &error);
            return Err(forge.unverified(&message, error));
        }
        if let Err(error) = forge.client().running_jobs().await {
            return Err(forge.unverified(&cannot_see_jobs(credentials, &error), error));
        }
        Ok(forge)
    }

    pub(super) fn client(&self) -> &GitHubClient {
        &self.shared.client
    }

    async fn registration_token(&self) -> Result<Secret<String>, Error> {
        let Shared {
            client,
            registration_token,
        } = &*self.shared;
        let now = client.services().now();
        registration_token.token(now, client.fetch_registration_token()).await
    }

    fn unverified(&self, message: &str, error: Error) -> Error {
        Error::Unverified {
            message: RedactedText::new(message, &*self.client().services().redactor),
            source: Box::new(error),
        }
    }

    async fn act_on_queued(&self, action: QueueAction) -> Result<(), ForgeError> {
        let jobs = self.client().queued_jobs(&self.demand).await?;
        let runs = jobs.into_iter().map(|(run, _)| run).collect();
        Ok(self.client().act_on_queued(action, &runs).await?)
    }
}

#[async_trait]
impl Forge for GitHubForge {
    fn id(&self) -> ForgeId {
        ForgeId::GitHub
    }

    fn name(&self) -> String {
        self.id().as_str().to_owned()
    }

    fn credentials(&self) -> &ForgeCredentials {
        &self.client().credentials().unified
    }

    fn account(&self) -> AccountName {
        self.account.clone()
    }

    fn labels(&self) -> Vec<String> {
        self.labels.clone()
    }

    fn registration(&self) -> ForgeRegistration {
        ForgeRegistration::SharedShortLived
    }

    fn exit_semantics(&self) -> ForgeExitSemantics {
        ForgeExitSemantics::Deregisters
    }

    fn registration_url(&self) -> String {
        self.client().credentials().registration_url()
    }

    /// The one the last runner got, while it is good for some minutes more.
    async fn mint_registration_token(&self) -> Result<Secret<String>, ForgeError> {
        Ok(self.registration_token().await?)
    }

    async fn mint_registration_token_expiring(&self) -> Result<RegistrationToken, ForgeError> {
        Ok(self.client().fetch_registration_token().await?)
    }

    async fn runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        Ok(self.client().runners().await?)
    }

    async fn fresh_runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        self.client().forget_runners();
        self.runners().await
    }

    async fn runners_reported_finished(&self, names: &[String]) -> BTreeSet<String> {
        if names.is_empty() {
            return BTreeSet::new();
        }
        let finished = self.client().finished_runner_names(names).await;
        finished.unwrap_or_else(|error| {
            let log = &self.client().services().log;
            log.debug(&self.name(), &format!("could not read the finished jobs: {error}"));
            BTreeSet::new()
        })
    }

    fn finished_lookup_costs_requests(&self) -> bool {
        true
    }

    async fn delete_runner(&self, id: &str) -> Result<(), ForgeError> {
        let id = self.id().numeric_runner_id(id)?;
        Ok(self.client().delete_runner(id).await?)
    }

    async fn queued_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        let jobs = self.client().queued_jobs(&self.demand).await?;
        Ok(jobs.into_iter().map(|(_, job)| job).collect())
    }

    async fn running_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        Ok(self.client().running_jobs().await?)
    }

    fn rate_limit(&self) -> Option<ForgeRateLimit> {
        self.client().rate_limit()
    }

    async fn project_file(&self, repository: &str, git_ref: Option<&str>) -> Result<Option<Vec<u8>>, ForgeError> {
        Ok(self.client().project_file(repository, git_ref).await?)
    }

    async fn pipeline_detail(
        &self,
        runner_name: &str,
        _repository: Option<&str>,
    ) -> Result<Option<PipelineDetail>, ForgeError> {
        Ok(self.client().pipeline_detail(runner_name).await?)
    }

    async fn job_outcome(&self, job: &JobCorrelation) -> Result<Option<JobOutcome>, ForgeError> {
        Ok(self.client().job_outcome(job).await?)
    }

    /// GitHub has a log for a whole job, whose lines have times. Those of a step are found by them.
    async fn pipeline_log(
        &self,
        job: &PipelineJob,
        step: Option<&PipelineStep>,
    ) -> Result<Option<PipelineLog>, ForgeError> {
        let place = job.log_ref.as_deref().and_then(|place| place.rsplit_once('|'));
        let place = place.and_then(|(repository, id)| Some((repository, id.parse().ok()?)));
        let Some(((repository, id), now)) = place.zip(self.client().services().now()) else {
            return Ok(None);
        };
        let Some(log) = self.client().job_log(repository, id).await? else {
            return Ok(None);
        };
        let (log, scope) = match step {
            None => (log, PipelineLogScope::Job),
            Some(step) if job.steps.contains(step) => (lines_of_step(&log, &job.steps, step), PipelineLogScope::Step),
            Some(_) => return Ok(None),
        };
        let (text, truncated) = clean_log(&log);
        Ok(Some(PipelineLog {
            text,
            scope,
            truncated,
            fetched_at: now.into(),
        }))
    }

    fn relabeled(&self, fleet_labels: &[String], served_labels: &[String]) -> Option<Arc<dyn Forge>> {
        Some(Arc::new(Self {
            demand: Demand::new(fleet_labels, served_labels),
            labels: fleet_labels.to_vec(),
            ..self.clone()
        }))
    }

    fn queue_actions(&self) -> Option<&dyn QueueActionsForge> {
        Some(self)
    }

    fn history(&self) -> Option<&dyn FinishedJobsForge> {
        Some(self)
    }
}

#[async_trait]
impl FinishedJobsForge for GitHubForge {
    async fn finished_jobs(&self, since: Timestamp, limit: usize) -> Result<Option<Vec<FinishedJob>>, ForgeError> {
        if limit == 0 {
            return Ok(Some(Vec::new()));
        }
        Ok(Some(self.shared.client.finished_jobs(since, limit).await?))
    }
}

#[async_trait]
impl QueueActionsForge for GitHubForge {
    async fn requeue_queued_jobs(&self) -> Result<(), ForgeError> {
        self.act_on_queued(QueueAction::Requeue).await
    }

    async fn skip_queued_jobs(&self) -> Result<(), ForgeError> {
        self.act_on_queued(QueueAction::Skip).await
    }
}
