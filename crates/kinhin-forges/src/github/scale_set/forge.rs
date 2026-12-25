//! The forge of an account with scale sets. Ported from `GitHubScaleSetForge.swift`. Jobs come from the listeners; for the
//! rest it asks what [`GitHubForge`] asks.

use std::collections::{BTreeMap, BTreeSet};
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::os::Os;
use kinhin_domain::{
    AccountName, FinishedJobsForge, Forge, ForgeCredentials, ForgeError, ForgeExitSemantics, ForgeId, ForgeJob,
    ForgeListener, ForgeRateLimit, ForgeRegistration, ForgeRunner, JitForge, JobCorrelation, JobOutcome, ListenerForge,
    PipelineDetail, PipelineJob, PipelineLog, PipelineStep, QueueActionsForge, RuntimeId, Secret,
};

use super::super::GitHubForge;
use super::error::ScaleSetError;
use super::listener::Listener;
use super::service::Service;
use super::store::SessionStore;
use crate::Error;

/// How long a listener that is stopped may take to delete its session.
const GRACE: Duration = Duration::from_secs(10);

/// One scale set. A workflow can only ask for its name (`runs-on: kinhin-docker`), so there is one for each place where jobs
/// run, and the one a job comes from says where it runs.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ScaleSetTarget {
    /// The scale set's name.
    pub name: String,
    /// Where its jobs run.
    pub runtime: RuntimeId,
    /// The image of its VMs, when it is for VMs.
    pub image: Option<String>,
    /// The labels the runners there have.
    pub labels: Vec<String>,
}

/// Where the scale sets of an account are, and what the fleet needs to keep about them.
#[derive(Clone)]
pub struct ScaleSetSettings {
    /// The scale sets, which are made when they are not there.
    pub targets: Vec<ScaleSetTarget>,
    /// The runner group they are in.
    pub runner_group: String,
    /// Writes the files.
    pub os: Arc<dyn Os>,
    /// The folder for the open sessions.
    pub state_directory: PathBuf,
    /// How long a listener that is stopped may take to delete its session.
    pub grace: Duration,
}

impl ScaleSetSettings {
    /// The `targets` in GitHub's default runner group.
    #[must_use]
    pub fn new(targets: Vec<ScaleSetTarget>, os: Arc<dyn Os>, state_directory: PathBuf) -> Self {
        Self {
            targets,
            runner_group: "default".to_owned(),
            os,
            state_directory,
            grace: GRACE,
        }
    }
}

/// An account whose jobs GitHub hands out itself.
#[derive(Clone)]
pub struct ScaleSetForge {
    account: GitHubForge,
    targets: Arc<[Target]>,
}

struct Target {
    about: ScaleSetTarget,
    listener: Arc<Listener>,
}

impl ScaleSetForge {
    /// Listens for `account` once its listeners are started.
    #[must_use]
    pub fn new(account: GitHubForge, settings: ScaleSetSettings) -> Self {
        let service = Arc::new(Service::new(account.clone()));
        let ScaleSetSettings {
            targets,
            runner_group,
            os,
            state_directory,
            grace,
        } = settings;
        let targets = targets.into_iter().map(|about| {
            let services = service.services().clone();
            let name = account.account();
            let store = SessionStore::new(Arc::clone(&os), services, &state_directory, name.as_str(), &about.name);
            let listener = Listener::new(
                Arc::clone(&service),
                about.name.clone(),
                runner_group.clone(),
                store,
                grace,
            );
            Target {
                about,
                listener: Arc::new(listener),
            }
        });
        Self {
            targets: targets.collect(),
            account,
        }
    }

    /// The scale set whose runners have `labels`: of those that fit, the one with the most.
    fn target(&self, labels: &[String]) -> Option<&Target> {
        let has = |label: &String| labels.iter().any(|own| own.eq_ignore_ascii_case(label));
        let fits = self.targets.iter().filter(|target| target.about.labels.iter().all(has));
        fits.max_by_key(|target| target.about.labels.len())
    }
}

#[async_trait]
impl Forge for ScaleSetForge {
    fn id(&self) -> ForgeId {
        self.account.id()
    }

    fn name(&self) -> String {
        self.account.name()
    }

    fn credentials(&self) -> &ForgeCredentials {
        self.account.credentials()
    }

    fn account(&self) -> AccountName {
        self.account.account()
    }

    fn labels(&self) -> Vec<String> {
        self.account.labels()
    }

    fn registration(&self) -> ForgeRegistration {
        ForgeRegistration::JitConfig
    }

    fn exit_semantics(&self) -> ForgeExitSemantics {
        self.account.exit_semantics()
    }

