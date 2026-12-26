//! An in-memory [`Forge`] that behaves like GitHub, Gitea or GitLab.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Mutex;

use async_trait::async_trait;
use kinhin_domain::{
    FinishedJob, FinishedJobsForge, Forge, ForgeCredentials, ForgeError, ForgeExitSemantics, ForgeId, ForgeJob,
    ForgeRateLimit, ForgeRegistration, ForgeRunner, InstanceId, JobCorrelation, JobOutcome, PipelineDetail,
    PipelineJob, PipelineLog, PipelineStep, RedactedText, Secret, Timestamp,
};

use crate::control::{Control, Unmasked, lock};

/// What a [`FakeForge`] is asked to do. The subject of each call is named here.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum ForgeOperation {
    /// [`Forge::mint_registration_token`].
    MintToken,
    /// Making one runner's own token, about its name. Only on a [`ForgeRegistration::PerRunner`] forge.
    MintRunnerToken,
    /// [`Forge::runners`].
    Runners,
    /// [`Forge::delete_runner`], about the runner's id. An id that is not a number is refused before it is recorded.
    DeleteRunner,
    /// [`Forge::queued_jobs`].
    QueuedJobs,
    /// [`Forge::running_jobs`].
    RunningJobs,
    /// [`Forge::project_file`], about `owner/name@ref`, or `owner/name@default`.
    ProjectFile,
    /// [`Forge::pipeline_detail`], about the runner's name.
    PipelineDetail,
    /// [`Forge::pipeline_log`], about the job's id.
    PipelineLog,
    /// [`Forge::job_outcome`], about the job's id.
    JobOutcome,
    /// [`Forge::job_outcome_of_instance`], about the instance.
    JobOutcomeOfInstance,
    /// [`FinishedJobsForge::finished_jobs`].
    FinishedJobs,
}

/// The jobs that wait on a [`FakeForge`]. They are named `job 0`, `job 1` and so on; the lists are cycled through them,
/// and an empty one leaves that field at the forge's usual value.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct FakeQueue {
    /// How many jobs wait.
    pub depth: usize,
    /// Their repositories. Empty: none on GitHub, `acme/api` on the others.
    pub repositories: Vec<String>,
    /// Their branches or tags.
    pub refs: Vec<String>,
    /// Their commits.
    pub shas: Vec<String>,
    /// Labels every job asks for besides the forge's own.
    pub extra_labels: Vec<String>,
    /// Whether they come from a fork.
    pub is_fork: bool,
}

#[derive(Default)]
struct State {
    runners: Vec<ForgeRunner>,
    last_runner_id: u64,
    minted: usize,
    queue: FakeQueue,
    running: Vec<ForgeJob>,
    project_files: BTreeMap<String, Vec<u8>>,
    pipeline: Option<PipelineDetail>,
    logs: BTreeMap<String, PipelineLog>,
    outcomes: BTreeMap<String, JobOutcome>,
    finished: BTreeSet<String>,
    history: Option<Vec<FinishedJob>>,
    rate_limit: Option<ForgeRateLimit>,
    limited_to_one_job: Option<bool>,
}

/// A forge that keeps its runners and jobs in memory. [`control`](FakeForge::control) makes calls fail or wait.
pub struct FakeForge {
    credentials: ForgeCredentials,
    registration: ForgeRegistration,
    exit_semantics: ForgeExitSemantics,
    depends_on_release: bool,
    labels: Vec<String>,
    state: Mutex<State>,
    control: Control<ForgeOperation, ForgeError>,
}

impl FakeForge {
    /// GitHub, serving `acme/widgets`: a new shared token `RT-<n>` for each request.
    #[must_use]
    pub fn github() -> Self {
        Self::new(
            ForgeId::GitHub,
            "acme/widgets",
            ForgeRegistration::SharedShortLived,
            &[],
        )
    }

    /// Gitea, serving `acme/api`: one shared token `gt`, and runners that stay registered after their job.
    #[must_use]
    pub fn gitea() -> Self {
        Self::new(
            ForgeId::Gitea,
            "acme/api",
            ForgeRegistration::SharedLongLived,
            &["kinhin"],
        )
    }

