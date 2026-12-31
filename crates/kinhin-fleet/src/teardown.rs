//! Removing instances. `deleteVMRecord` and `scheduleDelete` in `FleetLifecycle.swift`.

use std::sync::Arc;

use kinhin_core::telemetry::Phase;
use kinhin_domain::{Forge, InstanceId, RuntimeId, VmPhase, VmRecord};
use tokio_util::sync::CancellationToken;

use crate::fleet::{Fleet, supervised};
use crate::isolation::{instance_of_runner, runtime_of};
use crate::lock::lock;

impl Fleet {
    /// Tears `id` down in a task of its own, which runs to its end whatever happens. Its record stays, as `deleting`,
    /// until the instance is gone; the next pass tries again what failed. Does nothing when that is under way
    /// already.
    ///
    /// The answer is cancelled when the teardown has ended, well or not; `None` when nothing was begun here.
    pub(crate) fn schedule_teardown(
        self: &Arc<Self>,
        id: &InstanceId,
        reason: impl Into<String>,
    ) -> Option<CancellationToken> {
        self.schedule_teardown_after(id, reason, |_| ())
    }

    /// The same, with a last `change` of the record. It is one step with the new phase: in between, a late answer about
    /// the running jobs could show one again that has ended.
    pub(crate) fn schedule_teardown_after(
        self: &Arc<Self>,
        id: &InstanceId,
        reason: impl Into<String>,
        change: impl FnOnce(&mut VmRecord),
    ) -> Option<CancellationToken> {
        if !lock(&self.teardowns).insert(id.clone()) {
            return None;
        }
        lock(&self.held).remove(id);
        let reason = reason.into();
        self.info(id.as_str(), &format!("deleting instance ({reason})"));
        if let Some(trace) = self.trace(id.as_str()) {
            trace.leave(&reason);
        }
        self.update(id, |record| {
            change(record);
            record.phase = VmPhase::Deleting;
        });
        self.run_lost(id, &format!("The instance was removed ({reason})."));
        // Unless its lifecycle said that its work is done.
        self.jobs_over(id, false);
        let ended = self.end_lifecycle(id);
        let done = CancellationToken::new();
        let (fleet, id, guard) = (Arc::clone(self), id.clone(), done.clone().drop_guard());
        self.tasks.spawn(async move {
            let _guard = guard;
            let work = Arc::clone(&fleet).tear_down(id.clone(), ended);
            let result = supervised(&fleet.tasks, work).await;
            let result = result.unwrap_or_else(|panic| Err(panic.to_string()));
            fleet.note_teardown(&id, result);
            fleet.free_slot(id.clone()).await;
            lock(&fleet.teardowns).remove(&id);
            fleet.board.touch();
        });
        Some(done)
    }

    /// Cancels the lifecycle of `id`. The answer is cancelled when it has ended; `None` when there is none.
    fn end_lifecycle(&self, id: &InstanceId) -> Option<CancellationToken> {
        lock(&self.lifecycles).get(id).map(|life| {
            life.cancel.cancel();
            life.ended.clone()
        })
    }

    async fn tear_down(self: Arc<Self>, id: InstanceId, ended: Option<CancellationToken>) -> Result<(), String> {
        if let Some(ended) = ended {
            ended.cancelled().await;
        }
        // Nobody closes the semaphore.
        let _slot = self.teardown_slots.acquire().await;
        for forge in self.forges().values() {
            self.remove_runners(&id, &**forge).await;
        }
        // The record stays until the instance is gone.
        let record = self.store.get(id.as_str());
        let runtime = record.map_or(&self.parts.runtime, |record| self.runtime_of(&record));
        let removed = self.timed(Phase::Teardown, &id, None, runtime.teardown(&id)).await;
        removed.map_err(|error| error.to_string())
    }

    /// Removes what is left of `id`'s runners on `forge`. A failure does not keep the instance: the sweep finds the
    /// runner again.
    async fn remove_runners(&self, id: &InstanceId, forge: &dyn Forge) {
        let runners = self.directory.fresh(forge).await.unwrap_or_else(|error| {
            let text = format!("cleaning up stale runner registrations failed: {error}");
            self.warn(id.as_str(), &text);
            Vec::new()
        });
        let own = runners
            .iter()
            .filter(|runner| instance_of_runner(&runner.name) == id.as_str());
        for runner in own {
            if let Err(error) = forge.delete_runner(&runner.id).await {
                let text = format!("deleting runner {} failed: {error}", runner.name);
                self.warn(id.as_str(), &text);
            }
        }
    }

    fn note_teardown(&self, id: &InstanceId, result: Result<(), String>) {
        match result {
            Ok(()) => {
                let record = self.store.get(id.as_str());
                self.store.remove(id.as_str());
                // macOS allows only so many VMs, and the next one may wait for the place of this one.
                if record.is_some_and(|record| runtime_of(&record) == RuntimeId::Tart) {
                    self.wake.notify_one();
                }
                lock(&self.ordered).remove(id);
                self.info(id.as_str(), "instance deleted");
                self.end_trace(id);
            }
            Err(problem) => {
                self.error(id.as_str(), &format!("teardown failed; will retry: {problem}"));
                let problem = self.redacted(&format!("teardown failed: {problem}"));
                self.update(id, |record| record.error = Some(problem));
            }
        }
    }
}
