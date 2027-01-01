//! Who takes the place of an instance that has done its work. The planning part of `FleetLifecycle+GuestJobs.swift`.

use kinhin_domain::VmRecord;
use kinhin_plan::scale::Plan;

use super::demand::Demand;
use super::scale::pool_of;
use crate::fleet::Fleet;
use crate::isolation::{pool_name, runtime_of};

/// What replaces an instance.
pub(crate) enum Replacement {
    /// There are others for the same jobs, with these runners.
    Started(Vec<String>),
    /// The fleet will start one.
    Coming,
    /// Nothing does: no floor asks for it, or there is no room.
    None,
}

impl Fleet {
    /// Whether no new instance is started: during a pause, and while a restart is waited for.
    pub(crate) fn is_held_back(&self) -> bool {
        self.board.is_paused() || self.hold.is_active(self.now.clock())
    }

    /// What replaces the instance of `record`, which is retiring. Nothing but its account, its runtime and its
    /// container pool or image tells the instances of this engine apart.
    pub(crate) fn replacement(&self, record: &VmRecord) -> Replacement {
        let mut input = self.plan_input(&Demand::default());
        let runtime = runtime_of(record);
        let others = input.records.iter().filter(|other| {
            other.id != record.id
                && other.phase.is_active()
                && other.retiring != Some(true)
                // Its runner is for one job.
                && other.requested.is_none()
                && other.platform == record.platform
                && runtime_of(other) == runtime
                && pool_name(other) == pool_name(record)
        });
        let names: Vec<_> = others.flat_map(|other| self.runner_names(other)).collect();
        if !names.is_empty() {
            return Replacement::Started(names);
        }
        input
            .attached
            .retain(|account| Some(account) == record.platform.as_ref());
        // A runtime on which nothing started lately gets its instances later.
        let is_later = input.held_runtimes.contains(&runtime);
        if is_later
            || Plan::make(&input)
                .slots
                .iter()
                .any(|slot| slot.runtime == runtime && pool_of(slot) == pool_name(record))
        {
            Replacement::Coming
        } else {
            Replacement::None
        }
    }
}
