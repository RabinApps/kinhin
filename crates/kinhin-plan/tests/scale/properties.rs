//! What holds for every fleet.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{RuntimeId, VmPhase, VmRecord};
use kinhin_plan::scale::{Budget, Input, Plan, SingleRunnerTargets};
use proptest::prelude::*;

use crate::fleets;
use crate::support::{claims, count_on, deleted};

fn len<T>(items: &[T]) -> i64 {
    i64::try_from(items.len()).unwrap()
}

fn is_pooled(record: &VmRecord) -> bool {
    record.pooled == Some(true)
}

/// The records that count against the limits: all that are active, but no warm ones, which give way.
fn occupying(input: &Input) -> Vec<&VmRecord> {
    let records = input.records.iter();
    records
        .filter(|record| record.phase.is_active() && record.phase != VmPhase::Warm)
        .collect()
}

fn ids(input: &Input, matches: impl Fn(&VmRecord) -> bool) -> BTreeSet<&str> {
    let records = input.records.iter().filter(|record| matches(record));
    records.map(|record| record.id.as_str()).collect()
}

/// The same map, filled in the opposite order.
fn refilled<K: Ord, V>(map: BTreeMap<K, V>) -> BTreeMap<K, V> {
    let mut entries: Vec<(K, V)> = map.into_iter().collect();
    let mut refilled = BTreeMap::new();
    while let Some((key, value)) = entries.pop() {
        refilled.insert(key, value);
    }
    refilled
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(1024))]

    #[test]
    fn starts_never_pass_the_fleets_cap(input in fleets::input()) {
        let plan = Plan::make(&input);
        let taken = len(&occupying(&input));
        if !plan.slots.is_empty() {
            prop_assert!(taken + len(&plan.slots) <= input.bounds.cap());
        }
        if !plan.warm_spawn.is_empty() {
            let warm = ids(&input, |record| record.phase == VmPhase::Warm).len();
            let kept = i64::try_from(warm).unwrap() - len(&plan.evict);
            prop_assert!(plan.slots.is_empty());
            prop_assert!(taken + kept + plan.warm_spawn.values().sum::<i64>() <= input.bounds.cap());
        }
    }

    /// `min_runners` may pass the cap of the default runtime, as in Swift. So may the instances that images of different
    /// density add to the desired count. While borrowing, only Tart has a cap that is no share.
    #[test]
    fn starts_for_jobs_and_floors_never_pass_a_runtimes_cap(mut input in fleets::input()) {
        input.bounds.min_runners = 0;
        input.single_runner = SingleRunnerTargets::default();
        let plan = Plan::make(&input);
        for (runtime, cap) in &input.runtime_caps {
            let started = i64::try_from(count_on(&plan, *runtime)).unwrap();
            let binds = input.borrow.is_none() || matches!(runtime, RuntimeId::Tart | RuntimeId::Host);
            if binds && started > 0 {
                let mut running = occupying(&input);
                running.retain(|record| input.runtime_of(record) == *runtime);
                prop_assert!(len(&running) + started <= *cap, "{:?}", runtime);
            }
        }
    }

    #[test]
    fn starts_never_pass_the_limit_of_macos(input in fleets::input()) {
        let plan = Plan::make(&input);
        let limit = input.macos_vms.clone().unwrap_or_default();
        let is_macos = |image: Option<&str>| !limit.linux_images.contains(image.unwrap_or_default());
        let slots = plan.slots.iter().filter(|slot| slot.runtime == RuntimeId::Tart);
        let started = i64::try_from(slots.filter(|slot| is_macos(slot.image.as_deref())).count()).unwrap();
        let warm: i64 = plan.warm_spawn.iter().filter(|(image, _)| is_macos(Some(image))).map(|(_, count)| count).sum();
        let mut running = occupying(&input);
        running.retain(|record| input.runtime_of(record) == RuntimeId::Tart && is_macos(record.image.as_deref()));
        if input.macos_vms.is_some() && started + warm > 0 {
            prop_assert!(len(&running) + started + warm <= limit.most);
        }
    }

    #[test]
    fn starts_stay_within_the_container_pools(input in fleets::input()) {
        let plan = Plan::make(&input);
        let mut used = Budget::default();
        for (name, pool) in &input.containers.pools {
            let mut running = occupying(&input);
            running.retain(|record| {
                let is_container = input.runtime_of(record) == RuntimeId::AppleContainer;
                is_container && !is_pooled(record) && input.container_pool_of(record) == name
            });
            for record in &running {
                used.cpu += record.cpus.unwrap_or(pool.shape.cpu);
                used.memory_gb += record.memory_gb.unwrap_or(pool.shape.memory_gb);
            }
            let started = plan.slots.iter().filter(|slot| slot.pool.as_ref() == Some(name)).count();
            let started = i64::try_from(started).unwrap();
            used = used + pool.shape * started;
            if started > 0 {
                prop_assert!(!input.containers.unavailable.contains(name));
                prop_assert!(pool.max.is_none_or(|max| len(&running) + started <= max));
            }
        }
        let budget = input.containers.budget.filter(|_| input.borrow.is_none());
        if plan.slots.iter().any(|slot| slot.pool.is_some()) {
            prop_assert!(budget.is_none_or(|budget| budget.holds(used)));
        }
    }

    #[test]
    fn a_held_runtime_starts_nothing(input in fleets::input()) {
        let plan = Plan::make(&input);
        for runtime in &input.held_runtimes {
            prop_assert_eq!(count_on(&plan, *runtime), 0);
        }
    }

    #[test]
    fn only_idle_instances_are_deleted_and_each_one_once(input in fleets::input()) {
        let plan = Plan::make(&input);
        let idle = ids(&input, |record| {
            record.phase == VmPhase::Ready && record.retiring != Some(true) && !is_pooled(record)
        });
        let deleted = deleted(&plan);
        let distinct: BTreeSet<&str> = deleted.iter().copied().collect();
        prop_assert_eq!(distinct.len(), deleted.len());
        prop_assert!(distinct.is_subset(&idle));
        if !input.failed_accounts.is_empty() {
            prop_assert!(deleted.is_empty());
        }

        let reclaimable = input.idle_reclaimable();
        let distinct: BTreeSet<&str> = reclaimable.iter().map(String::as_str).collect();
        let warm = ids(&input, |record| record.phase == VmPhase::Warm);
        prop_assert_eq!(distinct.len(), reclaimable.len());
        prop_assert!(distinct.is_superset(&warm));
        prop_assert!(distinct.difference(&warm).all(|id| idle.contains(id)));
    }

    #[test]
    fn a_warm_vm_is_claimed_or_evicted_at_most_once(input in fleets::input()) {
        let plan = Plan::make(&input);
        let mut used = claims(&plan);
        used.extend(plan.evict.iter().map(String::as_str));
        let distinct: BTreeSet<&str> = used.iter().copied().collect();
        prop_assert_eq!(distinct.len(), used.len());
        prop_assert!(distinct.is_subset(&ids(&input, |record| record.phase == VmPhase::Warm)));
    }

    #[test]
    fn the_plan_does_not_depend_on_the_order_of_the_input(input in fleets::input()) {
        let plan = Plan::make(&input);
        let mut other = input.clone();
        // Every generated record has its own age.
        other.records.reverse();
        other.demand = refilled(other.demand);
        other.queue_dates = refilled(other.queue_dates);
        other.per_account.container_pools = refilled(other.per_account.container_pools);
        other.per_account.images = refilled(other.per_account.images);
        other.per_account.dates = refilled(other.per_account.dates);
        other.image_demand = refilled(other.image_demand);
        other.runtime_caps = refilled(other.runtime_caps);
        other.shapes = refilled(other.shapes);
        other.min_idle = refilled(other.min_idle);
        other.warm.targets = refilled(other.warm.targets);
        other.containers.pools = refilled(other.containers.pools);
        other.containers.demand = refilled(other.containers.demand);
        prop_assert_eq!(&Plan::make(&other), &plan);
        prop_assert_eq!(&Plan::make(&input), &plan);
    }

    #[test]
    fn sized_slots_have_room_and_a_job_each(input in fleets::with_sizes()) {
        let plan = Plan::make(&input);
        let sized: Vec<_> = plan.slots.iter().filter(|slot| slot.size.is_some()).collect();
        prop_assert!(sized.len() <= input.sized.jobs.len());
        if !sized.is_empty() {
            prop_assert!(len(&occupying(&input)) + len(&plan.slots) <= input.bounds.max_runners);
        }
        for runtime in RuntimeId::ALL {
            let mine: Vec<_> = sized.iter().filter(|slot| slot.runtime == *runtime).collect();
            let used: Budget = mine.iter().filter_map(|slot| Some(slot.size?.budget)).sum();
            prop_assert!(mine.is_empty() || !input.held_runtimes.contains(runtime));
            if input.borrow.is_none() && !mine.is_empty() {
                prop_assert!(input.sized.budgets[runtime].holds(used));
            }
        }
        for slot in sized {
            prop_assert!(slot.claim.is_none());
            let mut jobs = input.sized.jobs.iter();
            prop_assert!(jobs.any(|job| job.account == slot.account && Some(job.size) == slot.size));
        }
    }

    #[test]
    fn sized_jobs_never_lead_to_a_third_macos_vm(input in fleets::with_sizes()) {
        let plan = Plan::make(&input);
        let limit = input.macos_vms.clone().unwrap_or_default();
        let is_macos = |image: Option<&str>| !limit.linux_images.contains(image.unwrap_or_default());
        let slots = plan.slots.iter().filter(|slot| slot.runtime == RuntimeId::Tart);
        let now = slots.filter(|slot| !slot.waits && is_macos(slot.image.as_deref())).count();
        let mut running = occupying(&input);
        running.retain(|record| input.runtime_of(record) == RuntimeId::Tart && is_macos(record.image.as_deref()));
        if input.macos_vms.is_some() && now > 0 {
            prop_assert!(len(&running) + i64::try_from(now).unwrap() <= limit.most);
        }
    }

    #[test]
    fn with_sizes_only_idle_instances_are_deleted_and_each_one_once(input in fleets::with_sizes()) {
        let plan = Plan::make(&input);
        let idle = ids(&input, |record| record.phase == VmPhase::Ready);
        let deleted = deleted(&plan);
        let distinct: BTreeSet<&str> = deleted.iter().copied().collect();
        prop_assert_eq!(distinct.len(), deleted.len());
        prop_assert!(distinct.is_subset(&idle));
        prop_assert!(input.failed_accounts.is_empty() || deleted.is_empty());
        let reclaimable = input.idle_reclaimable();
        prop_assert_eq!(reclaimable.iter().collect::<BTreeSet<_>>().len(), reclaimable.len());
    }
}
