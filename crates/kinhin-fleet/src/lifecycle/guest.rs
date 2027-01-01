//! Telling a runner that has worked from one that has only waited, on a forge that never says which runner ran a job
//! (Bitbucket). `FleetLifecycle+GuestJobs.swift`.
//!
//! Such a forge fails a job at once when no runner for it is online. So a runner that nothing has used stays while the
//! fleet's floors ask for it, and one that has worked stays until its replacement is online.

use std::time::Duration;

use kinhin_domain::{GuestJobs, GuestJobsForge, RuntimeId, Secret};
use tokio::time::Instant;

use super::watch::Watched;
use super::{FINISHED, Worker};
use crate::error::LifecycleError;
use crate::isolation::{is_outside, runtime_of};
use crate::reconcile::Replacement;

/// How long reading the log in the instance may take.
const TIMEOUT: Duration = Duration::from_secs(30);
/// What a runtime takes for `kinhin_runtimes::HOST_GUEST_JOBS` where the runner is on this machine. There is no shell for
/// a script.
const HOST_GUEST_JOBS: &str = "kinhin-host-guest-jobs";
/// In looks at a runner: the wait between two questions whether the replacement is there. Each asks the forge, and
/// Bitbucket allows only about 1000 requests an hour.
const PAUSE_LOOKS: u32 = 15;

/// A runner whose job is done.
pub(super) struct Worked {
    since: Instant,
    /// When to ask again whether it is replaced.
    next: Instant,
}

impl Worked {
    /// Whether it is too early to ask again.
    pub(super) fn is_early(&self) -> bool {
        Instant::now() < self.next
    }
}

impl Worker {
    /// What to do with the instance, whose runners have been idle for long enough: the reason to remove it, or `None`
    /// to keep it.
    pub(super) async fn idle(&self, watched: &mut Watched) -> Result<Option<String>, LifecycleError> {
        let forge = self.forge();
        let Some(guest) = forge.guest_jobs() else {
            return Ok(Some(FINISHED.to_owned()));
        };
        let since = if let Some(worked) = &watched.worked {
            worked.since
        } else {
            let jobs = self.read_guest_jobs(guest).await;
            self.check()?;
            // Nobody can tell what a log that cannot be read would say, and a job in a used instance is worse than a new
            // instance.
            if jobs.as_ref().is_some_and(|jobs| !jobs.ran_job) {
                watched.verdict.unanswered();
                return Ok(self.is_surplus().then(|| "scale down: idle and never used".to_owned()));
            }
            if let Some(outcome) = jobs.and_then(|jobs| jobs.last_outcome) {
                self.fleet.job_told(&self.id, outcome);
            }
            Instant::now()
        };
        if !self.awaits_replacement(since).await {
            return Ok(Some(FINISHED.to_owned()));
        }
        let pause = self.fleet.parts.timings.watch * PAUSE_LOOKS;
        watched.worked = Some(Worked {
            since,
            next: Instant::now() + pause,
        });
        Ok(None)
    }

    /// What the runners' log says; `None` when nobody can read it.
    async fn read_guest_jobs(&self, guest: &dyn GuestJobsForge) -> Option<GuestJobs> {
        let script = if runtime_of(&self.record) == RuntimeId::Host || is_outside(&self.record) {
            HOST_GUEST_JOBS.to_owned()
        } else {
            guest.guest_jobs_script(&self.fleet.runner_names(&self.record))
        };
        let script = Secret::new(script);
        let record = self.fleet.store.get(self.id.as_str());
        let ip = record.and_then(|record| record.ip);
        let runtime = self.runtime();
        let result = runtime
            .exec_registration(&self.id, ip.as_deref(), script, TIMEOUT, &self.cancel)
            .await;
        let result = result
            .inspect_err(|error| {
                self.warn(&format!(
                    "could not read the runner's log; treating its job as done: {error}"
                ));
            })
            .ok()?;
        let jobs = guest
            .guest_jobs_from_output(&result.stdout)
            .filter(|_| result.succeeded());
        if jobs.is_none() {
            self.warn("no runner log to read; treating its job as done");
        }
        jobs
    }

    /// Whether nothing asks for the instance, which never had a job.
    fn is_surplus(&self) -> bool {
        self.fleet.is_held_back() || self.fleet.reclaimable().iter().any(|(id, _)| *id == self.id)
    }

    /// Whether the instance, whose job was seen to be done at `since`, stays online until its replacement is. Not when
    /// another runner does its work already, when nothing will replace it, or once a start should long have succeeded.
    async fn awaits_replacement(&self, since: Instant) -> bool {
        // One for the size of a single job has no successor.
        if self.fleet.is_held_back() || self.record.requested.is_some() {
            return false;
        }
        let limit = self.fleet.parts.settings.boot_timeout + self.fleet.parts.timings.registration;
        if since.elapsed() >= limit {
            let text = format!(
                "no replacement came online in {}s; deleting it without one",
                limit.as_secs()
            );
            self.warn(&text);
            return false;
        }
        let mut is_new = false;
        self.fleet.update(&self.id, |record| {
            is_new = record.retiring != Some(true);
            record.retiring = Some(true);
        });
        if is_new {
            // The next pass starts the replacement.
            self.fleet.wake.notify_one();
        }
        match self.fleet.replacement(&self.record) {
            Replacement::Started(names) => !self.is_any_online(&names).await,
            Replacement::Coming => true,
            Replacement::None => false,
        }
    }

    /// Whether the forge shows some runner of `names` online. The list may be the one that raised the question, which is
    /// new. Without a list nobody knows, which is a no.
    async fn is_any_online(&self, names: &[String]) -> bool {
        let forge = self.forge();
        let runners = self.fleet.directory.recent(&*forge).await;
        let runners = runners.unwrap_or_else(|error| {
            self.warn(&format!("{} runner list failed; retrying: {error}", forge.name()));
            Vec::new()
        });
        let mut online = runners.iter().filter(|runner| runner.online);
        online.any(|runner| names.contains(&runner.name))
    }
}