    fn registration_url(&self) -> String {
        self.account.registration_url()
    }

    /// Its runners never take one: a runner that did would be outside the scale set and get none of its jobs.
    async fn mint_registration_token(&self) -> Result<Secret<String>, ForgeError> {
        Err(Error::from(ScaleSetError::Unsupported("A registration token")).into())
    }

    async fn runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        self.account.runners().await
    }

    async fn fresh_runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        self.account.fresh_runners().await
    }

    async fn runners_reported_finished(&self, names: &[String]) -> BTreeSet<String> {
        let finished = self.targets.iter().map(|target| target.listener.finished(names));
        finished.flatten().collect()
    }

    async fn delete_runner(&self, id: &str) -> Result<(), ForgeError> {
        self.account.delete_runner(id).await
    }

    /// What the listeners know. When one of them does not listen, that is no empty queue.
    async fn queued_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        let mut jobs = Vec::new();
        for Target { about, listener } in self.targets.iter() {
            let found = listener.jobs().map_err(|problem| {
                let problem = if self.targets.len() > 1 {
                    format!("{}: {problem}", about.name)
                } else {
                    problem
                };
                Error::from(ScaleSetError::Listener(problem))
            })?;
            jobs.extend(found.into_iter().map(|job| ForgeJob {
                labels: Some(about.labels.clone()),
                runtime_hint: Some(about.runtime),
                ..job
            }));
        }
        Ok(jobs)
    }

    async fn running_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        self.account.running_jobs().await
    }

    fn rate_limit(&self) -> Option<ForgeRateLimit> {
        self.account.rate_limit()
    }

    async fn project_file(&self, repository: &str, git_ref: Option<&str>) -> Result<Option<Vec<u8>>, ForgeError> {
        self.account.project_file(repository, git_ref).await
    }

    async fn pipeline_detail(
        &self,
        runner_name: &str,
        repository: Option<&str>,
    ) -> Result<Option<PipelineDetail>, ForgeError> {
        self.account.pipeline_detail(runner_name, repository).await
    }

    async fn job_outcome(&self, job: &JobCorrelation) -> Result<Option<JobOutcome>, ForgeError> {
        self.account.job_outcome(job).await
    }

    async fn pipeline_log(
        &self,
        job: &PipelineJob,
        step: Option<&PipelineStep>,
    ) -> Result<Option<PipelineLog>, ForgeError> {
        self.account.pipeline_log(job, step).await
    }

    fn jit(&self) -> Option<&dyn JitForge> {
        Some(self)
    }

    fn queue_actions(&self) -> Option<&dyn QueueActionsForge> {
        Some(self)
    }

    fn listener(&self) -> Option<&dyn ListenerForge> {
        Some(self)
    }

    fn history(&self) -> Option<&dyn FinishedJobsForge> {
        self.account.history()
    }
}

#[async_trait]
impl JitForge for ScaleSetForge {
    async fn jit_runner_config(&self, name: &str, labels: &[String]) -> Result<Option<Secret<String>>, ForgeError> {
        let Some(target) = self.target(labels) else {
            return Ok(None);
        };
        Ok(Some(target.listener.jit_config(name).await?))
    }
}

#[async_trait]
impl ListenerForge for ScaleSetForge {
    fn listeners(&self) -> Vec<Arc<dyn ForgeListener>> {
        let listener = |target: &Target| -> Arc<dyn ForgeListener> { Arc::<Listener>::clone(&target.listener) };
        self.targets.iter().map(listener).collect()
    }

    fn offer(&self, slots: &BTreeMap<RuntimeId, usize>, closed: &BTreeSet<String>) {
        for Target { about, listener } in self.targets.iter() {
            let is_open = about.image.as_ref().is_none_or(|image| !closed.contains(image));
            let slots = slots.get(&about.runtime).filter(|_| is_open);
            listener.offer(slots.copied().unwrap_or(0));
        }
    }

    fn notify(&self, wake: Arc<dyn Fn() + Send + Sync>) {
        for target in self.targets.iter() {
            target.listener.notify(Arc::clone(&wake));
        }
    }
}

/// GitHub does not say which workflow runs its jobs belong to, so nothing can be cancelled.
#[async_trait]
impl QueueActionsForge for ScaleSetForge {
    async fn requeue_queued_jobs(&self) -> Result<(), ForgeError> {
        Err(Error::from(ScaleSetError::Unsupported("Requeueing queued jobs")).into())
    }

    async fn skip_queued_jobs(&self) -> Result<(), ForgeError> {
        Err(Error::from(ScaleSetError::Unsupported("Skipping queued jobs")).into())
    }
}
