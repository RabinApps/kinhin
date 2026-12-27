//! Who hands out jobs.

mod capabilities;
mod credentials;
mod id;
mod job;
mod rate_limit;

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Arc;

use async_trait::async_trait;

pub use capabilities::{
    FinishedJob, FinishedJobsForge, ForgeListener, GuestJobs, GuestJobsForge, HeldJobState, HeldJobsForge, JitForge,
    JobAcquisition, JobAcquisitionForge, ListenerForge, PushedRunsForge, QueueActionsForge, RunnerProcess,
};
pub use credentials::{ForgeCredentials, ForgeExitSemantics, ForgeRegistration, RegistrationToken};
pub use id::ForgeId;
pub use job::{ForgeJob, ForgeRunner};
pub use rate_limit::ForgeRateLimit;

use crate::{
    AccountName, ForgeError, InstanceId, JobCorrelation, JobOutcome, PipelineDetail, PipelineJob, PipelineLog,
    PipelineStep, Secret,
};

/// The surface the engine needs of a forge: one adapter per forge over that forge's own client. Every method is scoped to
/// the credentials the forge was built with.
///
/// What only some forges can do is its own trait, reached through an accessor that is `None` by default:
/// [`jit`](Forge::jit), [`queue_actions`](Forge::queue_actions), [`listener`](Forge::listener),
/// [`job_acquisition`](Forge::job_acquisition), [`guest_jobs`](Forge::guest_jobs), [`history`](Forge::history),
/// [`held_jobs`](Forge::held_jobs) and [`pushed_runs`](Forge::pushed_runs).
#[async_trait]
pub trait Forge: Send + Sync {
    /// Which forge this is.
    fn id(&self) -> ForgeId;

    /// Label for status lines.
    fn name(&self) -> String;

    /// What the forge was built with.
    fn credentials(&self) -> &ForgeCredentials;

    /// The account this forge serves. Keys the engine's forge map and [`VmRecord::platform`](crate::VmRecord). The
    /// forge's primary account by default.
    fn account(&self) -> AccountName {
        self.id().into()
    }

    /// The scope this forge serves (`owner/name` or an org).
    fn scope(&self) -> &str {
        &self.credentials().scope
    }

    /// Labels the fleet matches jobs against on this forge.
    fn labels(&self) -> Vec<String>;

    /// How runner registration credentials are obtained.
    fn registration(&self) -> ForgeRegistration;

    /// How the engine detects that an ephemeral instance is finished.
    fn exit_semantics(&self) -> ForgeExitSemantics;

    /// Whether the server removes a `strict` instance's runner once its one job ends, so a registered runner that is
    /// gone from the list has finished, even if no poll ever saw it online. Only for
    /// [`ForgeExitSemantics::IdleGrace`] forges.
    fn removes_one_job_runners(&self) -> bool {
        false
    }

    /// `Some(false)` when the server cannot hold a `strict` runner to one job, so `strict` starts none for this account;
    /// `None` when the forge always can, or nobody knows yet.
    fn runners_limited_to_one_job(&self) -> Option<bool> {
        None
    }

    /// Whether the server's release decides that (Gitea, Forgejo): such a forge's `None` means its release was not read,
    /// and `strict` then treats it as a server that cannot.
    fn one_job_depends_on_release(&self) -> bool {
        false
    }

    /// Asks the server for its release now, for [`runners_limited_to_one_job`](Forge::runners_limited_to_one_job). Who is
    /// about to rely on that asks first: a server can be replaced by an older one. Does nothing by default.
    async fn read_one_job_support(&self) {}

    /// A registration showed that the server cannot hold a runner to one job.
    fn mark_runners_not_limited_to_one_job(&self) {}

    /// Whether queued jobs carry a useful per-repo breakdown: a single-repo scope's would say nothing.
    fn attributes_by_repo(&self) -> bool {
        !self.scope().contains('/')
    }

    /// Whether a runner registered here can be handed the jobs of more than one repository. Such an account gets no host
    /// runner. By default the scope's grammar decides; a forge whose grammar cannot tell (GitLab) overrides it.
    fn covers_many_repositories(&self) -> bool {
        !self.id().is_single_repository_scope(self.scope())
    }

    /// Whether the server refuses to remove a runner that has a job, including one its runner list does not show as busy
    /// yet. Removing the runner is then the only sure sign that it is idle.
    fn refuses_to_remove_busy_runners(&self) -> bool {
        false
    }

    /// The URL the bootstrap in the guest uses to register.
    fn registration_url(&self) -> String;

    /// The shared registration token. [`ForgeRegistration::JitConfig`] forges do not use this path.
    async fn mint_registration_token(&self) -> Result<Secret<String>, ForgeError>;

    /// [`mint_registration_token`](Forge::mint_registration_token) plus the expiry the forge reported, so a cache can
    /// follow the real lifetime. No expiry by default.
    async fn mint_registration_token_expiring(&self) -> Result<RegistrationToken, ForgeError> {
        Ok(RegistrationToken {
            token: self.mint_registration_token().await?,
            expires_at: None,
        })
    }

    /// Per-runner credentials by runner name. By default every runner gets the one shared token.
    async fn registration_tokens(
        &self,
        runner_names: &[String],
        _labels: &[String],
    ) -> Result<BTreeMap<String, Secret<String>>, ForgeError> {
        let token = self.mint_registration_token().await?;
        Ok(runner_names.iter().map(|name| (name.clone(), token.clone())).collect())
    }

