//! One instance from its start to the end of its job. `FleetLifecycle.swift`.

mod claim;
mod follow;
mod guest;
mod held;
mod leavers;
mod register;
mod verdict;
mod watch;

use std::fmt::Display;
use std::future::Future;
use std::sync::Arc;

use kinhin_core::telemetry::Phase;
use kinhin_domain::{Forge, InstanceId, IsolationMode, Runtime, RuntimeId, VmPhase, VmRecord};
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
        let life = Life {
            cancel: lock(&self.run).child_token(),
            ended: CancellationToken::new(),
        };
        self.begin_trace(&record);
        lock(&self.lifecycles).insert(id.clone(), life.clone());
        // Looked up only now: a teardown that begins after this finds the lifecycle, and one that began before is seen
        // here.
        let is_deleted = |record: VmRecord| record.phase == VmPhase::Deleting;
        if self.store.get(id.as_str()).is_none_or(is_deleted) || lock(&self.teardowns).contains(&id) {
            lock(&self.lifecycles).remove(&id);
            life.ended.cancel();
            return;
        }
        let fleet = Arc::clone(self);
        self.tasks.spawn(async move {
            let worker = Worker {
                fleet: Arc::clone(&fleet),
                id: id.clone(),
                record,
                forge,
                cancel: life.cancel.clone(),
            };
            let result = supervised(&fleet.tasks, async move { worker.run(entry).await }).await;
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
                self.update(id, forget_jobs);
                self.schedule_teardown(id, reason);
            }
            Err(problem) => {
                self.count_failure(id.as_str(), &problem, Phase::Registration);
                self.error(id.as_str(), &format!("lifecycle failed: {problem}"));
                let problem = self.redacted(&problem);
                self.update(id, |record| {
                    record.phase = VmPhase::Failed;
                    record.error = Some(problem);
                });
            }
        }
    }

    /// The runners of the instance of `record`.
    pub(crate) fn runner_names(&self, record: &VmRecord) -> Vec<String> {
        runner_names(record, self.runners_on(runtime_of(record)))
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
            address = self.boot().await?;
            self.fleet.follow_new(&self.id);
            self.register(address.as_deref()).await?;
            self.enter(VmPhase::Ready);
        }
        self.watch_and_follow(address.as_deref()).await
    }

    /// The forge of the account. After a new token that is another one than at the start, whose token may not work any
    /// more.
    fn forge(&self) -> Arc<dyn Forge> {
        let attached = self.fleet.forge(self.forge.account().as_str());
        attached.unwrap_or(Arc::clone(&self.forge))
    }

    /// Makes the instance, or starts the one that is there, and waits until it answers.
    async fn boot(&self) -> Result<Option<String>, LifecycleError> {
        let runtime = self.runtime();
        self.enter(VmPhase::Cloning);
        let route = self.route();
        self.timed(Phase::Provision, runtime.provision(&self.id, &route, &self.cancel))
            .await?;
        self.enter(VmPhase::Booting);
        let timeout = self.fleet.parts.settings.boot_timeout;
        let ready = runtime.await_ready(&self.id, timeout, &self.cancel);
        let ip = self.timed(Phase::BootReady, ready).await?;
        self.fleet.update(&self.id, |record| record.ip.clone_from(&ip));
        self.info("instance ready");
        Ok(ip)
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

    /// Moves the record on, unless someone removes the instance already. An instance that was busy and is not any more
    /// shows no job: the next look at the running ones can be minutes away.
    fn enter(&self, phase: VmPhase) {
        // Before the record says it: whoever sees a busy instance finds its job, which can be over a moment later.
        let old = self.fleet.store.get(self.id.as_str()).map(|record| record.phase);
        let old = old.filter(|old| old.is_active() && *old != phase);
        if old.is_some() && phase == VmPhase::Busy {
            self.fleet.job_began(&self.id);
        }
        if old == Some(VmPhase::Busy) {
            self.fleet.jobs_ended(&self.id);
        }
        self.fleet.update(&self.id, |record| {
            if record.phase.is_active() {
                if record.phase == VmPhase::Busy && phase != VmPhase::Busy {
                    forget_jobs(record);
                }
                record.phase = phase;
                record.awaiting_job = None;
            }
        });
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
