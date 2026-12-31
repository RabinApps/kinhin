//! Turning a booted instance into registered runners.

use std::collections::BTreeMap;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::telemetry::Phase;
use kinhin_domain::{
    Forge, ForgeError, ForgeRegistration, IsolationMode, IsolationPolicy, JobOrigin, RegistrationRequest, RepoRoute,
    RuntimeId, Secret, ShellResult, VmPhase,
};

use super::Worker;
use super::claim::Claim;
use crate::error::LifecycleError;
use crate::isolation::{is_outside, runtime_of};
use crate::one_job::refusal_in;
use crate::refusals::{OneJob, Refusal};

/// How long the registration script may take.
const TIMEOUT: Duration = Duration::from_mins(10);
/// How much of a failed script's output an error shows.
const DETAIL_CHARACTERS: usize = 300;

impl Worker {
    /// Registers the runners. The record says `registering` before anything is asked of the forge: after a crash that is
    /// how the next engine knows that a strict instance may have run its job.
    pub(super) async fn register(&self, ip: Option<&str>) -> Result<(), LifecycleError> {
        let names = self.fleet.runner_names(&self.record);
        let labels = self.fleet.parts.settings.labels_of(&self.record);
        let claim = self.claim(labels).await?;
        self.enter(VmPhase::Registering);
        // Waiting for a job to claim is no part of it.
        let work = self.register_for(claim, &names, labels, ip);
        self.timed(Phase::Registration, work).await
    }

    async fn register_for(
        &self,
        claim: Option<Claim>,
        names: &[String],
        labels: &[String],
        ip: Option<&str>,
    ) -> Result<(), LifecycleError> {
        let forge = claim
            .as_ref()
            .map_or_else(|| self.forge(), |claim| Arc::clone(&claim.forge));
        self.require_host_scope(&*forge)?;
        self.require_one_job(&*forge).await?;
        let (token, runner_tokens) = if let Some(Claim { job, .. }) = claim {
            self.conceal(&job.token);
            // The script reads there which job the token is for.
            let jobs = names.iter().map(|name| (name.clone(), Secret::new(job.job_id.clone())));
            (job.token, jobs.collect())
        } else if let Some(runs) = forge.pushed_runs() {
            (Secret::new(String::new()), self.run_config(runs)?)
        } else if let Some(jit) = forge.jit() {
            // The forge makes each runner now, as below. All it starts with is in its config.
            let configs = jit.jit_configs(names, labels).await?;
            for config in configs.values() {
                self.conceal(config);
            }
            (Secret::new(String::new()), configs)
        } else if forge.registration() == ForgeRegistration::PerRunner {
            // The forge makes each runner now. A registration that fails later has them deleted with the instance.
            let tokens = forge.registration_tokens(names, labels).await?;
            for token in tokens.values() {
                self.conceal(token);
            }
            (Secret::new(String::new()), tokens)
        } else {
            let token = forge.mint_registration_token().await?;
            self.conceal(&token);
            (token, BTreeMap::new())
        };
        let mut route = self.route().await;
        if self.needs_one_job_server() {
            // Its job can read the credential, so the runner registers for that job alone.
            route.isolation = IsolationPolicy::new(IsolationMode::Strict, false, JobOrigin::Unknown);
        }
        // GitHub gives a runner that it made for a scale set or for Kinhin Relay one job.
        let reused = !route.ephemeral && forge.registration() != ForgeRegistration::JitConfig;
        self.fleet.update(&self.id, |record| {
            record.reused = Some(reused);
            record.registered_labels = Some(labels.to_vec());
            record.sandbox = Some(route.runner_sandbox);
            record.runner_sudo = Some(route.runner_user_sudo);
        });
        let request = RegistrationRequest {
            forge: &*forge,
            token: &token,
            runner_tokens: &runner_tokens,
            instance: &self.id,
            runner_count: names.len(),
            route: &route,
            labels: Some(labels),
        };
        let runtime = self.runtime();
        let script = runtime.registration_script(request).await?;
        self.check()?;
        let result = runtime
            .exec_registration(&self.id, ip, script, TIMEOUT, &self.cancel)
            .await?;
        self.note_one_job(&result);
        if !result.succeeded() {
            return Err(self.failure(&result).into());
        }
        self.info("registration script finished");
        Ok(())
    }