    /// This scope's runners.
    async fn runners(&self) -> Result<Vec<ForgeRunner>, ForgeError>;

    /// [`runners`](Forge::runners) bypassing the forge's own short-lived cache. The engine asks for it before acting on a
    /// runner being gone or idle.
    async fn fresh_runners(&self) -> Result<Vec<ForgeRunner>, ForgeError> {
        self.runners().await
    }

    /// For a server with no runner list (Forgejo through v14): the number of jobs running anywhere in the scope, which no
    /// runner can be matched to. `None` whenever [`runners`](Forge::runners) is authoritative. `fresh` bypasses the
    /// forge's short cache; ask for it before acting on "nothing is running".
    async fn unlisted_runner_activity(&self, _fresh: bool) -> Result<Option<usize>, ForgeError> {
        Ok(None)
    }

    /// Which of `names` the forge's own event stream reported finishing a job. A short job can start and end between two
    /// runner-list reads, so the list alone never shows the runner; this is the evidence it ran.
    async fn runners_reported_finished(&self, _names: &[String]) -> BTreeSet<String> {
        BTreeSet::new()
    }

    /// Whether [`runners_reported_finished`](Forge::runners_reported_finished) sends requests that count toward an API
    /// budget. The engine then asks rarely instead of on every look at the runners.
    fn finished_lookup_costs_requests(&self) -> bool {
        false
    }

    /// For an instance that serves exactly one job (`isolation: strict`): closes `runners`, which are its own, to further
    /// jobs and removes the ones whose job is done, returning the removed ids.
    async fn retire_single_job_runners(&self, _runners: &[ForgeRunner]) -> BTreeSet<String> {
        BTreeSet::new()
    }

    /// Removes a runner. An id that is not in the forge's format fails before any request.
    async fn delete_runner(&self, id: &str) -> Result<(), ForgeError>;

    /// Jobs waiting for a runner.
    async fn queued_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError>;

    /// Jobs executing now.
    async fn running_jobs(&self) -> Result<Vec<ForgeJob>, ForgeError>;

    /// The API budget the forge last reported; `None` when it reports none.
    fn rate_limit(&self) -> Option<ForgeRateLimit> {
        None
    }

    /// The bytes of the repo's `.kinhin/config.yml`, else its `.kinhin.yml`, at `git_ref` (`None` = the default branch).
    /// `None` when the repo has neither, or the forge has no file API.
    async fn project_file(&self, _repository: &str, _git_ref: Option<&str>) -> Result<Option<Vec<u8>>, ForgeError> {
        Ok(None)
    }

    /// The live pipeline the runner is executing, or `None` when it runs no job or the forge cannot tell. `repository`
    /// narrows the lookup where the forge needs it.
    async fn pipeline_detail(
        &self,
        _runner_name: &str,
        _repository: Option<&str>,
    ) -> Result<Option<PipelineDetail>, ForgeError> {
        Ok(None)
    }

    /// What the forge says the job did, once it has finished. `None` when the forge cannot say. Read once per job, for
    /// telemetry only.
    async fn job_outcome(&self, _job: &JobCorrelation) -> Result<Option<JobOutcome>, ForgeError> {
        Ok(None)
    }

    /// The same for the job that ran on an instance, for a forge that gives no job identifier to correlate with. The
    /// forge matches by the runner the instance registered.
    async fn job_outcome_of_instance(&self, _instance: &InstanceId) -> Result<Option<JobOutcome>, ForgeError> {
        Ok(None)
    }

    /// The output of a step (of the whole job when `step` is `None`) as the forge has it so far, or `None` when it has
    /// none. Both come from this forge's own [`pipeline_detail`](Forge::pipeline_detail).
    async fn pipeline_log(
        &self,
        _job: &PipelineJob,
        _step: Option<&PipelineStep>,
    ) -> Result<Option<PipelineLog>, ForgeError> {
        Ok(None)
    }

    /// This forge after a hot config reload, keeping its client and caches: `fleet_labels` is the reloaded top-level
    /// `labels:`, `served_labels` every label some pool or named image of the reloaded fleet registers runners with.
    /// `None`, the default, means that its queries filter by neither: keep using this one.
    fn relabeled(&self, _fleet_labels: &[String], _served_labels: &[String]) -> Option<Arc<dyn Forge>> {
        None
    }

    /// Runners register with a generated config instead of a token.
    fn jit(&self) -> Option<&dyn JitForge> {
        None
    }

    /// Queued jobs can be re-queued or dropped.
    fn queue_actions(&self) -> Option<&dyn QueueActionsForge> {
        None
    }

    /// Demand arrives over listeners instead of a polled query.
    fn listener(&self) -> Option<&dyn ListenerForge> {
        None
    }

    /// A credential can be good for one named job.
    fn job_acquisition(&self) -> Option<&dyn JobAcquisitionForge> {
        None
    }

    /// What a runner did is only in its own log.
    fn guest_jobs(&self) -> Option<&dyn GuestJobsForge> {
        None
    }

    /// Jobs that finished a while ago can be listed.
    fn history(&self) -> Option<&dyn FinishedJobsForge> {
        None
    }

    /// `strict` runners hold their job until the runner is closed.
    fn held_jobs(&self) -> Option<&dyn HeldJobsForge> {
        None
    }

    /// Each job comes with the config of its runner.
    fn pushed_runs(&self) -> Option<&dyn PushedRunsForge> {
        None
    }
}
