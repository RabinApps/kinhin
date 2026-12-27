//! The room that the fleet shares with tasks. `FleetEngine+SharedSlots.swift`.
//!
//! A task runs in an instance of its own, in this process or in another one. The [`InstanceLedger`] has all of them: the
//! fleet records each instance there, asks before it starts one, and gives an idle one up for a task that waits.
//!
//! Swift does this for VMs and Apple containers only. Here it counts everything that takes a share of the machine, so
//! also Docker containers, where the tasks of this engine run. A runner on the machine itself takes none.

use std::sync::Arc;

use kinhin_domain::{InstanceId, RuntimeId, VmPhase, VmRecord};
use kinhin_runtimes::{Blockage, FLEET_TICKET_PREFIX, InstanceLedger, Lease, LedgerError, SlotLimits};

use crate::fleet::Fleet;
use crate::isolation::runtime_of;
use crate::lock::lock;

/// What the fleet waits for.
#[derive(Debug, Default)]
pub(crate) struct Line {
    /// How many places it has in the line for room.
    places: usize,
    /// Why the last instance did not start, as the log said it.
    why: Option<String>,
}

fn takes_room(record: &VmRecord) -> bool {
    runtime_of(record) != RuntimeId::Host
}

fn has_no_job(record: &VmRecord) -> bool {
    record.job.is_none() && record.running_jobs.is_none()
}

impl Fleet {
    /// Calls `work` with the ledger off the async threads, as its files can make it wait. `None` when that breaks down.
    async fn with_ledger<T: Send + 'static>(
        self: &Arc<Self>,
        work: impl FnOnce(&Self, &InstanceLedger) -> T + Send + 'static,
    ) -> Option<T> {
        let fleet = Arc::clone(self);
        let work = self.tasks.spawn_blocking(move || work(&fleet, &fleet.parts.ledger));
        work.await.ok()
    }

    fn lease_of(&self, record: &VmRecord) -> Lease {
        let runtime = runtime_of(record);
        Lease {
            name: record.id.clone(),
            runtime,
            is_mac_os: runtime == RuntimeId::Tart && self.parts.settings.pool_of(record).is_macos,
            since: record.created_at.timestamp(),
        }
    }

    /// Keeps the ledger in step with the records: also instances that were recovered after a restart are in it, and none
    /// that is gone.
    pub(crate) async fn record_slots(self: &Arc<Self>) {
        self.with_ledger(|fleet, ledger| {
            let held = ledger.held_names();
            let new = |record: &VmRecord| takes_room(record) && !held.contains(&record.id);
            for record in fleet.store.all().iter().filter(|record| new(record)) {
                fleet.note_ledger(ledger.hold(&fleet.lease_of(record)));
            }
            // What an earlier process left.
            let is_gone = |name: &str| fleet.store.get(name).is_none();
            let left = |lease: &Lease| fleet.parts.naming.is_ours(&lease.name) && is_gone(&lease.name);
            fleet.note_ledger(ledger.take_over_dead(left).map(drop));
            // Looked at last: a teardown may have ended since the first line.
            for name in ledger.held_names().iter().filter(|name| is_gone(name)) {
                ledger.release(name);
            }
        })
        .await;
    }

    fn note_ledger(&self, result: Result<(), LedgerError>) {
        if let Err(error) = result {
            self.warn("engine", &error.to_string());
        }
    }

    /// The instance `id` is gone, so its room is free. Does nothing while it still has a record.
    pub(crate) async fn free_slot(self: &Arc<Self>, id: InstanceId) {
        self.with_ledger(move |fleet, ledger| {
            if fleet.store.get(id.as_str()).is_none() {
                ledger.release(id.as_str());
            }
        })
        .await;
    }

    /// Whether the instance of `record` may be made now, beside the tasks. It is in the ledger then. With a `place`, one
    /// that may not keeps that place in the line, which tasks that come later wait behind; a later pass asks again.
    pub(crate) async fn takes_slot(self: &Arc<Self>, record: &VmRecord, place: Option<usize>) -> bool {
        let lease = self.lease_of(record);
        let limits = SlotLimits {
            total: usize::try_from(self.parts.settings.bounds.capacity).unwrap_or(0),
            is_mac_os: lease.is_mac_os,
            total_only_with_tasks: true,
        };
        let ticket = place.map(|place| format!("{FLEET_TICKET_PREFIX}{place}"));
        let asked = self.with_ledger(move |_, ledger| {
            let admitted = ledger.admit(&lease, limits, &[], ticket.as_deref());
            admitted.map_err(|error| error.to_string())
        });
        // Nothing starts without an answer: the room may be taken.
        let why = match asked
            .await
            .unwrap_or_else(|| Err("the instance ledger broke down".to_owned()))
        {
            Ok(None) => return true,
            Ok(Some(blockage)) => blockage.explanation(self.parts.settings.os),
            Err(problem) => problem,
        };
        let is_news = lock(&self.line).why.replace(why.clone()).as_ref() != Some(&why);
        if is_news {
            self.info("engine", &format!("not starting a runner yet: {why}"));
        }
        false
    }

    /// Gives up the places in the line from number `places` on. `0` for a fleet that starts nothing.
    pub(crate) async fn keep_places(self: &Arc<Self>, places: usize) {
        let before = {
            let mut line = lock(&self.line);
            if places == 0 {
                line.why = None;
            }
            std::mem::replace(&mut line.places, places)
        };
        if before > places {
            self.with_ledger(move |_, ledger| ledger.withdraw_fleet_tickets(places))
                .await;
        }
    }

    /// Removes one idle instance when the task that waits the longest cannot start: one of the warm pool, else one whose
    /// forge says that its runner is idle. What replaces it gets in line behind the task, so that instances that are always
    /// there do not keep tasks out for ever. Those with a job end it first.
    pub(crate) async fn yield_to_task(self: &Arc<Self>) {
        // One at a time: the one that goes may make the room. Its teardown ends after its record, once the room is free.
        let is_going = |(_, record): &(InstanceId, VmRecord)| record.phase == VmPhase::Deleting;
        if self.records().iter().any(is_going) || !lock(&self.teardowns).is_empty() {
            return;
        }
        let waiting = self.with_ledger(|fleet, ledger| {
            let first = ledger.first_waiting_task(&[]);
            let first = first.map_err(|error| fleet.note_ledger(Err(error)));
            first.ok().flatten()
        });
        let Some((_, Some(blockage))) = waiting.await.flatten() else {
            return;
        };
        let helps = |record: &VmRecord| match blockage {
            Blockage::MacOs { .. } => self.lease_of(record).is_mac_os,
            Blockage::Total { .. } => takes_room(record),
        };
        let mut records = self.records();
        records.retain(|(_, record)| {
            matches!(record.phase, VmPhase::Warm | VmPhase::Ready) && has_no_job(record) && helps(record)
        });
        records.sort_by_key(|(_, record)| (record.phase != VmPhase::Warm, record.created_at));
        for (id, record) in records {
            if record.phase == VmPhase::Warm || self.may_remove(&id, &record).await {
                self.schedule_teardown(&id, "a task waits for its room");
                return;
            }
        }
    }
}
