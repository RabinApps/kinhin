//! `runtimes.borrow_idle`: Apple container and Docker may use the part of the host that other runtimes leave idle.
//!
//! A borrower gets what the host has left once every other runtime keeps its live and warm instances and, up to its own
//! share, room for its queued jobs and its `min_idle` floors. Nothing is stopped to make room. VMs do not borrow, but
//! their starts must fit in what is really free, so that borrowed room is never handed out twice.

use std::cmp::Reverse;
use std::collections::BTreeMap;

use kinhin_domain::{RuntimeId, VmPhase};

use super::capacity::Headroom;
use super::containers::count_of;
use super::instance::{Instance, count_on};
use super::{Budget, Input, count};

/// What borrowing needs to know of the host.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Borrow {
    /// The host without the reserve.
    pub usable: Budget,
    /// One instance of each runtime. Named container pools have their own shapes.
    pub shapes: BTreeMap<RuntimeId, Budget>,
    /// `docker.max_slots`, which binds a borrowing Docker too. `None` for no limit.
    pub docker_max_slots: Option<i64>,
}

const fn can_borrow(runtime: RuntimeId) -> bool {
    match runtime {
        RuntimeId::AppleContainer | RuntimeId::Docker => true,
        RuntimeId::Tart | RuntimeId::HyperV | RuntimeId::Host => false,
    }
}

impl Input {
    /// The host left for new instances of `runtime` beside `instances`. The warm pool is taken from the records, whatever
    /// `instances` holds of it.
    pub(super) fn free_room(&self, borrow: &Borrow, runtime: RuntimeId, instances: &[Instance<'_>]) -> Budget {
        let borrows = can_borrow(runtime);
        let mut live = instances.to_vec();
        live.retain(|instance| !instance.is_parked());
        let mut parked = self.active_instances();
        parked.retain(Instance::is_parked);
        // A warm VM gives way to a Tart slot, but its room is never borrowed.
        let staying = parked
            .iter()
            .filter(|instance| borrows || instance.phase != VmPhase::Warm);
        let occupied: Vec<Instance<'_>> = live.iter().chain(staying).copied().collect();
        let free = self.host_room(borrow, &occupied);
        if !borrows {
            return free;
        }
        let unmet = self.unmet(&live);
        let kept = |lender: RuntimeId| {
            if lender == RuntimeId::AppleContainer && !self.containers.pools.is_empty() {
                return self.kept_for_container_pools(borrow, &live, &occupied);
            }
            let floored = self.min_idle.keys().map(super::IdleKey::member);
            let floors: i64 = floored
                .filter(|member| member.runtime == lender)
                .map(|member| self.idle_shortfall(member, &live))
                .sum();
            let missing_warm = if lender == RuntimeId::Tart {
                (self.warm.targets.values().sum::<i64>() - count_on(lender, &parked)).max(0)
            } else {
                0
            };
            let wanted = unmet.get(&lender).copied().unwrap_or(0).max(floors) + missing_warm;
            // Never more than the lender's own share holds.
            let share = self.runtime_caps.get(&lender).copied().unwrap_or(0);
            let size = borrow.shapes.get(&lender).copied().unwrap_or_default();
            size * wanted.min(share - count_on(lender, &occupied)).max(0)
        };
        let lenders = self.runtimes.difference(&self.held_runtimes);
        free - lenders
            .filter(|lender| **lender != runtime)
            .map(|lender| kept(*lender))
            .sum()
    }

    /// As [`Input::headroom`], while borrowing: what fits in the free room, within the limits that are not shares.
    pub(super) fn borrowed_headroom(
        &self,
        borrow: &Borrow,
        runtime: RuntimeId,
        instances: &[Instance<'_>],
        reserved: i64,
    ) -> Headroom {
        let Some(shape) = borrow.shapes.get(&runtime) else {
            return Headroom::NONE;
        };
        let fitting = self.free_room(borrow, runtime, instances).count(*shape);
        let limit = match runtime {
            RuntimeId::AppleContainer => None,
            RuntimeId::Docker => borrow.docker_max_slots,
            RuntimeId::Tart | RuntimeId::HyperV | RuntimeId::Host => self.runtime_caps.get(&runtime).copied(),
        };
        let used = count_on(runtime, instances) + reserved;
        Headroom::Instances(limit.map_or(fitting, |limit| Headroom::up_to(limit, used).admit(fitting)))
    }

    /// How many more Tart VMs the host really has room for beside `instances`, with nothing kept for anyone's queue.
    /// `None` when borrowing does not limit them.
    pub(super) fn tart_vms_that_fit(&self, instances: &[Instance<'_>]) -> Option<i64> {
        let borrow = self.borrow.as_ref()?;
        let shape = borrow.shapes.get(&RuntimeId::Tart)?;
        Some(self.host_room(borrow, instances).count(*shape))
    }

    /// The room the named container pools keep from a borrower: each instance they wait for, or keep a floor of, at its
    /// own size, within the pool's maximum and what is left of their share. The largest first, so a big job keeps its
    /// room.
    fn kept_for_container_pools(&self, borrow: &Borrow, live: &[Instance<'_>], occupied: &[Instance<'_>]) -> Budget {
        let share = self.containers.budget.unwrap_or(borrow.usable);
        let mut room = share - self.container_usage(occupied);
        let mut kept = Budget::default();
        let mut pools: Vec<_> = self.containers.iter().collect();
        pools.sort_by_key(|(member, pool)| (Reverse(pool.shape), member.name));
        for (member, pool) in pools {
            let needed = self.unmet_of(member, live).max(self.idle_shortfall(member, live));
            let allowed = pool
                .max
                .map_or(needed, |max| needed.min(max - count_of(member, occupied)));
            let fitting = (0..allowed).take_while(|index| room.holds(pool.shape * (index + 1)));
            let taken = pool.shape * count(fitting);
            room = room - taken;
            kept = kept + taken;
        }
        kept
    }

    /// The host without what `instances` take.
    fn host_room(&self, borrow: &Borrow, instances: &[Instance<'_>]) -> Budget {
        let used = instances.iter().map(|instance| self.footprint(borrow, instance)).sum();
        borrow.usable - used
    }

    /// What `instance` takes of the host. It keeps the size it was started with. A host runner takes nothing: it has no
    /// shape.
    fn footprint(&self, borrow: &Borrow, instance: &Instance<'_>) -> Budget {
        if let (Some(cpu), Some(memory_gb)) = (instance.cpus, instance.memory_gb) {
            return Budget::new(cpu, memory_gb);
        }
        let pool = self.containers.pools.get(instance.member.name);
        let named = pool.filter(|_| instance.member.is_container_pool());
        named
            .map(|pool| pool.shape)
            .or_else(|| borrow.shapes.get(&instance.member.runtime).copied())
            .unwrap_or_default()
    }
}
