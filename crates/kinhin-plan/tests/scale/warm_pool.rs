//! `ScalePlanWarmPoolTests`.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::RuntimeId::{AppleContainer, Tart};
use kinhin_domain::VmPhase::{self, Booting, Busy, Cloning, Warm};
use kinhin_domain::VmRecord;
use kinhin_plan::scale::{Input, Plan};

use crate::support::{aged, at, claims, deleted, fleet, jobs, named, names, record};

fn busy(id: &str) -> VmRecord {
    record(id, Busy, Some("github"), Tart)
}

fn warm(id: &str, image: Option<&str>) -> VmRecord {
    VmRecord {
        image: image.map(str::to_owned),
        ..record(id, Warm, None, Tart)
    }
}

/// Still on its way to the warm pool. It has no account until a job claims it.
fn in_flight(phase: VmPhase, image: Option<&str>) -> VmRecord {
    VmRecord {
        pooled: Some(true),
        phase,
        ..warm("in-flight", image)
    }
}

fn input(records: Vec<VmRecord>, queued: i64, targets: &[(&str, i64)], max: i64) -> Input {
    let mut input = fleet(max, &[Tart], &[]);
    if queued > 0 {
        input.demand = [("github".to_owned(), jobs([(Tart, queued)]))].into();
    }
    input.records = records;
    input.warm.targets = named(targets);
    input
}

fn evicted(plan: &Plan) -> Vec<&str> {
    plan.evict.iter().map(String::as_str).collect()
}

#[test]
fn an_idle_fleet_fills_each_images_pool() {
    let one = || vec![warm("w1", None)];
    let xcode = || vec![warm("x1", Some("xcode"))];
    let cloning = |image| vec![in_flight(Cloning, image)];
    for (records, targets, max, expected) in [
        (vec![], &[("", 2)][..], 4, &[("", 2)][..]),
        (vec![], &[], 4, &[]),
        (vec![], &[("", 0)], 4, &[]),
        (one(), &[("", 2)], 4, &[("", 1)]),
        (vec![], &[("", 1), ("xcode", 2)], 4, &[("", 1), ("xcode", 2)]),
        // Scarce room goes to the base image first.
        (vec![], &[("", 1), ("xcode", 2)], 2, &[("", 1), ("xcode", 1)]),
        (xcode(), &[("xcode", 2)], 4, &[("xcode", 1)]),
        // A VM on its way counts for its own image.
        (cloning(None), &[("", 1)], 4, &[]),
        (
            cloning(Some("xcode")),
            &[("", 1), ("xcode", 2)],
            4,
            &[("", 1), ("xcode", 1)],
        ),
        // Never past the cap, which also holds the VMs on their way.
        (vec![busy("b1"), busy("b2")], &[("", 4)], 3, &[("", 1)]),
        (
            vec![busy("b1"), busy("b2"), in_flight(Booting, None)],
            &[("", 2)],
            3,
            &[],
        ),
    ] {
        let plan = Plan::make(&input(records.clone(), 0, targets, max));
        assert_eq!(plan.warm_spawn, named(expected), "{targets:?} {max} {records:?}");
        assert_eq!(plan.slots, []);
        assert_eq!(evicted(&plan), [""; 0]);
    }
}

#[test]
fn a_warm_vm_is_no_supply_but_is_claimed_for_a_job() {
    let plan = Plan::make(&input(vec![warm("w1", None)], 1, &[("", 1)], 4));
    assert_eq!(plan.slots.len(), 1);
    assert_eq!(claims(&plan), ["w1"]);
    assert_eq!(evicted(&plan), [""; 0]);
    assert_eq!(plan.warm_spawn, BTreeMap::new(), "no top-up while a job needs the room");
}

#[test]
fn the_oldest_warm_vm_is_claimed_first() {
    let records = vec![aged(warm("new", None), 30.0), warm("old", None)];
    assert_eq!(claims(&Plan::make(&input(records, 1, &[("", 2)], 4))), ["old"]);
}

#[test]
fn a_job_claims_only_a_warm_vm_of_its_own_image() {
    let records = vec![warm("base", None), warm("x1", Some("xcode"))];
    let mut both = input(records, 1, &[("", 1), ("xcode", 1)], 4);
    both.image_demand = named(&[("xcode", 1)]);
    let plan = Plan::make(&both);
    assert_eq!(plan.slots[0].image.as_deref(), Some("xcode"));
    assert_eq!(claims(&plan), ["x1"]);
    assert_eq!(evicted(&plan), [""; 0]);

    let plan = Plan::make(&input(vec![warm("x1", Some("xcode"))], 1, &[("xcode", 1)], 4));
    assert_eq!(plan.slots[0].image, None);
    assert_eq!(claims(&plan), [""; 0]);
}