    /// GitLab, serving `acme/api`: a token `glrt-<name>` for each runner, and no shared one.
    #[must_use]
    pub fn gitlab() -> Self {
        Self::new(ForgeId::GitLab, "acme/api", ForgeRegistration::PerRunner, &["kinhin"])
    }

    /// Bitbucket, serving the repository `acme/api`: a token `glrt-<name>` for each runner, and no shared one.
    #[must_use]
    pub fn bitbucket() -> Self {
        Self::new(
            ForgeId::Bitbucket,
            "acme/api",
            ForgeRegistration::PerRunner,
            &["kinhin"],
        )
    }

    /// Buildkite, serving the cluster `acme/main`: one shared token.
    #[must_use]
    pub fn buildkite() -> Self {
        let shared = ForgeRegistration::SharedLongLived;
        Self::new(ForgeId::Buildkite, "acme/main", shared, &["queue=kinhin"])
    }

    /// Azure DevOps, serving the pool `Default`: agents register with the token of the account.
    #[must_use]
    pub fn azure_devops() -> Self {
        let shared = ForgeRegistration::SharedLongLived;
        Self::new(ForgeId::AzureDevOps, "Default", shared, &["kinhin"])
    }

    fn new(forge: ForgeId, scope: &str, registration: ForgeRegistration, labels: &[&str]) -> Self {
        let instance = (forge != ForgeId::GitHub).then(|| format!("https://{}.example.com", forge.as_str()));
        Self {
            credentials: ForgeCredentials {
                forge,
                token: Secret::new("t".to_owned()),
                scope: scope.to_owned(),
                instance,
            },
            registration,
            exit_semantics: match forge {
                ForgeId::Gitea => ForgeExitSemantics::IdleGrace,
                _ => ForgeExitSemantics::Deregisters,
            },
            labels: labels.iter().map(|label| (*label).to_owned()).collect(),
            depends_on_release: false,
            state: Mutex::default(),
            control: Control::default(),
        }
    }

    /// The same forge serving another scope, such as a whole organization.
    #[must_use]
    pub fn with_scope(mut self, scope: impl Into<String>) -> Self {
        self.credentials.scope = scope.into();
        self
    }

    /// The same forge, where the release of the server decides whether it holds a runner to one job.
    #[must_use]
    pub const fn with_releases(mut self) -> Self {
        self.depends_on_release = true;
        self
    }

    /// The recorded calls and planned failures.
    pub const fn control(&self) -> &Control<ForgeOperation, ForgeError> {
        &self.control
    }

    /// A runner comes online, as after its registration.
    pub fn register(&self, name: impl Into<String>, busy: bool) {
        let mut state = lock(&self.state);
        state.last_runner_id += 1;
        let runner = ForgeRunner::online(state.last_runner_id.to_string(), name, busy);
        state.runners.push(runner);
    }

    /// A runner removes itself, as an ephemeral one does after its job.
    pub fn deregister(&self, name: &str) {
        lock(&self.state).runners.retain(|runner| runner.name != name);
    }

    /// Replaces the runner list.
    pub fn set_runners(&self, runners: Vec<ForgeRunner>) {
        lock(&self.state).runners = runners;
    }

    /// Sets the jobs that wait.
    pub fn set_queue(&self, queue: FakeQueue) {
        lock(&self.state).queue = queue;
    }

    /// Sets the jobs that run.
    pub fn set_running_jobs(&self, jobs: Vec<ForgeJob>) {
        lock(&self.state).running = jobs;
    }

    /// Adds a repository's config file. `key` is `owner/name@ref`, or `owner/name@default` for the default branch.
    pub fn set_project_file(&self, key: impl Into<String>, content: impl Into<Vec<u8>>) {
        lock(&self.state).project_files.insert(key.into(), content.into());
    }

    /// Sets the pipeline every runner is in.
    pub fn set_pipeline(&self, pipeline: Option<PipelineDetail>) {
        lock(&self.state).pipeline = pipeline;
    }

