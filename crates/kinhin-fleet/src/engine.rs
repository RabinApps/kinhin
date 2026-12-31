//! The handle on the engine. `FleetEngine+Control.swift`.

mod actions;

use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::Timestamp;
use tokio::sync::{oneshot, watch};
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use crate::error::{EngineError, StartError};
use crate::fleet::{Fleet, supervised};
use crate::lock::lock;
use crate::parts::Parts;
use crate::project_images::ProjectBuild;
use crate::settings::HostPool;
use crate::status::{Alert, AttachedForge, FleetStatus};
use crate::usage::Usage;

/// Runs a fleet: starts instances for the jobs that wait and removes them afterwards.
///
/// Only one engine may look after the instances of a host. Whoever makes one holds the host's lock.
///
/// Dropping the handle stops nothing. End the engine with [`stop`](Self::stop) or [`detach`](Self::detach), which return
/// when every task has ended.
pub struct Engine {
    fleet: Arc<Fleet>,
    /// Held while the engine starts or ends, so that these follow one another. Nothing else is locked for long under it.
    control: tokio::sync::Mutex<()>,
}

impl Engine {
    /// Makes an engine that does nothing yet. Reads `fleet.json`; one that is not readable is moved out of the way and
    /// the status says so.
    ///
    /// # Errors
    /// [`EngineError::Clock`] when the clock of the machine is set to an impossible date.
    pub fn new(parts: Parts) -> Result<Self, EngineError> {
        Ok(Self {
            fleet: Arc::new(Fleet::new(parts)?),
            control: tokio::sync::Mutex::default(),
        })
    }

    /// Attaches the accounts, takes over the instances that are there, and looks after the fleet from then on. An account
    /// that cannot be attached is tried again later. Does nothing when the engine runs already.
    ///
    /// # Errors
    /// [`StartError`] when no account could be attached, or [`stop`](Self::stop) came first. The engine then does nothing.
    pub async fn start(&self) -> Result<(), StartError> {
        self.start_with(Patience::Once).await
    }

    /// Like [`start`](Self::start), but when no account could be attached, it goes on trying by itself, with growing pauses.
    /// The status has the next attempt. [`stop`](Self::stop), [`detach`](Self::detach) and another start end that. Swift
    /// gives up after the first attempt.
    ///
    /// # Errors
    /// Those of the first attempt.
    pub async fn start_or_keep_trying(&self) -> Result<(), StartError> {
        self.start_with(Patience::KeepsTrying).await
    }

    async fn start_with(&self, patience: Patience) -> Result<(), StartError> {
        let _control = self.control.lock().await;
        if self.fleet.board.is_running() {
            return Ok(());
        }
        // Whatever a failed run left has to end first.
        self.end_run().await;
        let run = CancellationToken::new();
        *lock(&self.fleet.run) = run.clone();
        self.fleet.board.change(|status| status.running = true);
        let (started, has_started) = oneshot::channel();
        self.fleet
            .tasks
            .spawn(live(Arc::clone(&self.fleet), run, patience, started));
        if let Ok(result) = has_started.await {
            return result;
        }
        // The task broke down. It still has to say so in the status.
        self.fleet.drain().await;
        Err(StartError::Failed)
    }

    /// Ends the engine and removes every instance, busy or not. What cannot be removed keeps its record, and the next
    /// start tries again. Returns when all of that is done.
    pub async fn stop(&self) {
        self.end("stopping fleet engine", true).await;
    }

    /// Ends the engine and leaves the instances alone, for another engine to take over.
    pub async fn detach(&self) {
        self.end("detaching from the fleet", false).await;
    }

    /// Starts no new instance until [`resume`](Self::resume). Jobs that run go on.
    pub fn pause(&self) {
        self.fleet.board.change(|status| status.paused = true);
        self.fleet.offer_room();
        self.fleet.share_pause();
        self.fleet.info("engine", "paused (no new instances will be started)");
    }

    /// Ends a pause and what [`drain`](Self::drain) began, and looks at the queue at once.
    pub fn resume(&self) {
        self.fleet.board.change(|status| status.paused = false);
        self.fleet.share_pause();
        self.fleet.info("engine", "resumed");
        self.undrain();
    }

    /// Looks at the queue at once instead of at the next turn. During a look, it starts another one after it. An engine that
    /// waits to try its start again tries at once.
    pub fn poll_now(&self) {
        self.fleet.wake.notify_one();
    }

    /// The CPU and memory in use, at most half a minute old. Waits for a new sample when there is none.
    pub async fn usage(&self) -> Usage {
        self.fleet.usage().await
    }

    /// The images for projects that are not there: the one that is made now, and those that could not be made.
    #[must_use]
    pub fn project_builds(&self) -> Vec<ProjectBuild> {
        self.fleet.project_builds()
    }

    /// The fleet as it is now.
    #[must_use]
    pub fn status(&self) -> FleetStatus {
        let mut status = self.fleet.board.read();
        status.records = self.fleet.store.all();
        status.healing = self.fleet.healing_status(false);
        status.draining = self.fleet.hold.is_active(self.fleet.now.clock());
        let attached = self.fleet.forges().into_iter();
        status.forges = attached
            .map(|(account, forge)| AttachedForge {
                account,
                forge: forge.id(),
                attributes_by_repo: forge.attributes_by_repo(),
            })
            .collect();
        let failure = self.fleet.store.failure().map(|failure| Alert {
            source: "store".to_owned(),
            message: self.fleet.redacted(&failure),
        });
        status.alerts.extend(failure);
        status
    }

