//! One instance from its start to the end of its job. `FleetLifecycle.swift`.

mod claim;
mod follow;
mod guest;
mod held;
mod leavers;
mod lookups;
mod pushed;
mod register;
mod verdict;
mod warm;
mod watch;

use std::fmt::Display;
use std::future::Future;
use std::sync::Arc;

use kinhin_core::telemetry::Phase;
use kinhin_domain::{Forge, InstanceId, IsolationMode, RepoRoute, Runtime, RuntimeId, VmPhase, VmRecord};
use tokio::time::{Instant, sleep_until};
use tokio_util::sync::CancellationToken;

use crate::error::LifecycleError;
use crate::fleet::{Fleet, Life, supervised};
use crate::isolation::{is_strict, runner_names, runtime_of};
use crate::lock::lock;
use crate::reconcile::forget_jobs;

/// Why an instance that ran its jobs is removed.
pub(crate) const FINISHED: &str = "jobs finished";

/// Where a lifecycle begins.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Entry {
    /// The instance does not exist yet, and waits for its turn.
    New,
    /// It waited in the warm pool, booted, and a job has claimed it.
    Claimed,
    /// It was found after a restart and has no runner on its forge.
    Found,
    /// Its runner is registered.
    Registered,
}

/// Drives one instance.
struct Worker {
    fleet: Arc<Fleet>,
    id: InstanceId,
    record: VmRecord,
    /// The forge the account had when this began. Use [`Worker::forge`].
    forge: Arc<dyn Forge>,
    cancel: CancellationToken,
}

impl Fleet {
    /// Drives the instance of `record`, which nothing else does, until it can be removed, and has it removed. Does
    /// nothing when a client has it deleted already.
    pub(crate) fn drive(self: &Arc<Self>, id: InstanceId, record: VmRecord, forge: Arc<dyn Forge>, entry: Entry) {
        self.begin_trace(&record);
        let (fleet, name) = (Arc::clone(self), id.clone());
        self.follow_life(id, |cancel| async move {
            let worker = Worker {
                fleet,
                id: name,
                record,
                forge,
                cancel,
            };
            worker.run(entry).await
        });
    }

    /// Runs `work`, the lifecycle of `id`, in a task of its own, and has the instance removed after it.
    fn follow_life<F>(self: &Arc<Self>, id: InstanceId, work: impl FnOnce(CancellationToken) -> F)
    where
        F: Future<Output = Result<String, LifecycleError>> + Send + 'static,
    {
        let life = Life {
            cancel: lock(&self.run).child_token(),
            ended: CancellationToken::new(),
        };
        lock(&self.lifecycles).insert(id.clone(), life.clone());
        // Looked up only now: a teardown that begins after this finds the lifecycle, and one that began before is seen
        // here.
        let is_deleted = |record: VmRecord| record.phase == VmPhase::Deleting;
        if self.store.get(id.as_str()).is_none_or(is_deleted) || lock(&self.teardowns).contains(&id) {
            lock(&self.lifecycles).remove(&id);
            life.ended.cancel();
            return;
        }
        let (fleet, work) = (Arc::clone(self), work(life.cancel.clone()));
        self.tasks.spawn(async move {
            let result = supervised(&fleet.tasks, work).await;
            let result = result
                .map_err(|panic| panic.to_string())
                .and_then(|ended| ended.map_err(|error| error.to_string()));
            fleet.live_logs.forget(&id);
            fleet.conclude(&id, result, &life.cancel);
            lock(&fleet.lifecycles).remove(&id);
            // From here on a teardown may touch the instance.
            life.ended.cancel();
        });
    }

    /// Has the instance removed for the reason its lifecycle ended with, or marks it as failed. One that was cancelled is
    /// left to whoever did that.
    fn conclude(self: &Arc<Self>, id: &InstanceId, result: Result<String, String>, cancel: &CancellationToken) {
        match result {
            _ if cancel.is_cancelled() => self.info(id.as_str(), "lifecycle cancelled"),
            Ok(reason) => {
                self.jobs_over(id, reason == FINISHED);
                self.schedule_teardown_after(id, reason, forget_jobs);
            }
            Err(problem) => {
                self.count_failure(id.as_str(), &problem, Phase::Registration);
                self.error(id.as_str(), &format!("lifecycle failed: {problem}"));
                self.run_lost(id, &format!("The instance could not start the runner: {problem}"));
                let problem = self.redacted(&problem);
                self.update(id, |record| {
                    record.phase = VmPhase::Failed;
                    record.error = Some(problem);
                });
            }
        }
    }