    /// Keeps `token` out of the log and of errors: what a failed script prints can hold it, and no pattern recognises it.
    pub(super) fn conceal(&self, token: &Secret<String>) {
        self.fleet.parts.redactor.register_registration_secret(token.expose());
    }

    /// The last check before a runner is registered on the machine itself, whatever planned the instance: the jobs of
    /// any repository of the account could reach it.
    fn require_host_scope(&self, forge: &dyn Forge) -> Result<(), ForgeError> {
        if runtime_of(&self.record) != RuntimeId::Host || !forge.covers_many_repositories() {
            return Ok(());
        }
        let problem = format!(
            "account '{}' covers every repository in '{}': host mode needs an account scoped to one repository",
            forge.account(),
            forge.scope()
        );
        Err(ForgeError::registration_failed(&self.id, self.fleet.redacted(&problem)))
    }

    /// Whether the credential of this instance's runner must be good for one job only: a job on the machine itself or in a
    /// VM can read it.
    fn needs_one_job_server(&self) -> bool {
        let can_read = matches!(runtime_of(&self.record), RuntimeId::Host | RuntimeId::Tart);
        can_read && self.has_strict_account()
    }

    /// Asks the server once more, right before a runner relies on it: it may be another one than when the instance was
    /// planned.
    async fn require_one_job(&self, forge: &dyn Forge) -> Result<(), ForgeError> {
        if !self.needs_one_job_server() || !forge.one_job_depends_on_release() {
            return Ok(());
        }
        forge.read_one_job_support().await;
        let one_job = OneJob::of(forge);
        if one_job == OneJob::Held {
            return Ok(());
        }
        let problem = Refusal::beside_container(one_job, runtime_of(&self.record) == RuntimeId::Tart).to_string();
        Err(ForgeError::registration_failed(&self.id, self.fleet.redacted(&problem)))
    }

    pub(super) async fn route(&self) -> RepoRoute {
        RepoRoute {
            outside_runner: is_outside(&self.record),
            ..self.fleet.route_of(&self.record).await
        }
    }

    /// Notes whether the server holds a runner to one job, once the script has shown it. One that failed for another
    /// reason says nothing about the server.
    fn note_one_job(&self, result: &ShellResult) {
        let refusal = refusal_in(&result.stderr);
        if !self.is_one_job() || (refusal.is_none() && !result.succeeded()) {
            return;
        }
        let forge = self.forge();
        let account = forge.account();
        if let Some(refusal) = refusal {
            forge.mark_runners_not_limited_to_one_job();
            self.warn(&format!("account '{account}': {refusal}"));
        }
        self.fleet.record_one_job(account.as_str(), refusal.is_none());
    }

    /// Some tools report their errors on standard output. A refusal stands alone: Bash's remark about the runner that
    /// the script killed comes before it, and is so long that the refusal would be cut from the alert.
    fn failure(&self, result: &ShellResult) -> ForgeError {
        ForgeError::registration_failed(&self.id, self.fleet.redacted(&self.said(result)))
    }

    /// The start of what a script that failed says.
    pub(super) fn said(&self, result: &ShellResult) -> String {
        let said = if result.stderr.is_empty() {
            &result.stdout
        } else {
            &result.stderr
        };
        let detail = refusal_in(&result.stderr).unwrap_or(said);
        let text = format!("exit {}: {detail}", result.exit_code);
        self.fleet.parts.redactor.head(&text, DETAIL_CHARACTERS)
    }
}
