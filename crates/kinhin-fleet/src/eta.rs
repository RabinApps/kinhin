//! The estimates of how long jobs take, and the history they rest on. `FleetEngine+ETA.swift`.
//!
//! What the numbers mean is in [`kinhin_plan::eta`]. Here the finished jobs are recorded, and the history and the state of
//! the fleet are handed to it. Without `eta: {enabled: true}` nothing is recorded and no file is made.

mod estimates;
mod record;
mod store;

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use kinhin_domain::{InstanceId, Timestamp};
use tokio::task::JoinError;
use tokio_util::task::TaskTracker;

pub use estimates::EtaStatus;
use record::{Followed, Recorded};
pub use store::StoreError;
use store::{JobTiming, Store, Window};

use crate::fleet::Fleet;
use crate::lock::lock;

/// Seconds in a day.
const DAY: f64 = 86_400.0;
/// How long to wait for another program that has the history open, such as someone's `sqlite3`. Only one engine uses it.
const PATIENCE: Duration = Duration::from_secs(2);

/// Why the history could not be used.
#[derive(Debug, thiserror::Error)]
pub enum EtaError {
    /// The file could not be read or written.
    #[error(transparent)]
    Store(#[from] StoreError),
    /// The work on it broke down.
    #[error("could not use the eta store: {0}")]
    Failed(#[from] JoinError),
}

/// What the engine keeps for the estimates. Each lock is a leaf, held to read or change what it guards.
pub(crate) struct Eta {
    settings: kinhin_config::Eta,
    store: Arc<Store>,
    recorded: Mutex<Recorded>,
    /// The instances that have or had a job.
    followed: Mutex<BTreeMap<InstanceId, Followed>>,
    /// Why the history could not be used last time. Clients ask every few seconds, and the log needs it once.
    problem: Mutex<Option<String>>,
}

impl Eta {
    pub(crate) fn new(settings: &kinhin_config::Eta, file: PathBuf) -> Self {
        Self {
            settings: settings.clone(),
            store: Arc::new(Store::new(file, PATIENCE)),
            recorded: Mutex::default(),
            followed: Mutex::default(),
            problem: Mutex::default(),
        }
    }

    fn lookback_days(&self) -> u32 {
        u32::try_from(self.settings.lookback_days).unwrap_or(u32::MAX)
    }

    /// The most jobs that are kept.
    fn most(&self) -> usize {
        usize::try_from(self.settings.max_samples).unwrap_or(usize::MAX)
    }

    /// The fewest jobs an estimate rests on.
    fn fewest(&self) -> usize {
        usize::try_from(self.settings.min_samples).unwrap_or(usize::MAX)
    }

    fn window(&self, now: Timestamp) -> Window {
        Window {
            since: now.unix_seconds() - f64::from(self.lookback_days()) * DAY,
            most: self.settings.max_samples,
        }
    }
}

/// Runs `work` where it may block.
async fn blocking<T: Send + 'static>(
    tasks: &TaskTracker,
    work: impl FnOnce() -> Result<T, StoreError> + Send + 'static,
) -> Result<T, EtaError> {
    match tasks.spawn_blocking(work).await {
        Ok(done) => done.map_err(EtaError::from),
        Err(panic) => Err(panic.into()),
    }
}

impl Fleet {
    /// Works on the history with `work`, which gets the time and which jobs count.
    async fn with_history<T: Send + 'static>(
        &self,
        work: impl FnOnce(&Store, Window, Timestamp) -> Result<T, StoreError> + Send + 'static,
    ) -> Result<T, EtaError> {
        let now = self.now.get();
        let (store, window) = (Arc::clone(&self.eta.store), self.eta.window(now));
        blocking(&self.tasks, move || work(&store, window, now)).await
    }

    /// The same for work that nobody waits for: a failure is logged, once until it changes or ends.
    async fn try_history<T: Send + 'static>(
        &self,
        work: impl FnOnce(&Store, Window, Timestamp) -> Result<T, StoreError> + Send + 'static,
    ) -> Option<T> {
        let done = self.with_history(work).await;
        let problem = done.as_ref().err().map(ToString::to_string);
        let is_new = {
            let mut last = lock(&self.eta.problem);
            let is_new = *last != problem;
            last.clone_from(&problem);
            is_new
        };
        if let Some(problem) = problem.filter(|_| is_new) {
            self.warn("eta", &problem);
        }
        done.ok()
    }

    /// Removes everything from the history.
    pub(crate) async fn eta_clear(&self) -> Result<(), EtaError> {
        if !self.eta.settings.enabled {
            return Ok(());
        }
        self.with_history(|store, _, _| store.clear()).await
    }

    /// Adds to the history what this engine recorded and what the forges list, as far as it is missing there. Returns
    /// whether there is any job at all; without one nothing changes. A forge that fails is left out.
    pub(crate) async fn eta_rebuild(&self) -> Result<bool, EtaError> {
        if !self.eta.settings.enabled {
            return Ok(false);
        }
        // The forges first: the jobs that finish meanwhile are then recorded or stored.
        let listed = self.finished_on_forges().await;
        let mut found = lock(&self.eta.recorded).all();
        found.extend(listed);
        self.with_history(move |store, window, now| store.rebuild(&found, window, now))
            .await
    }

    async fn finished_on_forges(&self) -> Vec<JobTiming> {
        let now = self.now.get();
        // No date is out of reach that is a year before one that is not.
        let since = Timestamp::from_unix_seconds(self.eta.window(now).since).unwrap_or(now);
        let most = self.eta.most();
        let question = |forge: Arc<dyn kinhin_domain::Forge>| async move {
            match forge.history() {
                Some(history) => history.finished_jobs(since, most).await,
                None => Ok(None),
            }
        };
        let answers = self.ask(&self.forges(), question).await;
        let mut found = Vec::new();
        for (account, answer) in answers {
            match answer {
                Ok(jobs) => {
                    let jobs = jobs.into_iter().flatten();
                    found.extend(jobs.filter_map(|job| JobTiming::from_history(&account, job)));
                }
                Err(problem) => {
                    let text = format!("could not read finished jobs from {account}: {problem}");
                    self.warn("eta", &text);
                }
            }
        }
        found
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Swift has no such case: nothing there can break down.
    #[tokio::test]
    async fn work_that_breaks_down_is_an_error() {
        let work = || -> Result<(), StoreError> { std::panic::resume_unwind(Box::new("broken")) };
        let error = blocking(&TaskTracker::new(), work).await.unwrap_err();
        assert!(error.to_string().starts_with("could not use the eta store: task "));
    }
}
