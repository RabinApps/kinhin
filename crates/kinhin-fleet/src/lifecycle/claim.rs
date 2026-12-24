//! Runners that register for one job. `FleetLifecycle+JobAcquisition.swift`.
//!
//! Such a runner cannot register and then wait, so the instance waits instead: booted, `ready` and without a runner, it
//! counts as an idle one, which a floor keeps and a scale-down removes, until there is a job to take.
//!
//! No forge takes a claim back; it ends by itself after a few minutes, and until then nobody else gets the job. So a job
//! is only claimed for an instance that was just seen running and that nobody removes, and what comes after it is as
//! short as it can be. When the engine ends in that moment, or crashes, the record says `registering` and the next one
//! removes the instance, because its job may have run.

use std::sync::Arc;

use kinhin_domain::{Forge, ForgeError, InstanceState, IsolationMode, JobAcquisition, RuntimeId, VmPhase};
use tokio::time::Instant;

use super::Worker;
use crate::error::LifecycleError;
use crate::fleet::Fleet;
use crate::isolation::{is_strict, runtime_of};

/// In looks at a runner (one second each): the wait between two questions for a job.
const POLL_LOOKS: u32 = 5;
/// The longest such wait, after errors.
const MOST_LOOKS: u32 = 60;
/// From this many errors in a row on, an alert says so.
const ALERT_AFTER: u32 = 3;

/// What a runner registers for.
pub(super) struct Claim {
    /// The forge that has the claim: a new token makes another one, which does not know of it.
    pub(super) forge: Arc<dyn Forge>,
    pub(super) job: JobAcquisition,
}

/// The alert that jobs cannot be taken. It ends with whoever raised it: the next one that fails raises it again.
struct Alarm<'a> {
    fleet: &'a Fleet,
    source: String,
}

impl Alarm<'_> {
    fn set(&self, message: Option<String>) {
        self.fleet.board.alert(&self.source, message);
    }
}

impl Drop for Alarm<'_> {
    fn drop(&mut self) {
        self.set(None);
    }
}

/// How the questions for a job went.
struct Asking {
    failures: u32,
    looks: u32,
}

impl Asking {
    /// Takes in an answer, and returns the job in it.
    fn note(
        &mut self,
        worker: &Worker,
        forge: &dyn Forge,
        answer: Result<Option<JobAcquisition>, ForgeError>,
        alarm: &Alarm<'_>,
    ) -> Option<JobAcquisition> {
        let error = match answer {
            Ok(job) => {
                (self.failures, self.looks) = (0, POLL_LOOKS);
                alarm.set(None);
                return job;
            }
            Err(error) => error,
        };
        self.failures += 1;
        self.looks = (self.looks * 2).min(MOST_LOOKS);
        let name = forge.name();
        worker.warn(&format!("could not take a {name} job; retrying: {error}"));
        if self.failures >= ALERT_AFTER {
            let account = forge.account();
            alarm.set(Some(format!(
                "cannot take {name} jobs for {account}, so they wait: {error}"
            )));
        }
        None
    }
}

impl Worker {
    /// Waits until there is a job for the runner of this instance, and claims it. `None` when its runner takes any job.
    pub(super) async fn claim(&self, labels: &[String]) -> Result<Option<Claim>, LifecycleError> {
        let account = self.forge.account();
        // One for each pool: that another one gets its jobs says nothing about this one.
        let source = format!("queue:claim:{account}:{}", labels.join(","));
        let alarm = Alarm {
            fleet: &self.fleet,
            source,
        };
        let mut asking = Asking {
            failures: 0,
            looks: POLL_LOOKS,
        };
        let mut misses = 0;
        let mut is_waiting = false;
        loop {
            let forge = self.forge();
            let Some(jobs) = forge.job_acquisition().filter(|_| self.needs_named_job()) else {
                return Ok(None);
            };
            let is_up = self.is_up(&mut misses).await?;
            // Nothing takes a claim back, so there is none for an instance that somebody removes.
            self.check()?;
            if is_up {
                let answer = jobs.acquire_job(self.id.as_str(), Some(labels)).await;
                if let Some(job) = asking.note(self, &*forge, answer, &alarm) {
                    // First of all, for whoever comes after a crash.
                    self.enter(VmPhase::Registering);
                    self.info(&format!("registering for job {}", job.job_id));
                    return Ok(Some(Claim { forge, job }));
                }
            }
            if !is_waiting {
                is_waiting = true;
                self.wait_for_job();
            }
            let pause = self.fleet.parts.timings.watch * asking.looks;
            self.wait_until(Instant::now() + pause).await?;
        }
    }

    /// Whether the runner of this instance must not be able to take more than one job that is named to it.
    fn needs_named_job(&self) -> bool {
        let settings = self.fleet.parts.settings.account(self.forge.account().as_str());
        let is_strict_account = settings.is_some_and(|account| account.isolation == IsolationMode::Strict);
        is_strict_account || runtime_of(&self.record) != RuntimeId::Host && is_strict(&self.record)
    }

    /// Whether the instance runs, so that it can use a job. One that is gone several times in a row is lost.
    async fn is_up(&self, misses: &mut u32) -> Result<bool, LifecycleError> {
        match self.runtime().state(&self.id).await {
            Ok(InstanceState::Running) => {
                *misses = 0;
                Ok(true)
            }
            Ok(InstanceState::Stopped | InstanceState::Gone) => {
                *misses += 1;
                if *misses >= self.fleet.parts.timings.liveness_misses {
                    let problem = self.fleet.redacted("the instance stopped while waiting");
                    return Err(ForgeError::registration_failed(&self.id, problem).into());
                }
                Ok(false)
            }
            Err(error) => {
                self.warn(&format!("could not check whether the instance is alive: {error}"));
                Ok(false)
            }
        }
    }

    /// Shows the instance as an idle one.
    fn wait_for_job(&self) {
        let name = self.forge().name();
        self.info(&format!("waiting for a {name} job to register for"));
        self.fleet.update(&self.id, |record| {
            if record.phase.is_active() {
                record.phase = VmPhase::Ready;
                record.awaiting_job = Some(true);
            }
        });
    }
}
