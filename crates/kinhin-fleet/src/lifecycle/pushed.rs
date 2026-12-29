//! An instance that was started for one job, which came with the config of its runner (Kinhin Relay).
//! `FleetLifecycle+Pushed.swift`.
//!
//! No forge lists such a runner. The one who starts it writes down how it ends, and the instance is asked for that now and
//! then. The forge hears from the fleet that the job began, what it used and how its runner ended.

use std::collections::BTreeMap;
use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::{ForgeError, InstanceId, PushedRunsForge, RunnerProcess, Secret, VmPhase};
use tokio::time::Instant;

use super::watch::Liveness;
use super::{FINISHED, Worker};
use crate::error::LifecycleError;
use crate::fleet::Fleet;
use crate::isolation::runtime_of;

/// How long the instance may take to say how its runner is doing.
const TIMEOUT: Duration = Duration::from_secs(30);

impl Fleet {
    /// The runner of `id` will not end its job by itself any more. Does nothing for an instance without such a job, and for
    /// one whose job is over.
    pub(crate) fn run_lost(&self, id: &InstanceId, why: &str) {
        for forge in self.forges().into_values() {
            if let Some(runs) = forge.pushed_runs() {
                runs.run_ended(id.as_str(), false, Some(why.to_owned()));
            }
        }
    }
}

impl Worker {
    /// The config of the runner, by its name. The job was claimed before the instance was made.
    pub(super) fn run_config(
        &self,
        runs: &dyn PushedRunsForge,
    ) -> Result<BTreeMap<String, Secret<String>>, ForgeError> {
        let config = runs.claim_run(self.id.as_str(), runtime_of(&self.record));
        let Some(config) = config else {
            // A new token brought another connection, which does not know of it.
            let why = self.fleet.redacted("no Kinhin Relay job is waiting for it any more");
            return Err(ForgeError::registration_failed(&self.id, why));
        };
        self.conceal(&config);
        Ok(BTreeMap::from([(self.id.to_string(), config)]))
    }

    /// Says that the runner has started, which it only does for a job that is there. `false` for any other forge.
    pub(super) fn begin_run(&self) -> bool {
        let forge = self.forge();
        let Some(runs) = forge.pushed_runs() else {
            return false;
        };
        let size = |size: Option<i64>| size.and_then(|size| u32::try_from(size).ok()).unwrap_or(0);
        let (cpus, memory_gb) = (size(self.record.cpus), size(self.record.memory_gb));
        runs.run_started(self.id.as_str(), cpus, memory_gb.saturating_mul(1024));
        self.enter(VmPhase::Busy);
        self.fleet.start_worked(runtime_of(&self.record));
        true
    }

    /// Watches the runner until it ends or its instance is lost. Returns why the instance is to be removed.
    pub(super) async fn watch_run(&self) -> Result<String, LifecycleError> {
        let timings = self.fleet.parts.timings;
        let started = Instant::now();
        let end = started + timings.lifetime.max(self.fleet.parts.settings.boot_timeout);
        let mut liveness = Liveness::new(started);
        while Instant::now() < end {
            // After a new token that is another one.
            let forge = self.forge();
            if let Some(runs) = forge.pushed_runs()
                && self.has_ended(runs).await
            {
                return Ok(FINISHED.to_owned());
            }
            if let Some(reason) = self.check_liveness(&mut liveness).await {
                return Ok(reason);
            }
            // A stop ends it here.
            self.wait_until(Instant::now() + timings.runner_list).await?;
        }
        self.warn("watched for too long");
        Ok("timeout".to_owned())
    }

    /// Looks at the runner once, and tells the forge. An instance that does not answer changes nothing.
    async fn has_ended(&self, runs: &dyn PushedRunsForge) -> bool {
        let id = self.id.as_str();
        match self.runner_process(runs).await {
            None => false,
            Some(RunnerProcess::Running) => {
                let usage = self.fleet.usage().await;
                if let Some(usage) = usage.by_instance.get(id) {
                    runs.run_uses(id, usage);
                }
                false
            }
            Some(RunnerProcess::Exited(Some(0))) => {
                runs.run_ended(id, true, None);
                true
            }
            Some(RunnerProcess::Exited(status)) => {
                let status = status.map_or_else(|| "unknown".to_owned(), |status| status.to_string());
                runs.run_ended(id, false, Some(format!("The runner exited with status {status}.")));
                true
            }
            Some(RunnerProcess::Gone) => {
                let why = "The runner stopped without reporting how.".to_owned();
                runs.run_ended(id, false, Some(why));
                true
            }
        }
    }

    async fn runner_process(&self, runs: &dyn PushedRunsForge) -> Option<RunnerProcess> {
        let script = Secret::new(runs.runner_process_script());
        let ip = self.fleet.store.get(self.id.as_str()).and_then(|record| record.ip);
        let runtime = Arc::clone(self.runtime());
        let asked = runtime
            .exec_registration(&self.id, ip.as_deref(), script, TIMEOUT, &self.cancel)
            .await;
        match asked {
            Ok(result) => runs.runner_process_from_output(&result.stdout),
            Err(error) => {
                self.warn(&format!("could not check its runner: {error}"));
                None
            }
        }
    }
}
