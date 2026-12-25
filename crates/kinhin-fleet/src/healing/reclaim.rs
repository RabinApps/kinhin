//! Removing the instances an idle fleet can spare. `reclaimIdleInstances` in `FleetEngine+IdleReclaim.swift`.
//!
//! No instance with a job may go. So each forge is asked first about every instance and again right before its own, and
//! its runners are taken off the forge before it is removed: from then on nobody can give them a job.

use std::sync::Arc;

use kinhin_domain::{Forge, InstanceId, VmRecord, counted};
use tokio_util::sync::CancellationToken;

use super::repair::Setback;
use crate::fleet::Fleet;
use crate::isolation::instance_of_runner;
use crate::lock::lock;
use crate::warm::is_pooled;

/// Why the engine removes them.
const REASON: &str = "healing: the fleet stayed idle past healing.idle_grace";

/// What became of one instance.
enum Reclaimed {
    Removed,
    /// It is still there.
    Kept,
    /// The fleet has work again.
    Taken,
}

impl Fleet {
    pub(super) async fn reclaim(self: &Arc<Self>, run: &CancellationToken) -> Result<String, Setback> {
        if !self.is_idle(true) {
            let reason = "the fleet is busy; nothing reclaimed (retried after the cooldown)";
            return Err(Setback::Deferred(reason.to_owned()));
        }
        let candidates = self.reclaimable();
        let mut is_taken = false;
        for (id, record) in &candidates {
            is_taken = is_taken || !(is_pooled(record) || self.is_still_idle(id, record).await);
        }
        let (mut removed, mut kept) = (Vec::new(), None);
        for (id, _) in &candidates {
            if kept.is_some() || is_taken {
                break;
            }
            match self.reclaim_one(id, run).await {
                Reclaimed::Removed => removed.push(id.as_str()),
                Reclaimed::Kept => kept = Some(id),
                Reclaimed::Taken => is_taken = true,
            }
        }
        if !removed.is_empty() {
            self.wake.notify_one();
        }
        let count = removed.len();
        let instances = counted(count, "idle instance", "idle instances");
        if let Some(id) = kept {
            let problem = format!("could not remove {id}; removed {instances}");
            return Err(Setback::Failed(problem));
        }
        match (count, is_taken) {
            (0, true) => Err(taken()),
            (0, false) => Ok("no idle instances to reclaim".to_owned()),
            (_, true) => Ok(format!(
                "reclaimed {instances}: {}; the fleet has work again, so the rest was left in place",
                removed.join(", ")
            )),
            (_, false) => Ok(format!("reclaimed {instances}: {}", removed.join(", "))),
        }
    }

    async fn reclaim_one(self: &Arc<Self>, id: &InstanceId, run: &CancellationToken) -> Reclaimed {
        let record = self.store.get(id.as_str()).filter(|_| !run.is_cancelled());
        let record = record.filter(|_| self.is_idle(false));
        // No forge knows a warm VM, so only the engine could give it a job.
        if record.is_some() && self.give_back_warm(id) {
            return self.remove_reclaimed(id).await;
        }
        let served = record.and_then(|record| {
            let forge = record.platform.as_deref().and_then(|account| self.forge(account));
            forge.map(|forge| (record, forge))
        });
        let Some((record, forge)) = served else {
            return Reclaimed::Taken;
        };
        match self.unregister(id, &record, &*forge).await {
            Ok(true) => {}
            Ok(false) => return Reclaimed::Taken,
            Err(problem) => {
                let text = format!("keeping: could not clear its runner registrations ({problem})");
                self.warn(id.as_str(), &text);
                return Reclaimed::Kept;
            }
        }
        self.remove_reclaimed(id).await
    }

    async fn remove_reclaimed(self: &Arc<Self>, id: &InstanceId) -> Reclaimed {
        let mut changes = self.board.changes();
        self.schedule_teardown(id, REASON);
        // Its watch may have seen the runners go and begun this first, so the end is awaited in a way that fits both.
        while lock(&self.teardowns).contains(id) {
            // The board outlives this.
            let _ = changes.changed().await;
        }
        if self.store.get(id.as_str()).is_some() {
            return Reclaimed::Kept;
        }
        Reclaimed::Removed
    }

    /// Takes the runners of `record`'s instance off `forge`. Returns whether it did: not when one has a job. After the
    /// first one is gone the instance must go too, whatever happens to the others: it would count as ready with a runner
    /// missing.
    async fn unregister(&self, id: &InstanceId, record: &VmRecord, forge: &dyn Forge) -> Result<bool, String> {
        let listed = self.directory.fresh(forge).await.map_err(|error| error.to_string())?;
        // After the list, so that this is the last thing the forge says before the runners go.
        if !self.is_still_idle(id, record).await {
            return Ok(false);
        }
        let own = listed
            .iter()
            .filter(|runner| instance_of_runner(&runner.name) == id.as_str());
        let mut is_first = true;
        for runner in own {
            if let Err(error) = forge.delete_runner(&runner.id).await {
                if is_first {
                    return Err(error.to_string());
                }
                let text = format!("removing: a runner registration could not be cleared ({error})");
                self.warn(id.as_str(), &text);
            }
            is_first = false;
        }
        Ok(true)
    }
}

fn taken() -> Setback {
    Setback::Deferred("a runner took a job during the reclaim; nothing reclaimed".to_owned())
}
