//! `ScalePlanContainerPoolsTests`: demand, floors and room of named container pools.

use std::collections::BTreeMap;

use kinhin_domain::RuntimeId::{AppleContainer, Tart};
use kinhin_domain::VmPhase::{self, Busy, Ready};
use kinhin_domain::VmRecord;
use kinhin_plan::scale::{Budget, IdleKey, Input, Plan};

use crate::support::{aged, deleted, fleet, jobs, members, named, names, pool, record, runtimes};

const NOTHING: [&str; 0] = [];

fn vm(id: &str, phase: VmPhase, pool: &str) -> VmRecord {
    VmRecord {
        pool: Some(pool.to_owned()),
        ..record(id, phase, Some("github"), AppleContainer)
    }
}

fn two_busy_big() -> Vec<VmRecord> {
    vec![vm("b1", Busy, "big"), vm("b2", Busy, "big")]
}

/// 11 CPU and 43 GB for a small `linux` pool, the default, and a `big` one of at most two instances. The count cap comes
/// from the smallest shape.
fn input(records: Vec<VmRecord>, queued: &[(&str, i64)], floors: &[(&str, i64)]) -> Input {
    let mut input = fleet(10, &[AppleContainer], &[]);
    input.records = records;
    let total: i64 = queued.iter().map(|(_, jobs)| jobs).sum();
    if total > 0 {
        input.demand = [("github".to_owned(), jobs([(AppleContainer, total)]))].into();
    }
    input.containers.demand = named(queued);
    input.containers.pools = BTreeMap::from([
        ("linux".to_owned(), pool(2, 7, None)),
        ("big".to_owned(), pool(4, 12, Some(2))),
    ]);
    "linux".clone_into(&mut input.containers.default_pool);
    input.min_idle = floors
        .iter()
        .map(|(name, floor)| (IdleKey::container_pool(*name), *floor))
        .collect();
    share(&mut input, 11);
    input
}

/// Gives the pools `cpu` cores.
fn share(input: &mut Input, cpu: i64) {
    let budget = Budget::new(cpu, 43);
    input.containers.budget = Some(budget);
    input.runtime_caps = jobs([(AppleContainer, budget.count(Budget::new(2, 7)))]);
}

fn started(input: &Input) -> Vec<String> {
    members(&Plan::make(input))
}

#[test]
fn each_pool_gets_instances_for_its_own_jobs() {
    let plan = Plan::make(&input(vec![], &[("linux", 1), ("big", 2)], &[]));
    assert_eq!(
        members(&plan),
        ["big", "big", "linux"],
        "the most unmet first, then by name"
    );

    for (record, queued, expected) in [
        (vm("l1", Ready, "linux"), "big", &["big"][..]),
        (vm("b1", Ready, "big"), "big", &[]),
        // A runner of a pool that was removed, or that is not known, is one of the default pool.
        (vm("x", Ready, "gone"), "linux", &[]),
        (record("x", Ready, Some("github"), AppleContainer), "linux", &[]),
    ] {
        assert_eq!(
            started(&input(vec![record.clone()], &[(queued, 1)], &[])),
            expected,
            "{record:?}"
        );
    }
}

#[test]
fn a_new_instance_must_fit_its_pool_and_the_budget() {
    for (records, queued, expected) in [
        (vec![], &[("big", 5)][..], &["big", "big"][..]),
        // 8 CPU are taken when the second big one, of 4, no longer fits in 11.
        (vec![], &[("linux", 3), ("big", 2)], &["linux", "big", "linux", "linux"]),
        (two_busy_big(), &[("linux", 3)], &["linux"]),
    ] {
        assert_eq!(started(&input(records, queued, &[])), expected, "{queued:?}");
    }

    // Without a maximum: memory would hold three, CPU holds two.
    let mut unlimited = input(vec![], &[("big", 6)], &[]);
    unlimited.containers.pools.insert("big".to_owned(), pool(4, 12, None));
    let plan = Plan::make(&unlimited);
    assert_eq!(members(&plan), ["big", "big"]);
    assert_eq!(plan.unmet, jobs([(AppleContainer, 6)]));

    // Without a budget only the count and the maximum bind.
    unlimited.containers.budget = None;
    assert_eq!(started(&unlimited).len(), 5);
}