    /// Makes the instance of `record`, or starts the one that is there, and waits until it answers.
    async fn boot(
        self: &Arc<Self>,
        id: &InstanceId,
        record: &VmRecord,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, LifecycleError> {
        let runtime = self.runtime_of(record);
        self.enter(id, VmPhase::Cloning);
        self.timed(Phase::Provision, id, Some(cancel), runtime.provision(id, route, cancel))
            .await?;
        self.enter(id, VmPhase::Booting);
        let ready = runtime.await_ready(id, self.parts.settings.boot_timeout, cancel);
        let ip = self.timed(Phase::BootReady, id, Some(cancel), ready).await?;
        self.update(id, |record| record.ip.clone_from(&ip));
        self.info(id.as_str(), "instance ready");
        Ok(ip)
    }

    /// Moves the record of `id` on, unless someone removes the instance already. An instance that was busy and is not any
    /// more shows no job: the next look at the running ones can be minutes away.
    fn enter(self: &Arc<Self>, id: &InstanceId, phase: VmPhase) {
        // Before the record says it: whoever sees a busy instance finds its job, which can be over a moment later.
        let old = self.store.get(id.as_str()).map(|record| record.phase);
        let old = old.filter(|old| old.is_active() && *old != phase);
        if old.is_some() && phase == VmPhase::Busy {
            self.job_began(id);
        }
        if old == Some(VmPhase::Busy) {
            self.jobs_ended(id);
        }
        self.update(id, |record| {
            if record.phase.is_active() {
                if record.phase == VmPhase::Busy && phase != VmPhase::Busy {
                    forget_jobs(record);
                }
                record.phase = phase;
                record.awaiting_job = None;
            }
        });
    }

    /// The runners of the instance of `record`.
    pub(crate) fn runner_names(&self, record: &VmRecord) -> Vec<String> {
        runner_names(record, self.runners_like(record))
    }
}

impl Worker {
    /// Returns why the instance is to be removed.
    async fn run(self, entry: Entry) -> Result<String, LifecycleError> {
        let mut address = self.record.ip.clone();
        if entry != Entry::Registered {
            if entry == Entry::New {
                let turn = self.fleet.pacer.take();
                self.wait_until(turn).await?;
            }
            if entry != Entry::Claimed {
                address = self
                    .fleet
                    .boot(&self.id, &self.record, &self.route().await, &self.cancel)
                    .await?;
            }
            self.fleet.follow_new(&self.id);
            self.register(address.as_deref()).await?;
            if !self.begin_run() {
                self.enter(VmPhase::Ready);
            }
        }
        self.watch_and_follow(address.as_deref()).await
    }

    /// The forge of the account. After a new token that is another one than at the start, whose token may not work any
    /// more.
    fn forge(&self) -> Arc<dyn Forge> {
        let attached = self.fleet.forge(self.forge.account().as_str());
        attached.unwrap_or(Arc::clone(&self.forge))
    }

    /// [`Fleet::timed`] for this instance.
    async fn timed<T, E: Display>(&self, phase: Phase, work: impl Future<Output = Result<T, E>>) -> Result<T, E> {
        self.fleet.timed(phase, &self.id, Some(&self.cancel), work).await
    }

    fn runtime(&self) -> &Arc<dyn Runtime> {
        self.fleet.runtime_of(&self.record)
    }

    /// Whether the forge removes this instance's runner after one job.
    fn is_one_job(&self) -> bool {
        let is_strict = if runtime_of(&self.record) == RuntimeId::Host {
            self.has_strict_account()
        } else {
            is_strict(&self.record)
        };
        self.forge.removes_one_job_runners() && is_strict
    }

    /// Whether the account of this instance is strict, whatever the instance is.
    fn has_strict_account(&self) -> bool {
        let settings = self.fleet.parts.settings.account(self.forge.account().as_str());
        settings.is_some_and(|account| account.isolation == IsolationMode::Strict)
    }

    /// [`Fleet::enter`] for this instance.
    fn enter(&self, phase: VmPhase) {
        self.fleet.enter(&self.id, phase);
    }

    fn check(&self) -> Result<(), LifecycleError> {
        if self.cancel.is_cancelled() {
            Err(LifecycleError::Cancelled)
        } else {
            Ok(())
        }
    }

    async fn wait_until(&self, moment: Instant) -> Result<(), LifecycleError> {
        let waited = self.cancel.run_until_cancelled(sleep_until(moment)).await;
        waited.ok_or(LifecycleError::Cancelled)
    }

    fn info(&self, text: &str) {
        self.fleet.info(self.id.as_str(), text);
    }

    fn warn(&self, text: &str) {
        self.fleet.warn(self.id.as_str(), text);
    }
}
