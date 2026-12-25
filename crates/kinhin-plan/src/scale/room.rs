//! The job slots that are still open in one pass. Ported from `PlacementRoom.swift`.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{RuntimeId, VmPhase};

use super::instance::{Instance, Planned};
use super::member::Member;
use super::{ContainerPools, IdleKey, Input, SlotReason, count};

/// The job slots that are still open: those of the live instances, then those of new ones, as far as the limits of the
/// fleet, of the runtime and of the container pool allow. Jobs claim in turn.
pub struct Room<'a> {
    input: &'a Input,
    instances: Vec<Instance<'a>>,
    /// What no job claimed yet on the live instances.
    free: BTreeMap<IdleKey, i64>,
}

impl<'a> Room<'a> {
    /// The room for `input`, whose demand does not count.
    #[must_use]
    pub fn new(input: &'a Input) -> Self {
        // This pass deletes a stale warm VM, so it is neither a free slot nor in the way.
        let records = input
            .records
            .iter()
            .filter(|record| record.phase.is_active() && !(record.phase == VmPhase::Warm && input.is_stale(record)));
        let instances: Vec<_> = records.map(|record| input.instance(record)).collect();
        let mut free = BTreeMap::new();
        for instance in instances.iter().filter(|instance| instance.phase != VmPhase::Busy) {
            let Member { runtime, name } = instance.member;
            *free.entry(instance.member.to_key()).or_default() += input.jobs_per_instance(runtime, name);
        }
        Self { input, instances, free }
    }

    /// Takes one job slot of `key`; false when there is none.
    pub fn claim(&mut self, key: &'a IdleKey) -> bool {
        if let Some(slots) = self.free.get_mut(key).filter(|slots| **slots > 0) {
            *slots -= 1;
            return true;
        }
        let member = key.member();
        if !self.has_room(member) {
            return false;
        }
        self.instances.push(self.input.started(&Planned {
            account: "",
            member,
            reason: SlotReason::Fleet,
            claim: None,
            waits: false,
        }));
        let others = self.input.jobs_per_instance(member.runtime, member.name) - 1;
        *self.free.entry(key.clone()).or_default() += others;
        true
    }

    /// Whether one more instance of `member` may start.
    fn has_room(&self, member: Member<'_>) -> bool {
        let (input, instances) = (self.input, self.instances.as_slice());
        let is_below_limit = count(instances) < input.bounds.max_runners.min(input.bounds.capacity);
        let fits = match member.runtime {
            RuntimeId::AppleContainer if !input.containers.pools.is_empty() => {
                input.container_pool_fits(input.containers.resolve(Some(member.name)), instances)
            }
            // Swift leaves the limit of macOS to the plan, so there a job can wait for a VM beside a free target.
            RuntimeId::Tart => input.tart_image_fits(member.name, instances, &[]),
            _ => true,
        };
        is_below_limit && fits && !input.headroom(member.runtime, instances, 0).is_empty()
    }
}

impl Input {
    /// Whether an instance of `key` could start if nothing else ran, waited or was held. If not, only another config gives
    /// its jobs a place.
    #[must_use]
    pub fn can_ever_start(&self, key: &IdleKey) -> bool {
        let mut empty = Self {
            containers: ContainerPools {
                demand: BTreeMap::new(),
                unavailable: BTreeSet::new(),
                ..self.containers.clone()
            },
            ..Self::new(self.now, self.default_runtime)
        };
        empty.runtimes.clone_from(&self.runtimes);
        empty.runtime_caps.clone_from(&self.runtime_caps);
        empty.macos_vms.clone_from(&self.macos_vms);
        empty.shapes.clone_from(&self.shapes);
        empty.borrow.clone_from(&self.borrow);
        // The limits of the whole fleet are not those of a pool.
        (empty.bounds.max_runners, empty.bounds.capacity) = (1, 1);
        Room::new(&empty).claim(key)
    }
}
