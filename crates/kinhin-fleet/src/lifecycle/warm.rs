//! A VM of the warm pool: booted before there is a job for it, and unknown to every forge until then. The part of
//! `runLifecycleBody` in `FleetLifecycle.swift` about it.

use std::sync::Arc;

use kinhin_domain::{Forge, InstanceId, InstanceState, VmPhase, VmRecord};
use tokio::time::{Instant, sleep_until};
use tokio_util::sync::CancellationToken;

use super::{Entry, Worker};
use crate::error::LifecycleError;
use crate::fleet::Fleet;

/// How the wait of a warm VM ended.
enum Wait {
    /// A job of the account with this forge claimed it.
    Claimed(Box<VmRecord>, Arc<dyn Forge>),
    /// It does not run any more. Swift finds out when a job claims it.
    Lost,
}

impl Fleet {
    /// Makes the VM of `record` for the warm pool, and drives it from its boot to the end of the job that claims it.
    pub(crate) fn drive_warm(self: &Arc<Self>, id: InstanceId, record: VmRecord) {
        self.begin_trace(&record);
        let (fleet, name) = (Arc::clone(self), id.clone());
        self.follow_life(id, |cancel| fleet.run_warm(name, record, cancel));
    }

    async fn run_warm(
        self: Arc<Self>,
        id: InstanceId,
        record: VmRecord,
        cancel: CancellationToken,
    ) -> Result<String, LifecycleError> {
        let turn = sleep_until(self.pacer.take());
        let turn = cancel.run_until_cancelled(turn).await;
        turn.ok_or(LifecycleError::Cancelled)?;
        self.note_version(&id, &record).await;
        let route = self.parts.settings.route_of(&record);
        self.boot(&id, &record, &route, &cancel).await?;
        self.enter(&id, VmPhase::Warm);
        self.info(id.as_str(), "warm: it waits for a job");
        let wait = cancel.run_until_cancelled(self.wait_for_claim(&id, &record)).await;
        let (record, forge) = match wait.ok_or(LifecycleError::Cancelled)? {
            Wait::Claimed(record, forge) => (*record, forge),
            Wait::Lost => return Ok("the warm VM no longer runs".to_owned()),
        };
        let worker = Worker {
            fleet: self,
            id,
            record,
            forge,
            cancel,
        };
        worker.run(Entry::Claimed).await
    }

    /// Waits until the record of `id` says that a job has claimed it. Nobody else watches the VM meanwhile.
    async fn wait_for_claim(&self, id: &InstanceId, record: &VmRecord) -> Wait {
        let timings = &self.parts.timings;
        let mut changes = self.board.changes();
        let (mut next_look, mut misses) = (Instant::now() + timings.liveness, 0);
        loop {
            // Before the look, so that no change after it is missed.
            changes.mark_unchanged();
            let claimed = self.store.get(id.as_str()).and_then(|record| {
                let forge = record.platform.as_deref().and_then(|account| self.forge(account));
                forge.map(|forge| Wait::Claimed(Box::new(record), forge))
            });
            if let Some(claimed) = claimed {
                return claimed;
            }
            tokio::select! {
                // The board outlives this.
                _ = changes.changed() => {}
                () = sleep_until(next_look) => {
                    let state = self.runtime_of(record).state(id).await;
                    // One that cannot be asked proves nothing.
                    let is_missed = matches!(state, Ok(InstanceState::Stopped | InstanceState::Gone));
                    misses = if is_missed { misses + 1 } else { 0 };
                    if misses >= timings.liveness_misses {
                        return Wait::Lost;
                    }
                    next_look = Instant::now() + timings.liveness;
                }
            }
        }
    }
}
