//! How many more instances a runtime may take.

use kinhin_domain::RuntimeId;

use super::instance::{Instance, count_on};
use super::{Budget, Input, groups};

/// How many more instances a runtime may take.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Headroom {
    /// Only the fleet-wide limits apply.
    Unlimited,
    /// This many, at least 0.
    Instances(i64),
}

impl Headroom {
    /// No room.
    pub(super) const NONE: Self = Self::Instances(0);

    /// The room up to `limit` when `used` is taken.
    pub(super) fn up_to(limit: i64, used: i64) -> Self {
        Self::Instances((limit - used).max(0))
    }

    pub(super) fn is_empty(self) -> bool {
        self == Self::NONE
    }

    /// How many of `wanted` fit.
    pub(super) fn admit(self, wanted: i64) -> i64 {
        match self {
            Self::Unlimited => wanted,
            Self::Instances(room) => wanted.min(room),
        }
    }
}

impl Input {
    /// How many more instances `runtime` may take beside `instances`, when in-flight instances hold `reserved` more.
    pub(super) fn headroom(&self, runtime: RuntimeId, instances: &[Instance<'_>], reserved: i64) -> Headroom {
        if !self.runtimes.contains(&runtime) || self.held_runtimes.contains(&runtime) {
            return Headroom::NONE;
        }
        if let Some(borrow) = &self.borrow
            && runtime != RuntimeId::Host
        {
            return self.borrowed_headroom(borrow, runtime, instances, reserved);
        }
        let used = self.occupied_slots(runtime, instances);
        // Without a cap of its own, the host's capacity binds while an instance takes the room of several.
        let capacity = || (used > count_on(runtime, instances)).then_some(self.bounds.capacity);
        let cap = self.runtime_caps.get(&runtime).copied().or_else(capacity);
        cap.map_or(Headroom::Unlimited, |cap| Headroom::up_to(cap, used + reserved))
    }

    /// Whether `runtime` may take one more instance that no job asked for (`min_runners`). It may pass the runtime's cap,
    /// but not overfill the host: not while borrowing, nor beside an instance that takes the room of several. Beside a
    /// retiring instance it keeps to the cap too, since `min_runners` may already fill it.
    pub(super) fn may_top_up(&self, runtime: RuntimeId, instances: &[Instance<'_>], reserved: i64) -> bool {
        let is_full = |reserved| self.headroom(runtime, instances, reserved).is_empty();
        let overfills = if runtime == RuntimeId::Host {
            false
        } else if self.borrow.is_some() {
            is_full(0)
        } else {
            self.occupied_slots(runtime, instances) > count_on(runtime, instances) && is_full(reserved)
        };
        let passes_cap = instances.iter().any(|instance| instance.is_retiring) && is_full(reserved);
        !self.held_runtimes.contains(&runtime) && !overfills && !passes_cap
    }

    /// How many slots of the configured size the instances on `runtime` take: at least one each.
    pub(super) fn occupied_slots(&self, runtime: RuntimeId, instances: &[Instance<'_>]) -> i64 {
        let running = count_on(runtime, instances);
        let sized = |shape: &&Budget| shape.cpu > 0 && shape.memory_gb > 0;
        self.shapes.get(&runtime).filter(sized).map_or(running, |shape| {
            let here = instances.iter().filter(|instance| instance.member.runtime == runtime);
            let used: Budget = here.map(|instance| instance.size_or(*shape)).sum();
            running
                .max(groups(used.cpu, shape.cpu))
                .max(groups(used.memory_gb, shape.memory_gb))
        })
    }
}

#[cfg(test)]
mod tests {
    use std::collections::{BTreeMap, BTreeSet};

    use kinhin_domain::{Timestamp, VmPhase, VmRecord};

    use super::*;
    use RuntimeId::{Docker, Host, Tart};

    fn input(runtime: RuntimeId) -> Input {
        let mut input = Input::new(Timestamp::from_unix_seconds(0.0).unwrap(), runtime);
        input.runtimes = BTreeSet::from([runtime]);
        input.bounds.capacity = 10;
        input
    }

    fn busy(runtime: RuntimeId, size: Option<Budget>) -> VmRecord {
        let mut record = VmRecord::new("vm", VmPhase::Busy, Timestamp::from_unix_seconds(0.0).unwrap());
        record.set_runtime_id(Some(runtime));
        record.cpus = size.map(|size| size.cpu);
        record.memory_gb = size.map(|size| size.memory_gb);
        record
    }

    // SizingConfigEditorTests.testAnInstanceStartedLargerTakesMoreThanOneSlot
    #[test]
    fn an_instance_started_larger_takes_the_room_of_several() {
        let mut input = input(Docker);
        input.shapes = BTreeMap::from([(Docker, Budget::new(2, 4))]);
        let large = busy(Docker, Some(Budget::new(8, 16)));
        let unsized_record = busy(Docker, None);
        for (record, cap, reserved, expected) in [
            (&large, Some(5), 0, Headroom::Instances(1)),
            (&large, Some(5), 2, Headroom::NONE),
            (&large, None, 0, Headroom::Instances(6)),
            (&unsized_record, Some(5), 0, Headroom::Instances(4)),
            (&unsized_record, None, 0, Headroom::Unlimited),
        ] {
            input.runtime_caps = cap.map(|cap| (Docker, cap)).into_iter().collect();
            let running = [input.instance(record)];
            assert_eq!(
                input.headroom(Docker, &running, reserved),
                expected,
                "{cap:?} {reserved}"
            );
        }
    }

    #[test]
    fn a_shape_without_cpu_or_memory_counts_instances() {
        for shape in [Budget::new(0, 4), Budget::new(2, 0)] {
            let mut input = input(Docker);
            input.shapes = BTreeMap::from([(Docker, shape)]);
            input.runtime_caps = BTreeMap::from([(Docker, 5)]);
            let large = busy(Docker, Some(Budget::new(8, 16)));
            assert_eq!(
                input.headroom(Docker, &[input.instance(&large)], 0),
                Headroom::Instances(4)
            );
        }
    }

    #[test]
    fn a_runtime_that_is_missing_or_held_has_no_room() {
        let mut input = input(Tart);
        assert_eq!(input.headroom(Docker, &[], 0), Headroom::NONE);
        assert_eq!(input.headroom(Tart, &[], 0), Headroom::Unlimited);
        input.held_runtimes = BTreeSet::from([Tart]);
        assert_eq!(input.headroom(Tart, &[], 0), Headroom::NONE);
        assert!(!input.may_top_up(Tart, &[], 0));
    }

    #[test]
    fn the_host_runtime_does_not_borrow() {
        let mut input = input(Host);
        input.borrow = Some(super::super::Borrow::default());
        assert_eq!(input.headroom(Host, &[], 0), Headroom::Unlimited);
        input.runtime_caps = BTreeMap::from([(Host, 2)]);
        let record = busy(Host, None);
        assert_eq!(
            input.headroom(Host, &[input.instance(&record)], 0),
            Headroom::Instances(1)
        );
        assert!(input.may_top_up(Host, &[], 5));
    }

    #[test]
    fn unlimited_room_admits_everything() {
        assert_eq!(Headroom::Unlimited.admit(7), 7);
        assert_eq!(Headroom::Instances(3).admit(7), 3);
        assert_eq!(Headroom::up_to(2, 5), Headroom::NONE);
    }
}
