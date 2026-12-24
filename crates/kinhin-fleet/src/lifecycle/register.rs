//! Turning a booted instance into registered runners.

use std::collections::BTreeMap;
use std::time::Duration;

use kinhin_domain::{ForgeError, RegistrationRequest, RepoRoute, ShellResult, VmPhase};

use super::Worker;
use crate::error::LifecycleError;
use crate::isolation::policy;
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
            labels: Some(&self.fleet.parts.settings.labels),
        };
        let runtime = &self.fleet.parts.runtime;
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

    /// Some tools report their errors on standard output.
    fn failure(&self, result: &ShellResult) -> ForgeError {
        let detail = if result.stderr.is_empty() {
            &result.stdout
        } else {
            &result.stderr
        };
        let text = format!("exit {}: {detail}", result.exit_code);
        let text = self.fleet.parts.redactor.head(&text, DETAIL_CHARACTERS);
        ForgeError::registration_failed(&self.id, self.fleet.redacted(&text))
    }
}
