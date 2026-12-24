//! The handle on the engine. `FleetEngine+Control.swift`.

mod actions;

use std::sync::Arc;

use tokio::sync::{oneshot, watch};
use tokio_util::sync::CancellationToken;

use crate::error::{EngineError, StartError};
use crate::fleet::{Fleet, supervised};
use crate::lock::lock;
use crate::parts::Parts;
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
        self.fleet.tasks.spawn(live(Arc::clone(&self.fleet), run, started));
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
        self.fleet.info("engine", "paused (no new instances will be started)");
    }

    /// Ends a pause and what [`drain`](Self::drain) began, and looks at the queue at once.
    pub fn resume(&self) {
        self.fleet.board.change(|status| status.paused = false);
        self.fleet.info("engine", "resumed");
        self.undrain();
    }

    /// Looks at the queue at once instead of at the next turn. During a look, it starts another one after it.
    pub fn poll_now(&self) {
        self.fleet.wake.notify_one();
    }

    /// The CPU and memory in use, at most half a minute old. Waits for a new sample when there is none.
    pub async fn usage(&self) -> Usage {
        self.fleet.usage().await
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
        lock(&self.fleet.held).clear();
        self.fleet.end_healing();
        self.fleet.end_following();
        self.fleet.board.change(|status| status.running = false);
        self.fleet.show_gauges();
        self.fleet.show_usage(&Usage::default());
    }
}

type Started = oneshot::Sender<Result<(), StartError>>;

/// One run of the engine, from its start to its end.
async fn live(fleet: Arc<Fleet>, run: CancellationToken, started: Started) {
    let work = Arc::clone(&fleet);
    let result = supervised(&fleet.tasks, async move { work.live(&run, started).await }).await;
    if let Err(panic) = result {
        let problem = format!("the engine failed: {panic}");
        fleet.error("engine", &problem);
        fleet.board.alert("startup", Some(problem));
    }
    fleet.board.change(|status| status.running = false);
}

impl Fleet {
    async fn live(self: &Arc<Self>, run: &CancellationToken, started: Started) {
        let result = self.launch(run).await;
        let has_started = result.is_ok();
        if !has_started {
            self.board.change(|status| status.running = false);
        }
        // Nobody listens when the caller gave up waiting; the engine runs all the same.
        let _ = started.send(result);
        if has_started {
            self.tasks.spawn(Arc::clone(self).heal(run.clone()));
            self.tasks.spawn(Arc::clone(self).follow_image(run.clone()));
            self.reconcile(run).await;
        }
    }

    async fn launch(self: &Arc<Self>, run: &CancellationToken) -> Result<(), StartError> {
        for note in &self.parts.settings.notes {
            self.warn("engine", note);
        }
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

    /// Shows which accounts get no runner.
    fn show_refusals(&self) {
        let accounts = self.parts.settings.accounts.iter();
        let refused: Vec<_> = accounts
            .filter(|account| account.refusal.is_some())
            .map(|account| format!("accounts.{}", account.name()))
            .collect();
        let message = format!(
            "isolation: strict refuses {}; jobs that need strict wait there (kinhin doctor says why; isolation: shared \
             lets them run)",
            refused.join(", ")
        );
        self.board.alert("isolation", (!refused.is_empty()).then_some(message));
    }
}