    /// Sets the log of a job.
    pub fn set_log(&self, job_id: impl Into<String>, log: PipelineLog) {
        lock(&self.state).logs.insert(job_id.into(), log);
    }

    /// Sets what the forge says a job did. The name of an instance stands for the job that ran on it.
    pub fn set_outcome(&self, job_id: impl Into<String>, outcome: JobOutcome) {
        lock(&self.state).outcomes.insert(job_id.into(), outcome);
    }

    /// Sets what is known about whether the server holds a runner to one job.
    pub fn set_limited_to_one_job(&self, is_limited: Option<bool>) {
        lock(&self.state).limited_to_one_job = is_limited;
    }

    /// Sets the jobs that finished a while ago, the newest first. `None`: this server cannot list them.
    pub fn set_history(&self, history: Option<Vec<FinishedJob>>) {
        lock(&self.state).history = history;
    }

    /// The forge's event stream reports that a runner finished a job.
    pub fn report_finished(&self, runner_name: impl Into<String>) {
        lock(&self.state).finished.insert(runner_name.into());
    }

    /// Sets the API budget the forge reports.
    pub fn set_rate_limit(&self, rate_limit: Option<ForgeRateLimit>) {
        lock(&self.state).rate_limit = rate_limit;
    }

    fn queued_job(&self, index: usize, queue: &FakeQueue) -> ForgeJob {
        let pick = |list: &[String]| list.iter().cycle().nth(index).cloned();
        let is_github = self.credentials.forge == ForgeId::GitHub;
        ForgeJob {
            repository: pick(&queue.repositories).or_else(|| (!is_github).then(|| "acme/api".to_owned())),
            // Gitea's queue does not say which labels a job asks for.
            labels: (self.credentials.forge != ForgeId::Gitea)
                .then(|| self.labels.iter().chain(&queue.extra_labels).cloned().collect()),
            git_ref: pick(&queue.refs),
            sha: pick(&queue.shas),
            is_fork: queue.is_fork,
            fork_known: is_github,
            ..ForgeJob::new(format!("job {index}"))
        }
    }
}

#[async_trait]
impl Forge for FakeForge {
    fn id(&self) -> ForgeId {
        self.credentials.forge
    }

    fn name(&self) -> String {
        self.credentials.forge.as_str().to_owned()
    }

    fn credentials(&self) -> &ForgeCredentials {
        &self.credentials
    }

    fn labels(&self) -> Vec<String> {
        self.labels.clone()
    }

    fn registration(&self) -> ForgeRegistration {
        self.registration
    }

    fn exit_semantics(&self) -> ForgeExitSemantics {
        self.exit_semantics
    }

    fn removes_one_job_runners(&self) -> bool {
        self.exit_semantics == ForgeExitSemantics::IdleGrace
    }

    fn runners_limited_to_one_job(&self) -> Option<bool> {
        lock(&self.state).limited_to_one_job
    }

    fn one_job_depends_on_release(&self) -> bool {
        self.depends_on_release
    }

    fn mark_runners_not_limited_to_one_job(&self) {
        lock(&self.state).limited_to_one_job = Some(false);
    }

    fn registration_url(&self) -> String {
        self.credentials
            .instance
            .clone()
            .unwrap_or_else(|| format!("https://github.com/{}", self.credentials.scope))
    }

    async fn mint_registration_token(&self) -> Result<Secret<String>, ForgeError> {
        self.control.enter(ForgeOperation::MintToken, "").await?;
        match self.registration {
            ForgeRegistration::SharedShortLived => {
                let mut state = lock(&self.state);
                state.minted += 1;
                Ok(Secret::new(format!("RT-{}", state.minted)))
            }
            ForgeRegistration::SharedLongLived => Ok(Secret::new("gt".to_owned())),
            ForgeRegistration::PerRunner | ForgeRegistration::JitConfig => {
                let reason = RedactedText::new("GitLab has no shared registration token", &Unmasked);
                Err(ForgeError::registration_failed(&self.account(), reason))
            }
        }
    }

