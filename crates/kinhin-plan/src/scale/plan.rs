//! The decision for one pass.

use std::collections::BTreeMap;

use kinhin_domain::RuntimeId;

use super::instance::Planned;
use super::{Input, SlotSize, at_least_none, count};

/// The scaling decision for one pass.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Plan {
    /// How many instances should exist for the queue. The status shows it.
    pub desired: i64,
    /// How many there will be once `slots` have started. The warm pool does not count.
    pub target: i64,
    /// How many there are. The warm pool does not count.
    pub active: i64,
    /// How many instances each runtime needs for its queued jobs and does not have. One that needs none is left out.
    pub unmet: BTreeMap<RuntimeId, i64>,
    /// The instances to start, in order.
    pub slots: Vec<Slot>,
    /// The idle instances to delete.
    pub scale_down: ScaleDown,
    /// The warm VMs to delete: the stale ones, then those in the way of a slot, each oldest first.
    pub evict: Vec<String>,
    /// How many warm VMs to start for each Tart image; "" is the base image.
    pub warm_spawn: BTreeMap<String, i64>,
}

/// One instance to start.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Slot {
    /// The account it registers with.
    pub account: String,
    /// Where it runs.
    pub runtime: RuntimeId,
    /// The named Tart image it clones. `None` for the base image, and on other runtimes.
    pub image: Option<String>,
    /// The named container pool it starts in. `None` without named pools, and on other runtimes.
    pub pool: Option<String>,
    /// The warm VM it takes over instead of cloning one.
    pub claim: Option<String>,
    /// macOS has no room for its VM before one that is being removed is gone, so it is not to start yet.
    pub waits: bool,
    /// What it is for.
    pub reason: SlotReason,
    /// The size its job asked for. `None` for the configured one.
    pub size: Option<SlotSize>,
}

/// What a new instance is for.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SlotReason {
    /// A queued job, or `min_runners`.
    Fleet,
    /// A `min_idle` floor.
    MinIdle,
}

/// What to do with the idle instances beyond the desired count.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ScaleDown {
    /// Delete these, oldest first. Empty when there are none to spare.
    Delete(Vec<String>),
    /// There are some to spare, but a queue could not be read, and a job in it may need them.
    Held,
}

impl Plan {
    /// The plan for the jobs that take the configured size. [`make`](Self::make) adds the others.
    pub(super) fn ordinary(input: &Input) -> Self {
        let fleet = input.fleet();
        let active = count(&fleet.active);
        // In-flight VMs of the warm pool cannot be evicted, so their room is taken before anything starts.
        let room = input.bounds.cap() - count(&fleet.in_flight);
        let desired = input.desired();
        // A retiring instance fills none of `min_runners`: its replacement starts beside it.
        let wanted = desired + fleet.retiring();
        let unmet = input.unmet(&fleet.active);
        // Demand that no runtime can take must not raise the target.
        let startable: i64 = unmet
            .iter()
            .map(|(runtime, count)| {
                let headroom = input.headroom(*runtime, &fleet.active, fleet.reserved_on(*runtime));
                headroom.admit(*count)
            })
            .sum();
        let queue_target = room.min(wanted.max(active + startable));

        let mut slots = input.queue_slots(&fleet, at_least_none(queue_target - active));
        // The floors get only the room that the queue and `min_runners` leave.
        let left = at_least_none(room - active - count(&slots));
        let top_ups = input.idle_top_ups(&fleet, &slots, left);
        let target = queue_target + count(&top_ups);
        slots.extend(top_ups);
        let warm = input.plan_warm_pool(&fleet, &mut slots, target);
        input.hold_macos_slots(&mut slots);

        let scale_down = if active > wanted && !input.failed_accounts.is_empty() {
            ScaleDown::Held
        } else {
            ScaleDown::Delete(input.surplus_instances(&fleet.active, active - wanted))
        };
        Self {
            desired,
            target,
            active,
            unmet,
            slots: slots.into_iter().map(Planned::to_slot).collect(),
            scale_down,
            evict: warm.evict,
            warm_spawn: warm.spawn,
        }
    }

    /// The warm VMs that slots take over, in the order of the slots.
    pub fn claims(&self) -> impl Iterator<Item = &str> {
        self.slots.iter().filter_map(|slot| slot.claim.as_deref())
    }
}