#[test]
fn only_tart_slots_of_ordinary_accounts_claim_warm_vms() {
    let mut outside = input(vec![warm("w1", None)], 1, &[("", 1)], 4);
    outside.outside.refused_images = [("github".to_owned(), BTreeSet::new())].into();
    let plan = Plan::make(&outside);
    assert_eq!((plan.slots.len(), claims(&plan)), (1, vec![]));

    let mut containers = fleet(4, &[Tart, AppleContainer], &[("github", &[(AppleContainer, 1)])]);
    containers.records = vec![warm("w1", None)];
    containers.warm.targets = named(&[("", 1)]);
    let plan = Plan::make(&containers);
    assert_eq!((plan.slots.len(), claims(&plan)), (1, vec![]));
}

#[test]
fn a_warm_vm_gives_way_when_the_cap_needs_its_room() {
    let plan = Plan::make(&input(vec![busy("b1"), warm("w1", None)], 1, &[("", 1)], 2));
    assert_eq!(claims(&plan), ["w1"]);
    assert_eq!(evicted(&plan), [""; 0]);

    let spare = aged(warm("w2", None), 1.0);
    let plan = Plan::make(&input(vec![busy("b1"), warm("w1", None), spare], 1, &[("", 2)], 2));
    assert_eq!(claims(&plan), ["w1"]);
    assert_eq!(evicted(&plan), ["w2"]);
}

/// On most Macs Tart's cap is Apple's limit of two macOS VMs.
#[test]
fn a_warm_vm_gives_way_when_tart_needs_its_room() {
    let second = aged(warm("w2", None), 1.0);
    for (records, expected) in [
        (vec![warm("w1", None), second], &["w1"][..]),
        (vec![warm("w1", None)], &[]),
    ] {
        let mut input = input(records, 1, &[("", 2)], 10);
        input.runtime_caps = jobs([(Tart, 2)]);
        input.image_demand = named(&[("xcode", 1)]);
        let plan = Plan::make(&input);
        assert_eq!(plan.slots[0].image.as_deref(), Some("xcode"));
        assert_eq!(claims(&plan), [""; 0]);
        assert_eq!(evicted(&plan), expected);
    }
}

#[test]
fn warm_vms_in_the_way_are_evicted_after_the_stale_ones_and_oldest_first() {
    let records = vec![
        aged(warm("c", None), 3.0),
        aged(warm("a", None), 1.0),
        aged(warm("b", None), 2.0),
        aged(warm("gone", Some("gone")), 9.0),
    ];
    let plan = Plan::make(&input(records, 0, &[("", 3)], 1));
    assert_eq!(evicted(&plan), ["gone", "a", "b"]);
}

#[test]
fn a_stale_warm_vm_is_replaced() {
    let mut old = input(vec![warm("old", None)], 1, &[("", 1)], 4);
    old.now = at(3601.0);
    let plan = Plan::make(&old);
    assert_eq!(evicted(&plan), ["old"]);
    assert_eq!(claims(&plan), [""; 0]);

    // Its image keeps no warm VMs any more. The base image's pool still fills.
    let plan = Plan::make(&input(vec![warm("x1", Some("xcode"))], 0, &[("", 1)], 4));
    assert_eq!(evicted(&plan), ["x1"]);
    assert_eq!(plan.warm_spawn, named(&[("", 1)]));
}

#[test]
fn min_runners_start_before_the_pool_fills() {
    let mut input = input(vec![], 0, &[("", 2)], 3);
    input.bounds.min_runners = 2;
    let plan = Plan::make(&input);
    assert_eq!(plan.slots.len(), 2);
    assert_eq!(plan.warm_spawn, BTreeMap::new());
}

#[test]
fn a_warm_vm_is_never_scaled_down_but_can_be_reclaimed() {
    let input = input(vec![warm("w1", None)], 0, &[("", 1)], 4);
    let plan = Plan::make(&input);
    assert_eq!(deleted(&plan), [""; 0]);
    assert_eq!(evicted(&plan), [""; 0]);
    assert_eq!(input.idle_reclaimable(), ["w1"]);
}

#[test]
fn nothing_is_added_while_tart_or_a_queue_does_not_answer() {
    let idle = || input(vec![], 0, &[("", 2)], 4);
    let held = Input {
        held_runtimes: BTreeSet::from([Tart]),
        ..idle()
    };
    let missing = Input {
        runtimes: BTreeSet::from([AppleContainer]),
        ..idle()
    };
    let unreadable = Input {
        failed_accounts: names(&["github"]),
        ..idle()
    };
    for input in [held, missing, unreadable] {
        assert_eq!(Plan::make(&input).warm_spawn, BTreeMap::new());
    }
}

#[test]
fn a_vm_on_its_way_to_the_pool_holds_its_room_and_serves_nothing() {
    let plan = Plan::make(&input(vec![in_flight(Cloning, None)], 0, &[("", 1)], 4));
    assert_eq!((plan.active, plan.target), (0, 0));

    let plan = Plan::make(&input(vec![busy("b1"), in_flight(Cloning, None)], 1, &[("", 1)], 3));
    assert_eq!(plan.slots.len(), 1);
    assert_eq!(plan.warm_spawn, BTreeMap::new());

    // It fills Tart, so `desired` alone starts nothing there.
    let mut full = input(vec![in_flight(Cloning, None)], 2, &[], 3);
    full.runtime_caps = jobs([(Tart, 1)]);
    assert_eq!(Plan::make(&full).slots, []);
}
