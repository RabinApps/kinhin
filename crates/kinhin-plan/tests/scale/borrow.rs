//! `BorrowIdleTests`: containers use the part of the host that other runtimes leave idle.
//!
//! The Swift tests load a config. These use the numbers it gives: 16 CPU and 64 GB, half for Tart (4 CPU, 8 GB a VM) and
//! half for containers (2 CPU, 4 GB each).

use std::collections::BTreeMap;

use kinhin_domain::RuntimeId::{self, AppleContainer, Docker, Host, Tart};
use kinhin_domain::VmPhase::{Busy, Cloning, Warm};
use kinhin_domain::VmRecord;
use kinhin_plan::scale::{Borrow, Budget, IdleKey, Input, Plan};

use crate::support::{claims, count_on, fleet, jobs, named, pool, record};

const SMALL: Budget = Budget::new(2, 4);

/// How the containers are configured.
#[derive(Clone, Copy, Debug, PartialEq)]
enum Linux {
    Unnamed,
    Pool,
    Docker,
}

const ALL: [(Linux, RuntimeId); 3] = [
    (Linux::Unnamed, AppleContainer),
    (Linux::Pool, AppleContainer),
    (Linux::Docker, Docker),
];

fn input(linux: Linux, demand: &[(RuntimeId, i64)], records: Vec<VmRecord>) -> Input {
    let runtime = if linux == Linux::Docker { Docker } else { AppleContainer };
    let mut input = fleet(20, &[Tart, runtime], &[("github", demand)]);
    input.records = records;
    input.runtime_caps = jobs([(Tart, 2), (runtime, 4)]);
    input.borrow = Some(Borrow {
        usable: Budget::new(16, 64),
        shapes: BTreeMap::from([(Tart, Budget::new(4, 8)), (runtime, SMALL)]),
        docker_max_slots: None,
    });
    if linux == Linux::Pool {
        input.containers.pools = [("small".to_owned(), pool(2, 4, None))].into();
        "small".clone_into(&mut input.containers.default_pool);
        let queued = input.demand["github"].get(&AppleContainer).copied().unwrap_or(0);
        input.containers.demand = named(&[("small", queued)]);
        input.containers.budget = Some(Budget::new(8, 32));
    }
    input
}

fn running(count: usize, runtime: RuntimeId) -> Vec<VmRecord> {
    let ids = (0..count).map(|index| format!("{}-{index}", runtime.as_str()));
    ids.map(|id| record(&id, Busy, None, runtime)).collect()
}

fn warm() -> VmRecord {
    record("warm", Warm, None, Tart)
}

fn starts(input: &Input, runtime: RuntimeId) -> usize {
    count_on(&Plan::make(input), runtime)
}

#[test]
fn several_instances_of_one_image_start_in_one_pass() {
    for (linux, runtime) in ALL {
        let mut input = input(linux, &[(runtime, 3)], vec![]);
        input.borrow = None;
        assert_eq!(starts(&input, runtime), 3, "{linux:?}");
    }
}

#[test]
fn containers_use_the_whole_idle_host_only_when_they_may_borrow() {
    for (linux, runtime) in ALL {
        let mut input = input(linux, &[(runtime, 10)], vec![]);
        assert_eq!(starts(&input, runtime), 8, "{linux:?}");
        input.borrow = None;
        assert_eq!(starts(&input, runtime), 4, "{linux:?}");
    }
}

#[test]
fn an_instance_started_larger_takes_its_own_room() {
    let mut larger = running(1, AppleContainer);
    larger[0].cpus = Some(10);
    larger[0].memory_gb = Some(40);
    let input = input(Linux::Unnamed, &[(AppleContainer, 10)], larger);
    // 6 CPU and 24 GB are left.
    assert_eq!(starts(&input, AppleContainer), 3);
}

#[test]
fn a_lender_keeps_room_for_its_jobs_up_to_its_share() {
    for (queued, vms, containers) in [(1, 1, 6), (10, 2, 4)] {
        let input = input(Linux::Pool, &[(AppleContainer, 10), (Tart, queued)], vec![]);
        assert_eq!(starts(&input, Tart), vms);
        assert_eq!(starts(&input, AppleContainer), containers);
    }
}

#[test]
fn a_lender_keeps_room_for_its_floor_and_its_warm_pool() {
    let mut floored = input(Linux::Docker, &[(Docker, 10)], vec![]);
    floored.min_idle = [(IdleKey::image("xcode"), 1), (IdleKey::runtime(Docker), 1)].into();
    assert_eq!(starts(&floored, Docker), 6);

    let mut missing = input(Linux::Docker, &[(Docker, 10)], vec![]);
    missing.warm.targets = named(&[("", 1)]);
    assert_eq!(starts(&missing, Docker), 6);

    for vm in [
        warm(),
        VmRecord {
            pooled: Some(true),
            phase: Cloning,
            ..warm()
        },
    ] {
        let mut present = input(Linux::Pool, &[(AppleContainer, 10)], vec![vm]);
        present.warm.targets = named(&[("", 1)]);
        assert_eq!(starts(&present, AppleContainer), 6);
    }
}

