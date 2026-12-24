//! Turning a booted instance into registered runners.

use std::collections::BTreeMap;
use std::time::Duration;

use kinhin_domain::{Forge, ForgeError, RegistrationRequest, RepoRoute, RuntimeId, ShellResult, VmPhase};

use super::Worker;
use crate::error::LifecycleError;
use crate::isolation::{policy, runtime_of};
use crate::one_job::refusal_in;

/// How long the registration script may take.
const TIMEOUT: Duration = Duration::from_mins(10);
/// How much of a failed script's output an error shows.
const DETAIL_CHARACTERS: usize = 300;

impl Worker {
    /// Registers the runners. The record says `registering` before anything is asked of the forge: after a crash that is
    /// how the next engine knows that a strict instance may have run its job.
    pub(super) async fn register(&self, ip: Option<&str>) -> Result<(), LifecycleError> {
        self.enter(VmPhase::Registering);
        let forge = self.forge();
        self.require_host_scope(&*forge)?;
        let token = forge.mint_registration_token().await?;
        // What a failed script prints can hold it, and no pattern recognises it.
        self.fleet.parts.redactor.register_registration_secret(token.expose());
        let names = self.fleet.runner_names(&self.record);
        let route = self.route();
        self.fleet.update(&self.id, |record| {
            record.sandbox = Some(route.runner_sandbox);
            record.runner_sudo = Some(route.runner_user_sudo);
        });
        let request = RegistrationRequest {
            forge: &*forge,
            token: &token,
            runner_tokens: &BTreeMap::new(),
            instance: &self.id,
            runner_count: names.len(),
            route: &route,
            labels: Some(self.fleet.parts.settings.labels_on(runtime_of(&self.record))),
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

    pub(super) fn route(&self) -> RepoRoute {
        self.fleet.parts.settings.route(policy(&self.record))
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
        let said = if result.stderr.is_empty() {
            &result.stdout
        } else {
            &result.stderr
        };
        let detail = refusal_in(&result.stderr).unwrap_or(said);
        let text = format!("exit {}: {detail}", result.exit_code);
        let text = self.fleet.parts.redactor.head(&text, DETAIL_CHARACTERS);
        ForgeError::registration_failed(&self.id, self.fleet.redacted(&text))
    }
}
