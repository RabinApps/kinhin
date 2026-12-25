//! What the engine asks of Bitbucket. Ported from `BitbucketForge.swift`.

use std::collections::BTreeMap;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_core::host::OS;
use kinhin_domain::{
    AccountName, FinishedJobsForge, Forge, ForgeCredentials, ForgeError, ForgeExitSemantics, ForgeId, ForgeJob,
    ForgeRateLimit, ForgeRegistration, ForgeRunner, GuestJobs, GuestJobsForge, JobCorrelation, PipelineDetail,
    PipelineJob, PipelineLog, PipelineLogScope, PipelineStep, RedactedText, Secret,
};

use super::models::{Active, Step};
use super::{BitbucketClient, guest_log, labels};
use crate::Error;
use crate::log_text::clean_log;

/// How the fleet uses one account.
#[derive(Clone, Debug)]
pub struct BitbucketSettings {
    /// The account's name in the fleet.
    pub account: AccountName,
    /// What its runners are called besides the labels of their pool.
    pub labels: Vec<String>,
    /// Every label some pool registers runners with, to tell what a step that asks for one means.
    pub pool_labels: Vec<String>,
}

/// One account on Bitbucket. Each runner is created with credentials of its own. It takes one step after the other and
/// stays registered, so an instance is finished when its runner was busy and is idle again, and its own log tells whether
/// it has worked.
#[derive(Clone)]
pub struct BitbucketForge {
    settings: BitbucketSettings,
    /// The same for the copies [`Forge::relabeled`] makes.
    shared: Arc<Shared>,
}

struct Shared {
    client: BitbucketClient,
    /// The id of the workspace, which a runner needs to start.
    workspace: String,
    /// The id of the one repository.
    repository: Option<String>,
}

impl BitbucketForge {
    /// Checks the token and the scope.
    ///
    /// # Errors
    /// [`Error::UnknownBitbucketScope`] when the token sees no such workspace or repository, and [`Error`] when Bitbucket
    /// refuses the token or a request.
    pub async fn connect(client: BitbucketClient, settings: BitbucketSettings) -> Result<Self, Error> {
        let (workspace, repository) = client.resolve_scope().await?;
        let shared = Shared {
            client,
            workspace,
            repository,
        };
        Ok(Self {
            settings,
            shared: Arc::new(shared),
        })
    }

    pub(super) fn client(&self) -> &BitbucketClient {
        &self.shared.client
    }

    /// Makes a runner and writes down what it starts with, in the form that the registration script takes apart.
    async fn create_runner(&self, name: &str, labels: &[String]) -> Result<(String, Secret<String>), Error> {
        let Shared {
            client,
            workspace,
            repository,
        } = &*self.shared;
        let (uuid, id, secret) = client.create_runner(name, labels).await?;
        let repository = repository.as_deref().unwrap_or_default();
        let bundle = format!("{workspace}|{repository}|{uuid}|{id}|{}", secret.expose());
        Ok((uuid, Secret::new(bundle)))
    }

    /// Deletes what an instance of the same name left behind. It would pass for the runner of the new one.
    async fn remove_stale(&self, names: &[String]) {
        self.client().forget_runners();
        match self.client().runners().await {
            Ok(runners) => {
                let runners = runners.unwrap_or_default().into_iter();
                for runner in runners.filter(|runner| names.contains(&runner.name)) {
                    let task = format!("removing the stale runner {}", runner.name);
                    self.client().discard_runner(&runner.uuid, &task).await;
                }
            }
            Err(error) => self
                .client()
                .warn(&format!("removing stale runner records failed: {error}")),
        }
    }

    /// How many steps for runners like those of the fleet run in the scope.
    async fn count_running(&self) -> Result<usize, Error> {
        let active = self.client().active().await?;
        let running = active.iter().flat_map(Active::running);
        Ok(running.filter(|(_, labels)| labels::are_served(labels)).count())
    }

    /// The steps that `steps` picks and that go to runners like those of the fleet. `named` says what is known of each.
    async fn jobs(
        &self,
        steps: impl Fn(&Active) -> Vec<&(Step, Vec<String>)> + Send,
        named: impl Fn(&Step) -> Option<JobCorrelation> + Send,
    ) -> Result<Vec<ForgeJob>, Error> {
        let BitbucketSettings {
            labels, pool_labels, ..
        } = &self.settings;
        let known = [&**pool_labels, labels].concat();
        let active = self.client().active().await?;
        let jobs = active.iter().flat_map(|pipeline| {
            let served = steps(pipeline)
                .into_iter()
                .filter(|(_, labels)| labels::are_served(labels));
            served.map(|(step, asked)| ForgeJob {
                repository: Some(pipeline.repository.clone()),
                labels: Some(labels::for_routing(asked, &known)),
                correlation: named(step),
                ..ForgeJob::new(step.name.as_ref().unwrap_or(&step.uuid))
            })
        });
        Ok(jobs.collect())
    }
}