#[test]
fn a_lender_without_a_share_or_a_size_keeps_nothing() {
    let mut unshared = input(Linux::Docker, &[(Docker, 10), (Tart, 1)], vec![]);
    unshared.runtime_caps.remove(&Tart);
    unshared.held_runtimes = [Tart].into();
    assert_eq!(starts(&unshared, Docker), 8);

    let mut host = input(Linux::Docker, &[(Docker, 10), (Host, 1)], vec![]);
    host.runtimes.insert(Host);
    host.runtime_caps.insert(Host, 1);
    host.records = running(1, Host);
    assert_eq!(starts(&host, Docker), 8);
    assert_eq!(starts(&host, Host), 0, "its cap still binds");
}

#[test]
fn a_runtime_without_a_size_starts_nothing_while_borrowing() {
    let mut input = input(Linux::Docker, &[(Docker, 1)], vec![]);
    input.borrow = Some(Borrow {
        usable: Budget::new(16, 64),
        ..Borrow::default()
    });
    input.warm.targets = named(&[("", 1)]);
    assert_eq!(starts(&input, Docker), 0);
}

#[test]
fn tart_waits_while_its_room_is_borrowed() {
    let mut full = input(Linux::Pool, &[(Tart, 1)], running(8, AppleContainer));
    assert_eq!(starts(&full, Tart), 0);

    // min_runners do not overfill the host either.
    full.demand.clear();
    full.bounds.min_runners = 9;
    assert_eq!(starts(&full, Tart), 0);
    full.records.truncate(4);
    full.bounds.min_runners = 5;
    assert_eq!(starts(&full, Tart), 1);
}

#[test]
fn an_unclaimed_warm_vm_gives_way_to_a_slot_that_needs_its_room() {
    let mut records = running(6, AppleContainer);
    records.push(warm());
    let mut input = input(Linux::Pool, &[(Tart, 1)], records);
    input.warm.targets = named(&[("", 1)]);
    input.image_demand = named(&[("xcode", 1)]);
    let other = Plan::make(&input);
    assert_eq!(other.slots[0].image.as_deref(), Some("xcode"));
    assert_eq!(other.evict, ["warm"]);

    input.image_demand.clear();
    let same = Plan::make(&input);
    assert_eq!(claims(&same), ["warm"]);
    assert_eq!(same.evict, [""; 0]);
}

#[test]
fn the_warm_pool_fills_what_is_really_free() {
    for (containers, expected) in [(4, 2), (6, 1)] {
        let mut input = input(Linux::Pool, &[], running(containers, AppleContainer));
        input.warm.targets = named(&[("", 2)]);
        assert_eq!(Plan::make(&input).warm_spawn, named(&[("", expected)]));
    }
}

/// Apple container and Docker, both borrowing. `big` takes 8 CPU, the whole share of the container pools.
fn two_borrowers(queued: &[(&str, i64)]) -> Input {
    let total = queued.iter().map(|(_, jobs)| jobs).sum();
    let demand: &[(RuntimeId, i64)] = &[(AppleContainer, total), (Docker, 10)];
    let mut input = fleet(20, &[Docker, AppleContainer], &[("github", demand)]);
    input.runtime_caps = jobs([(AppleContainer, 4), (Docker, 4)]);
    input.borrow = Some(Borrow {
        usable: Budget::new(16, 64),
        shapes: BTreeMap::from([(AppleContainer, SMALL), (Docker, SMALL)]),
        docker_max_slots: None,
    });
    input.containers.pools = BTreeMap::from([
        ("small".to_owned(), pool(2, 4, None)),
        ("big".to_owned(), pool(8, 16, None)),
    ]);
    "small".clone_into(&mut input.containers.default_pool);
    input.containers.demand = named(queued);
    input.containers.budget = Some(Budget::new(8, 32));
    input
}

#[test]
fn a_named_pool_keeps_room_at_its_own_size() {
    let input = two_borrowers(&[("big", 1)]);
    assert_eq!(starts(&input, Docker), 4);
    assert_eq!(starts(&input, AppleContainer), 1);
}

#[test]
fn named_pools_keep_room_within_their_share_and_maximum() {
    // `big` comes first and takes the whole share.
    assert_eq!(starts(&two_borrowers(&[("big", 1), ("small", 1)]), Docker), 4);

    // Without a budget of their own, the host is their share. One small instance of the two is allowed.
    let mut capped = two_borrowers(&[("small", 2)]);
    capped.containers.budget = None;
    capped.containers.pools.insert("small".to_owned(), pool(2, 4, Some(1)));
    assert_eq!(starts(&capped, Docker), 7);
    assert_eq!(starts(&capped, AppleContainer), 1);
}

#[test]
fn the_other_limits_still_bind() {
    let mut capped = input(Linux::Pool, &[(AppleContainer, 10)], vec![]);
    capped.bounds.max_runners = 5;
    assert_eq!(starts(&capped, AppleContainer), 5);

    let mut pooled = input(Linux::Pool, &[(AppleContainer, 10)], vec![]);
    pooled.containers.pools.insert("small".to_owned(), pool(2, 4, Some(3)));
    assert_eq!(starts(&pooled, AppleContainer), 3);

    let mut slots = input(Linux::Docker, &[(Docker, 10)], vec![]);
    slots.borrow = slots.borrow.map(|borrow| Borrow {
        docker_max_slots: Some(6),
        ..borrow
    });
    assert_eq!(starts(&slots, Docker), 6);
}