    /// Counts the changes of [`status`](Self::status), to wait for the next one.
    #[must_use]
    pub fn changes(&self) -> watch::Receiver<u64> {
        self.fleet.board.changes()
    }

    async fn end(&self, text: &str, removes_instances: bool) {
        // Before the lock too: a start that is under way holds it.
        lock(&self.fleet.run).cancel();
        let _control = self.control.lock().await;
        self.fleet.info("engine", text);
        self.end_run().await;
        self.fleet.board.alert("startup", None);
        if removes_instances {
            for (id, _) in self.fleet.records() {
                self.fleet.schedule_teardown(&id, "engine stopped");
            }
            self.fleet.drain().await;
            self.fleet.show_gauges();
            self.fleet.parts.run_stamp.clear();
        }
    }

    /// Ends every task. Teardowns that are under way are finished.
    async fn end_run(&self) {
        lock(&self.fleet.run).cancel();
        self.fleet.drain().await;
        self.fleet.end_listening().await;
        self.fleet.keep_places(0).await;
        lock(&self.fleet.held).clear();
        self.fleet.end_healing();
        self.fleet.end_following();
        self.fleet.end_project_builds();
        self.fleet.board.change(|status| {
            status.running = false;
            status.start_retry_at = None;
        });
        self.fleet.show_gauges();
        self.fleet.show_usage(&Usage::default());
    }
}

/// What a start does when no account could be attached.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Patience {
    Once,
    KeepsTrying,
}

type Started = oneshot::Sender<Result<(), StartError>>;

/// One run of the engine, from its start to its end.
async fn live(fleet: Arc<Fleet>, run: CancellationToken, patience: Patience, started: Started) {
    let work = Arc::clone(&fleet);
    let result = supervised(&fleet.tasks, async move { work.live(&run, patience, started).await }).await;
    if let Err(panic) = result {
        let problem = format!("the engine failed: {panic}");
        fleet.error("engine", &problem);
        fleet.board.alert("startup", Some(problem));
    }
    fleet.board.change(|status| {
        status.running = false;
        status.start_retry_at = None;
    });
}

impl Fleet {
    async fn live(self: &Arc<Self>, run: &CancellationToken, patience: Patience, started: Started) {
        for note in &self.parts.settings.notes {
            self.warn("engine", note);
        }
        lock(&self.forges).clear();
        let result = self.launch(run).await;
        let mut has_started = result.is_ok();
        let no_forge = matches!(result, Err(StartError::NoForge(_)));
        let tries_again = patience == Patience::KeepsTrying && no_forge;
        let first = self.parts.timings.retry;
        if !has_started {
            let next = tries_again.then(|| self.after(first));
            self.board.change(|status| {
                status.running = false;
                status.start_retry_at = next;
            });
        }
        // Nobody listens when the caller gave up waiting; the engine runs all the same.
        let _ = started.send(result);
        if tries_again {
            has_started = self.keep_trying(run, first).await;
        }
        if has_started {
            self.tasks.spawn(Arc::clone(self).heal(run.clone()));
            self.tasks.spawn(Arc::clone(self).follow_images(run.clone()));
            self.reconcile(run).await;
        }
    }

    /// Tries the start again after `wait`, and then after twice as long each time, until it works or `run` is cancelled.
    /// Returns whether it worked.
    async fn keep_trying(self: &Arc<Self>, run: &CancellationToken, mut wait: Duration) -> bool {
        loop {
            let text = format!("the fleet did not start; trying again in {}s", wait.as_secs());
            self.info("engine", &text);
            tokio::select! {
                () = run.cancelled() => return false,
                () = self.wake.notified() => {}
                () = sleep(wait) => {}
            }
            if self.launch(run).await.is_ok() {
                return true;
            }
            wait = wait.saturating_mul(2).min(self.parts.timings.max_retry);
            let next = self.after(wait);
            self.board.change(|status| status.start_retry_at = Some(next));
        }
    }

    /// The date in `wait`.
    fn after(&self, wait: Duration) -> Timestamp {
        let now = self.now.clock().wall();
        now.checked_add(wait).unwrap_or(now).into()
    }

    /// One attempt to start.
    async fn launch(self: &Arc<Self>, run: &CancellationToken) -> Result<(), StartError> {
        self.attach_accounts().await;
        if run.is_cancelled() {
            return Err(StartError::Stopped);
        }
        let forges = self.forges();
        if forges.is_empty() {
            let last = self.board.read().last_error().map(str::to_owned);
            let problem =
                last.unwrap_or_else(|| "no forge configured — declare at least one accounts: entry".to_owned());
            self.error("engine", &format!("startup blocked: {problem}"));
            self.board.alert("startup", Some(problem.clone()));
            return Err(StartError::NoForge(problem));
        }
        self.board.alert("startup", None);
        self.board.change(|status| {
            status.running = true;
            status.start_retry_at = None;
        });
        self.show_refusals();
        let pool = self.parts.settings.host.as_ref();
        let refusal = pool.and_then(HostPool::refusal);
        if let Some(refusal) = &refusal {
            self.warn("engine", refusal);
        }
        self.board.alert("host-sandbox", refusal);
        let served = forges.into_keys().collect::<Vec<_>>().join(" + ");
        let capacity = self.parts.settings.bounds.capacity;
        self.info(
            "engine",
            &format!("starting fleet engine for {served} (capacity cap: {capacity})"),
        );
        // Another engine may have written the file since this one read it.
        if let Some(set_aside) = self.store.reload() {
            self.board.alert("store:fleet", Some(set_aside.message()));
        }
        // From here on instances of this fleet may run.
        self.parts.run_stamp.mark();
        self.recover().await;
        Ok(())
    }
}