    async fn registration_tokens(
        &self,
        runner_names: &[String],
        _labels: &[String],
    ) -> Result<BTreeMap<String, Secret<String>>, ForgeError> {
        let mut tokens = BTreeMap::new();
        if self.registration == ForgeRegistration::PerRunner {
            for name in runner_names {
                self.control.enter(ForgeOperation::MintRunnerToken, name).await?;
                tokens.insert(name.clone(), Secret::new(format!("glrt-{name}")));
            }
        } else {
            let token = self.mint_registration_token().await?;
            tokens.extend(runner_names.iter().map(|name| (name.clone(), token.clone())));
        }
        Ok(tokens)
    }

    async fn runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        self.control.enter(ForgeOperation::Runners, "").await?;
        Ok(lock(&self.state).runners.clone())
    }

    async fn runners_reported_finished(&self, names: &[String]) -> BTreeSet<String> {
        let state = lock(&self.state);
        names
            .iter()
            .filter(|name| state.finished.contains(*name))
            .cloned()
            .collect()
    }

    async fn delete_runner(&self, id: &str) -> Result<(), ForgeError> {
        self.credentials.forge.numeric_runner_id(id)?;
        self.control.enter(ForgeOperation::DeleteRunner, id).await?;
        lock(&self.state).runners.retain(|runner| runner.id != id);
        Ok(())
    }

    async fn queued_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        self.control.enter(ForgeOperation::QueuedJobs, "").await?;
        let queue = lock(&self.state).queue.clone();
        Ok((0..queue.depth).map(|index| self.queued_job(index, &queue)).collect())
    }

    async fn running_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError> {
        self.control.enter(ForgeOperation::RunningJobs, "").await?;
        Ok(lock(&self.state).running.clone())
    }

    fn rate_limit(&self) -> Option<ForgeRateLimit> {
        lock(&self.state).rate_limit
    }

    async fn project_file(&self, repository: &str, git_ref: Option<&str>) -> Result<Option<Vec<u8>>, ForgeError> {
        let key = format!("{repository}@{}", git_ref.unwrap_or("default"));
        self.control.enter(ForgeOperation::ProjectFile, &key).await?;
        Ok(lock(&self.state).project_files.get(&key).cloned())
    }

    async fn pipeline_detail(
        &self,
        runner_name: &str,
        _repository: Option<&str>,
    ) -> Result<Option<PipelineDetail>, ForgeError> {
        self.control.enter(ForgeOperation::PipelineDetail, runner_name).await?;
        Ok(lock(&self.state).pipeline.clone())
    }

    async fn job_outcome(&self, job: &JobCorrelation) -> Result<Option<JobOutcome>, ForgeError> {
        let Some(job_id) = &job.job_id else { return Ok(None) };
        self.control.enter(ForgeOperation::JobOutcome, job_id).await?;
        Ok(lock(&self.state).outcomes.get(job_id).cloned())
    }

    async fn job_outcome_of_instance(&self, instance: &InstanceId) -> Result<Option<JobOutcome>, ForgeError> {
        self.control
            .enter(ForgeOperation::JobOutcomeOfInstance, instance.as_str())
            .await?;
        Ok(lock(&self.state).outcomes.get(instance.as_str()).cloned())
    }

    fn history(&self) -> Option<&dyn FinishedJobsForge> {
        Some(self)
    }

    async fn pipeline_log(
        &self,
        job: &PipelineJob,
        _step: Option<&PipelineStep>,
    ) -> Result<Option<PipelineLog>, ForgeError> {
        self.control.enter(ForgeOperation::PipelineLog, &job.id).await?;
        Ok(lock(&self.state).logs.get(&job.id).cloned())
    }
}

#[async_trait]
impl FinishedJobsForge for FakeForge {
    async fn finished_jobs(&self, since: Timestamp, limit: usize) -> Result<Option<Vec<FinishedJob>>, ForgeError> {
        self.control.enter(ForgeOperation::FinishedJobs, "").await?;
        let history = lock(&self.state).history.clone();
        let is_new = |job: &FinishedJob| job.outcome.completed_at.is_none_or(|completed| completed >= since);
        Ok(history.map(|jobs| jobs.into_iter().filter(is_new).take(limit).collect()))
    }
}
