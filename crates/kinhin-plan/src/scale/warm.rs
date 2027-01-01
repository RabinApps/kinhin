//! The warm pool: booted Tart VMs without a runner, which a job claims instead of waiting for a clone.

use std::collections::{BTreeMap, BTreeSet};
use std::time::Duration;

use kinhin_domain::{RuntimeId, VmRecord};

use super::instance::{Fleet, Instance, Planned, count_on};
use super::{Budget, Input, at_least_none, count};

/// The warm VMs to keep.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WarmPool {
    /// How many for each Tart image; "" is the base image.
    pub targets: BTreeMap<String, i64>,
    /// A warm VM older than this is replaced.
    pub max_age: Duration,
    /// The size a Tart VM starts with now. A warm VM of another size is replaced. `None` to not compare sizes.
    pub shape: Option<Budget>,
    /// The accounts that a warm VM is not built for. Their jobs get a VM of their own.
    pub strangers: BTreeSet<String>,
}

/// No warm VMs, and one hour for those that exist.
impl Default for WarmPool {
    fn default() -> Self {
        Self {
            targets: BTreeMap::new(),
            max_age: Duration::from_hours(1),
            shape: None,
            strangers: BTreeSet::new(),
        }
    }
}

/// What to do with the warm pool, apart from the claims.
#[derive(Debug, Default, PartialEq, Eq)]
pub(super) struct WarmChanges {
    /// The warm VMs to delete.
    pub(super) evict: Vec<String>,
    /// How many to start for each image.
    pub(super) spawn: BTreeMap<String, i64>,
}

/// Whether `record` was started at another size than `shape`. Not while either size is unknown.
#[must_use]
pub fn is_resized(record: &VmRecord, shape: Option<Budget>) -> bool {
    differs(record.cpus, record.memory_gb, shape)
}

fn differs(cpus: Option<i64>, memory_gb: Option<i64>, shape: Option<Budget>) -> bool {
    let size = cpus.zip(memory_gb).map(|(cpu, memory_gb)| Budget::new(cpu, memory_gb));
    size.zip(shape).is_some_and(|(size, shape)| size != shape)
}