#[async_trait]
impl Forge for BitbucketForge {
    fn id(&self) -> ForgeId {
        ForgeId::Bitbucket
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
        ForgeExitSemantics::IdleGrace
    }

    fn registration_url(&self) -> String {
        "https://api.bitbucket.org".to_owned()
    }

    async fn mint_registration_token(&self) -> Result<Secret<String>, ForgeError> {
        let why = "Bitbucket has no shared registration token; runners are created per instance";
        let why = RedactedText::new(why, &*self.client().services().redactor);
        Err(ForgeError::registration_failed(&self.account(), why))
    }

    async fn registration_tokens(
        &self,
        runner_names: &[String],
        labels: &[String],
    ) -> Result<BTreeMap<String, Secret<String>>, ForgeError> {
        let labels = labels::of_runner(&self.settings.labels, labels, OS);
        self.remove_stale(runner_names).await;
        let mut created = Vec::new();
        let mut tokens = BTreeMap::new();
        for name in runner_names {
            match self.create_runner(name, &labels).await {
                Ok((uuid, token)) => {
                    created.push(uuid);
                    tokens.insert(name.clone(), token);
                }
                Err(error) => {
                    // The instance does not start, and nobody else knows these runners.
                    for uuid in created {
                        let task = format!("deleting runner {uuid} of a failed registration");
                        self.client().discard_runner(&uuid, &task).await;
                    }
                    return Err(error.into());
                }
            }
        }
        Ok(tokens)
    }

    /// Bitbucket does not say which runner has a step, so while one runs they all count as busy.
    async fn runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        let runners = self.client().runners().await?.unwrap_or_default();
        if runners.is_empty() {
            return Ok(Vec::new());
        }
        let busy = self.count_running().await.map_or_else(
            |error| {
                // An instance never goes away on a guess.
                let text = format!("could not read running steps; treating runners as busy: {error}");
                self.client().warn(&text);
                true
            },
            |running| running > 0,
        );
        Ok(runners.into_iter().map(|runner| runner.into_runner(busy)).collect())
    }

    async fn fresh_runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        self.client().forget_runners();
        self.client().forget_active();
        self.runners().await
    }

    async fn unlisted_runner_activity(&self, fresh: bool) -> Result<Option<usize>, ForgeError> {
        if !self.client().has_no_runners() {
            return Ok(None);
        }
        if fresh {
            self.client().forget_active();
        }
        Ok(Some(self.count_running().await?))
    }

    async fn delete_runner(&self, id: &str) -> Result<(), ForgeError> {
        Ok(self.client().delete_runner(id).await?)
    }

    async fn queued_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        // Two pipelines of one commit have the same steps, and only this tells them apart. Swift does not read it.
        let named = |step: &Step| {
            Some(JobCorrelation {
                job_id: Some(step.uuid.clone()),
                ..JobCorrelation::default()
            })
        };
        Ok(self.jobs(|pipeline| pipeline.waiting().collect(), named).await?)
    }

    async fn running_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        // The runner tells how its step went, not Bitbucket, so the engine need not follow the step by its id.
        Ok(self.jobs(|pipeline| pipeline.running().collect(), |_| None).await?)
    }

    fn rate_limit(&self) -> Option<ForgeRateLimit> {
        self.client().rate_limit()
    }

    /// A pipeline that runs, one of `repository` first.
    async fn pipeline_detail(
        &self,
        _runner_name: &str,
        repository: Option<&str>,
    ) -> Result<Option<PipelineDetail>, ForgeError> {
        let mut running = self.client().active().await?;
        running.retain(Active::is_running);
        // The sort is stable, and `false` comes first.
        running.sort_by_key(|pipeline| Some(&*pipeline.repository) != repository);
        let found = running.into_iter().next().zip(self.client().services().now());
        Ok(found.map(|(pipeline, now)| pipeline.into_detail(now)))
    }

    /// The log of the whole step of Bitbucket, which is a job here.
    async fn pipeline_log(
        &self,
        job: &PipelineJob,
        _step: Option<&PipelineStep>,
    ) -> Result<Option<PipelineLog>, ForgeError> {
        let place: Vec<_> = job.log_ref.iter().flat_map(|place| place.split('|')).collect();
        let (&[repository, pipeline, step], Some(now)) = (&*place, self.client().services().now()) else {
            return Ok(None);
        };
        let (text, truncated) = clean_log(&self.client().step_log(repository, pipeline, step).await?);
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

    fn guest_jobs(&self) -> Option<&dyn GuestJobsForge> {
        Some(self)
    }

    fn history(&self) -> Option<&dyn FinishedJobsForge> {
        Some(self)
    }
}

impl GuestJobsForge for BitbucketForge {
    fn guest_jobs_script(&self, runners: &[String]) -> String {
        guest_log::script(runners)
    }

    fn guest_jobs_from_output(&self, output: &str) -> Option<GuestJobs> {
        guest_log::from_output(output)
    }

    fn guest_jobs_from_log(&self, log: &[u8], time_zone: &str) -> Option<GuestJobs> {
        Some(guest_log::from_log(log, time_zone))
    }
}