#[test]
fn a_pool_that_does_not_fit_starts_no_other_pool() {
    let mut tight = input(vec![], &[("big", 1)], &[]);
    share(&mut tight, 3);
    assert_eq!(started(&tight), NOTHING);

    // The pass goes on with the other runtimes.
    let mut mixed = input(two_busy_big(), &[("big", 1)], &[]);
    mixed.runtimes.insert(Tart);
    mixed.demand = [("github".to_owned(), jobs([(AppleContainer, 1), (Tart, 1)]))].into();
    assert_eq!(runtimes(&Plan::make(&mixed)), [Tart]);
}

#[test]
fn each_pool_keeps_its_own_floor() {
    let floors = &[("linux", 1), ("big", 1)];
    assert_eq!(started(&input(vec![], &[], floors)), ["big idle", "linux idle"]);
    assert_eq!(
        started(&input(vec![vm("l1", Ready, "linux")], &[], floors)),
        ["big idle"]
    );
    assert_eq!(
        started(&input(two_busy_big(), &[], &[("big", 1)])),
        NOTHING,
        "at its maximum"
    );
    let mut tight = input(vec![], &[], &[("big", 1)]);
    share(&mut tight, 3);
    assert_eq!(started(&tight), NOTHING, "it never fits");
}

#[test]
fn scale_down_keeps_the_floors_and_makes_way_for_jobs() {
    let plan = Plan::make(&input(vec![vm("l1", Ready, "linux")], &[], &[("linux", 1)]));
    assert_eq!(deleted(&plan), NOTHING);
    let records = vec![vm("l1", Ready, "linux"), aged(vm("b1", Ready, "big"), 1.0)];
    assert_eq!(deleted(&Plan::make(&input(records, &[], &[("linux", 1)]))), ["b1"]);

    // A linux job waits, and the idle big runner that cannot take it holds the room.
    let records = vec![vm("b1", Ready, "big"), aged(vm("l1", Busy, "linux"), 1.0)];
    let mut waiting = input(records, &[("linux", 1)], &[]);
    share(&mut waiting, 6);
    assert_eq!(deleted(&Plan::make(&waiting)), ["b1"]);
}

#[test]
fn an_excluded_pool_starts_nothing_and_its_jobs_take_no_room() {
    let mut queued = input(vec![], &[("linux", 1), ("big", 2)], &[("big", 1)]);
    let demand = BTreeMap::from([("github".to_owned(), named(&[("linux", 1), ("big", 2)]))]);
    queued.exclude_container_pools(&names(&["big"]), &demand);
    let plan = Plan::make(&queued);
    assert_eq!(members(&plan), ["linux"]);
    assert_eq!(plan.desired, 1);

    // Its running instances still hold 8 of the 11 CPU.
    let mut running = input(two_busy_big(), &[("linux", 3)], &[]);
    running.exclude_container_pools(&names(&["big"]), &BTreeMap::new());
    assert_eq!(started(&running), ["linux"]);

    let mut only = input(vec![], &[("big", 2)], &[]);
    let demand = BTreeMap::from([("github".to_owned(), named(&[("big", 2)]))]);
    only.exclude_container_pools(&names(&["big"]), &demand);
    assert_eq!(only.demand["github"], BTreeMap::new());
    assert_eq!(started(&only), NOTHING);
}

#[test]
fn min_runners_start_in_the_default_pool_or_the_first_that_can() {
    let mut input = input(vec![], &[], &[]);
    input.bounds.min_runners = 1;
    assert_eq!(started(&input), ["linux"]);
    input.exclude_container_pools(&names(&["linux"]), &BTreeMap::new());
    assert_eq!(started(&input), ["big"]);
    input.exclude_container_pools(&names(&["big"]), &BTreeMap::new());
    assert_eq!(started(&input), NOTHING);
}

#[test]
fn without_named_pools_only_the_count_binds() {
    let mut input = fleet(10, &[AppleContainer], &[("github", &[(AppleContainer, 3)])]);
    input.runtime_caps = jobs([(AppleContainer, 2)]);
    assert_eq!(started(&input), ["-", "-"]);
}