/// How many of `instances` were cloned from `image`.
fn count_image(image: &str, instances: &[Instance<'_>]) -> i64 {
    count(instances.iter().filter(|instance| instance.image == image))
}

impl Input {
    /// Whether a warm VM is to be replaced: it is too old, its image keeps no warm VMs any more, or it has another size
    /// than a new one would.
    #[must_use]
    pub fn is_stale(&self, record: &VmRecord) -> bool {
        self.is_stale_instance(&self.instance(record))
    }

    fn is_stale_instance(&self, warm: &Instance<'_>) -> bool {
        self.now.seconds_since(warm.created_at) > self.warm.max_age.as_secs_f64()
            || self.warm.targets.get(warm.image).is_none_or(|target| *target == 0)
            || differs(warm.cpus, warm.memory_gb, self.warm.shape)
    }

    /// Lets the Tart slots claim warm VMs, deletes those that are stale or in the way, and tops the pool up when nothing
    /// else needs the room. `target` is the size of the fleet after `slots`.
    pub(super) fn plan_warm_pool<'a>(&self, fleet: &Fleet<'a>, slots: &mut [Planned<'a>], target: i64) -> WarmChanges {
        let is_stale = |instance: &Instance<'_>| self.is_stale_instance(instance);
        let (stale, mut unclaimed): (Vec<_>, Vec<_>) = fleet.warm.iter().copied().partition(is_stale);
        for slot in slots.iter_mut() {
            let is_stranger =
                self.outside.refused_images.contains_key(slot.account) || self.warm.strangers.contains(slot.account);
            if slot.member.runtime != RuntimeId::Tart || is_stranger {
                continue;
            }
            // The oldest of its own image.
            if let Some(index) = unclaimed.iter().position(|warm| warm.image == slot.member.name) {
                slot.claim = Some(unclaimed.remove(index).id);
            }
        }
        let extra = self.warm_macos_overflow(fleet, slots, &mut unclaimed);
        let overflow = at_least_none(self.warm_overflow(fleet, slots, count(&unclaimed)));
        let kept = unclaimed.split_off(overflow.min(unclaimed.len()));
        let evicted = stale.iter().chain(&extra).chain(&unclaimed);
        WarmChanges {
            evict: evicted.map(|warm| warm.id.to_owned()).collect(),
            spawn: if slots.is_empty() {
                self.warm_top_ups(fleet, &kept, target)
            } else {
                BTreeMap::new()
            },
        }
    }

    /// Takes the oldest of the `unclaimed` warm VMs of macOS out that would be too many beside the live instances, the
    /// `slots` and the in-flight VMs.
    fn warm_macos_overflow<'a>(
        &self,
        fleet: &Fleet<'_>,
        slots: &[Planned<'_>],
        unclaimed: &mut Vec<Instance<'a>>,
    ) -> Vec<Instance<'a>> {
        let mut staying = fleet.active.clone();
        staying.extend(slots.iter().map(|slot| self.started(slot)));
        let mut kept = Vec::new();
        let mut extra = Vec::new();
        // The newest get the room that there is.
        for warm in unclaimed.drain(..).rev() {
            // The room of those that are being removed is free again before long.
            let beside = staying.iter().chain(&fleet.in_flight).copied();
            let room = self.macos_room_beside(warm.image, beside);
            if room.is_none_or(|room| room > 0) {
                staying.push(warm);
                kept.push(warm);
            } else {
                extra.push(warm);
            }
        }
        kept.reverse();
        extra.reverse();
        *unclaimed = kept;
        extra
    }

    /// How many of the `unclaimed` warm VMs do not fit beside the live instances, the `slots` and the in-flight VMs: in
    /// the fleet's cap, in Tart's, and while borrowing in the host.
    fn warm_overflow(&self, fleet: &Fleet<'_>, slots: &[Planned<'_>], unclaimed: i64) -> i64 {
        let mut staying: Vec<Instance<'_>> = fleet.active.iter().chain(&fleet.in_flight).copied().collect();
        staying.extend(slots.iter().map(|slot| self.started(slot)));
        // A large VM that a job asked for takes the room of several.
        let oversized = self.oversized_vms(&fleet.active);
        let overall = count(&staying) + unclaimed + oversized - self.bounds.cap();
        // Every VM of the warm pool is a Tart VM. On most Macs Tart's cap is Apple's limit of two macOS VMs.
        let tart_caps = self.runtime_caps.get(&RuntimeId::Tart);
        let in_tart = tart_caps.map(|cap| {
            let live = count_on(RuntimeId::Tart, &fleet.active) + count(&fleet.in_flight);
            let planned = slots.iter().filter(|slot| slot.member.runtime == RuntimeId::Tart);
            live + count(planned) + unclaimed + oversized - cap
        });
        let in_host = self.tart_vms_that_fit(&staying).map(|fitting| unclaimed - fitting);
        [in_tart, in_host].into_iter().flatten().fold(overall, i64::max)
    }

    /// How many warm VMs to start for each image beside the `kept` ones, the base image first and then by name.
    fn warm_top_ups(&self, fleet: &Fleet<'_>, kept: &[Instance<'_>], target: i64) -> BTreeMap<String, i64> {
        let mut spawn = BTreeMap::new();
        let tart = RuntimeId::Tart;
        let may_start = self.runtimes.contains(&tart) && !self.held_runtimes.contains(&tart);
        if !may_start || !self.failed_accounts.is_empty() {
            return spawn;
        }
        // Evicted VMs still hold their room in this pass.
        let present = self.active_instances();
        let oversized = self.oversized_vms(&present);
        let fleet_size = target.max(count(&fleet.active)) + count(kept) + count(&fleet.in_flight) + oversized;
        let in_tart = self
            .runtime_caps
            .get(&tart)
            .map(|cap| cap - count_on(tart, &present) - oversized);
        let mut room = [in_tart, self.tart_vms_that_fit(&present)]
            .into_iter()
            .flatten()
            .fold(self.bounds.cap() - fleet_size, i64::min);
        let mut macos = 0;
        for (image, target) in &self.warm.targets {
            let missing = target - count_image(image, kept) - count_image(image, &fleet.in_flight);
            let of_macos = self.macos_room(image, &present, &[]).map(|room| room - macos);
            let started = of_macos.into_iter().fold(missing.min(room), i64::min);
            if started > 0 {
                spawn.insert(image.clone(), started);
                room -= started;
                macos += of_macos.map_or(0, |_| started);
            }
        }
        spawn
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::{Timestamp, VmPhase};

    use super::*;

    fn at(seconds: f64) -> Timestamp {
        Timestamp::from_unix_seconds(seconds).unwrap()
    }

    fn record(size: Option<Budget>) -> VmRecord {
        let mut record = VmRecord::new("warm", VmPhase::Warm, at(0.0));
        record.cpus = size.map(|size| size.cpu);
        record.memory_gb = size.map(|size| size.memory_gb);
        record
    }

    // SizingConfigEditorTests.testRecordKeepsTheSizeItStartedWith
    #[test]
    fn a_record_is_resized_when_both_sizes_are_known_and_differ() {
        let sized = record(Some(Budget::new(4, 8)));
        for (shape, expected) in [
            (Some(Budget::new(4, 8)), false),
            (Some(Budget::new(6, 8)), true),
            (Some(Budget::new(4, 9)), true),
            (None, false),
        ] {
            assert_eq!(is_resized(&sized, shape), expected, "{shape:?}");
        }
        assert!(!is_resized(&record(None), Some(Budget::new(4, 8))));
    }

    #[test]
    fn a_warm_vm_is_stale_when_a_new_one_would_differ() {
        let warm = record(Some(Budget::new(4, 8)));
        for (age, target, shape, expected) in [
            (3600.0, Some(1), None, false),
            (3600.5, Some(1), None, true),
            (0.0, Some(0), None, true),
            (0.0, None, None, true),
            (0.0, Some(1), Some(Budget::new(6, 8)), true),
        ] {
            let mut input = Input::new(at(age), RuntimeId::Tart);
            input.warm.targets = target.map(|target| (String::new(), target)).into_iter().collect();
            input.warm.shape = shape;
            assert_eq!(input.is_stale(&warm), expected, "{age} {target:?} {shape:?}");
        }
    }
}
