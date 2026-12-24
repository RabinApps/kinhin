//! Jobs that wait in the instance until their runner gets no other. `FleetLifecycle+HeldJob.swift`.

use std::time::Duration;

use kinhin_domain::{ForgeError, HeldJobState, HeldJobsForge, RuntimeError, Secret};

use super::Worker;
use crate::error::LifecycleError;
use crate::isolation::is_strict;

/// How long the script that lets the job go may take.
const TIMEOUT: Duration = Duration::from_secs(90);

/// What came of trying to let a job go.
pub(super) enum Held {
    /// It runs.
    Released,
    /// It still waits; the next look tries again.
    Waiting,
    /// It may run with a credential that can take another one. The instance has to go, for this reason.
    Lost(&'static str),
}

/// Why a job could not be let go this time.
#[derive(Debug, thiserror::Error)]
enum Setback {
    #[error(transparent)]
    Forge(#[from] ForgeError),
    #[error(transparent)]
    Runtime(#[from] RuntimeError),
}

impl Worker {
    /// Closes the busy runner on the forge and, once that is confirmed, lets its job run. It can be repeated, also by the
    /// next engine in the middle of the job. A job that nothing holds runs already.
    pub(super) async fn release_held_job(&self) -> Result<Held, LifecycleError> {
        let forge = self.forge();
        let is_alone = self.fleet.runner_names(&self.record).len() == 1;
        let held = forge.held_jobs().filter(|_| is_alone && is_strict(&self.record));
        let Some(holder) = held else {
            return Ok(Held::Released);
        };
        let result = self.try_release(holder).await;
        self.check()?;
        Ok(result.unwrap_or_else(|setback| {
            self.warn(&format!("could not release the held job; retrying: {setback}"));
            Held::Waiting
        }))
    }

    async fn try_release(&self, holder: &dyn HeldJobsForge) -> Result<Held, Setback> {
        match holder.close_runner_holding_job(self.id.as_str()).await? {
            HeldJobState::Open => return Ok(Held::Waiting),
            HeldJobState::SecondJob => return Ok(Held::Lost("its runner was given a second job")),
            HeldJobState::Closed => {}
        }
        let script = Secret::new(holder.release_held_job_script());
        let record = self.fleet.store.get(self.id.as_str());
        let ip = record.and_then(|record| record.ip);
        let runtime = self.runtime();
        let result = runtime
            .exec_registration(&self.id, ip.as_deref(), script, TIMEOUT, &self.cancel)
            .await?;
        if result.succeeded() {
            self.info("runner closed to other jobs; its job may run");
            return Ok(Held::Released);
        }
        if result.exit_code == holder.not_held_exit() {
            return Ok(Held::Lost("its runner did not hold the job"));
        }
        self.warn(&format!("could not release the held job: {}", self.said(&result)));
        Ok(Held::Waiting)
    }
}
