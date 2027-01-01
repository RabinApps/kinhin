//! `ScalePlanSizedTests`: jobs that ask for their own size, one instance each, in room counted by CPUs and memory.

use std::collections::BTreeMap;

use kinhin_domain::RuntimeId::{AppleContainer, Docker, Tart};
use kinhin_domain::VmPhase::{Busy, Cloning, Ready, Registering, Warm};
use kinhin_domain::{JobResources, RuntimeId, VmPhase, VmRecord};
use kinhin_plan::scale::{Borrow, Budget, IdleKey, Input, MacosVms, Plan, Room, ScaleDown, SizedJob, SlotSize};

use crate::support::{aged, at, claims, deleted, fleet, jobs, names, pool, record};

fn size(cpus: i64, memory_gb: i64) -> SlotSize {
    let request = JobResources {
        cpus: Some(cpus),
        memory_gb: Some(memory_gb),
    };
    SlotSize {
        request,
        budget: Budget::new(cpus, memory_gb),
    }
}

fn job(cpus: i64, memory_gb: i64, age: f64) -> SizedJob {
    SizedJob {
        account: "a".to_owned(),
        key: IdleKey::image(""),
        size: size(cpus, memory_gb),
        enqueued_at: Some(at(age)),
        pin: None,
    }
}

fn job_on(key: IdleKey, cpus: i64, memory_gb: i64) -> SizedJob {
    SizedJob {
        key,
        ..job(cpus, memory_gb, 0.0)
    }
}

fn vm(id: &str, phase: VmPhase) -> VmRecord {
    let mut record = record(id, phase, Some("a"), Tart);
    (record.cpus, record.memory_gb) = (Some(4), Some(8));
    record
}

fn sized_vm(id: &str, phase: VmPhase, cpus: i64, memory_gb: i64) -> VmRecord {
    let mut record = vm(id, phase);
    size(cpus, memory_gb).stamp(&mut record);
    record
}

/// A Tart fleet of 4 CPU, 8 GB VMs on 16 CPUs and 32 GB, with room for four, and ordinary jobs of these ages.
fn input(records: Vec<VmRecord>, sized: Vec<SizedJob>, ordinary: &[f64]) -> Input {
    let count = i64::try_from(ordinary.len()).unwrap();
    let mut input = fleet(10, &[Tart], &[("a", &[(Tart, count)])]);
    input.bounds.capacity = 4;
    input.queue_dates = [(
        "a".to_owned(),
        [(Tart, ordinary.iter().copied().map(at).collect())].into(),
    )]
    .into();
    input.records = records;
    input.shapes = [(Tart, Budget::new(4, 8))].into();
    input.sized.budgets = [(Tart, Budget::new(16, 32))].into();
    input.sized.shares = input.sized.budgets.clone();
    input.sized.jobs = sized;
    input
}

/// The CPUs that each slot asked for.
fn cpus(plan: &Plan) -> Vec<Option<i64>> {
    plan.slots
        .iter()
        .map(|slot| slot.size.map(|size| size.budget.cpu))
        .collect()
}

fn started(records: Vec<VmRecord>, sized: Vec<SizedJob>, ordinary: &[f64]) -> Vec<Option<i64>> {
    cpus(&Plan::make(&input(records, sized, ordinary)))
}

#[test]
fn each_sized_job_gets_an_instance_of_its_size() {
    let plan = Plan::make(&input(vec![], vec![job(8, 16, 0.0), job(2, 4, 0.0)], &[]));
    let sizes: Vec<_> = plan.slots.iter().map(|slot| slot.size).collect();
    assert_eq!(sizes, [Some(size(8, 16)), Some(size(2, 4))]);
    assert_eq!((plan.desired, plan.target, plan.active), (2, 2, 0));
    assert_eq!(plan.unmet, jobs([(Tart, 2)]));
}

#[test]
fn a_started_instance_covers_its_job_and_no_other() {
    for phase in [Cloning, Registering, Ready] {
        let records = vec![sized_vm("s", phase, 8, 16)];
        assert_eq!(started(records, vec![job(8, 16, 0.0)], &[]), [], "{phase:?}");
    }
    let other = Plan::make(&input(vec![sized_vm("s", Ready, 8, 16)], vec![job(6, 16, 0.0)], &[]));
    assert_eq!(cpus(&other), [Some(6)]);
    assert_eq!(deleted(&other), ["s"]);
    let stranger = SizedJob {
        account: "b".to_owned(),
        ..job(8, 16, 0.0)
    };
    let stranger = Plan::make(&input(vec![sized_vm("s", Ready, 8, 16)], vec![stranger], &[]));
    assert_eq!(stranger.slots[0].account, "b");
}

#[test]
fn an_instance_that_took_another_job_is_replaced() {
    assert_eq!(
        started(vec![sized_vm("s", Busy, 4, 8)], vec![job(4, 8, 0.0)], &[]),
        [Some(4)]
    );
}

#[test]
fn an_ordinary_job_is_not_covered_by_a_sized_instance() {
    let plan = Plan::make(&input(vec![sized_vm("s", Ready, 4, 8)], vec![job(4, 8, 0.0)], &[0.0]));
    assert_eq!(cpus(&plan), [None]);
    assert_eq!(deleted(&plan), [""; 0]);
}

#[test]
fn room_is_counted_by_cpus_and_memory() {
    for (running, wanted, expected) in [
        ((12, 8), (6, 8), vec![]),
        ((4, 28), (4, 8), vec![]),
        ((12, 8), (4, 24), vec![Some(4)]),
    ] {
        let records = vec![sized_vm("s", Busy, running.0, running.1)];
        assert_eq!(
            started(records, vec![job(wanted.0, wanted.1, 0.0)], &[]),
            expected,
            "{running:?}"
        );
    }
}

#[test]
fn small_jobs_pack_past_the_configured_count() {
    let small: Vec<_> = (0..8).map(|age| job(2, 4, f64::from(age))).collect();
    let mut input = input(vec![], small, &[]);
    assert_eq!(Plan::make(&input).slots.len(), 8);
    input.bounds.max_runners = 3;
    assert_eq!(Plan::make(&input).slots.len(), 3);
}

/// testTheOrdinaryPlanSeesTheRoomALargeJobTakes, testAnOlderJobThatDoesNotFitKeepsItsRoom,
/// testAYoungerJobTakesWhatTheOrdinaryOnesLeave, testCoveredOrdinaryJobsAreNotAhead
#[test]
fn the_oldest_job_goes_first() {
    let busy = || ["one", "two", "three"].map(|id| vm(id, Busy)).to_vec();
    for (records, sized, ordinary, expected) in [
        (vec![], job(12, 8, 0.0), &[1.0, 2.0, 3.0][..], vec![Some(12), None]),
        // 4 CPUs are free, and kept for the older job.
        (busy(), job(8, 16, 0.0), &[1.0, 2.0], vec![]),
        (busy(), job(8, 16, 5.0), &[1.0, 2.0], vec![None]),
        (vec![], job(8, 16, 5.0), &[1.0, 2.0], vec![None, None, Some(8)]),
        (vec![], job(8, 16, 5.0), &[1.0, 2.0, 3.0], vec![None, None, None]),
        // The job of 1 has a runner, and that of 3 is younger.
        (vec![vm("r", Ready)], job(12, 24, 2.0), &[1.0, 3.0], vec![Some(12)]),
    ] {
        assert_eq!(
            started(records, vec![sized.clone()], ordinary),
            expected,
            "{sized:?} {ordinary:?}"
        );
    }
}

#[test]
fn a_pinned_or_undated_job_goes_first() {
    let pinned = |job| SizedJob { pin: Some(0), ..job };
    let undated = SizedJob {
        enqueued_at: None,
        ..job(16, 32, 0.0)
    };
    assert_eq!(started(vec![], vec![pinned(job(16, 32, 9.0))], &[1.0]), [Some(16)]);
    assert_eq!(started(vec![], vec![undated], &[1.0]), [Some(16)]);
    let two = vec![job(10, 8, 1.0), pinned(job(12, 8, 2.0))];
    assert_eq!(started(vec![], two, &[]), [Some(12)]);
}

#[test]
fn a_smaller_job_does_not_pass_an_older_one_that_waits_for_room() {
    let records = vec![sized_vm("b", Busy, 8, 8)];
    assert_eq!(started(records, vec![job(12, 8, 0.0), job(4, 8, 1.0)], &[]), []);
}

#[test]
fn an_idle_floor_gives_way() {
    let floor = vec![vm("old", Ready), aged(vm("busy", Busy), 1.0)];
    let mut input = input(floor, vec![job(12, 24, 0.0)], &[]);
    input.bounds.min_runners = 2;
    let plan = Plan::make(&input);
    // It starts once the room is free, and the floor does not take it back.
    assert_eq!((deleted(&plan), cpus(&plan)), (vec!["old"], vec![]));
    // Not while a busy one still stands in the way.
    input.sized.jobs = vec![job(16, 24, 0.0)];
    assert_eq!(deleted(&Plan::make(&input)), [""; 0]);
}

/// Only what is in the way goes, and no runner that a queued job counts on.
#[test]
fn an_idle_floor_that_is_not_in_the_way_stays() {
    let mut container = record("container", Ready, Some("a"), Docker);
    (container.cpus, container.memory_gb) = (Some(2), Some(4));
    let floor = vec![container, aged(vm("vm", Ready), 1.0)];
    let mut input = input(floor, vec![job(16, 32, 0.0)], &[]);
    input.runtimes.insert(Docker);
    input.bounds.min_runners = 2;
    assert_eq!(deleted(&Plan::make(&input)), ["vm"]);
    input.demand = [("a".to_owned(), jobs([(Tart, 1)]))].into();
    input.queue_dates = [("a".to_owned(), [(Tart, vec![at(3.0)])].into())].into();
    assert_eq!(deleted(&Plan::make(&input)), [""; 0]);
}

#[test]
fn an_unreadable_queue_deletes_nothing() {
    let records = || vec![sized_vm("s", Ready, 4, 8), vm("r", Ready)];
    let mut held = input(records(), vec![job(16, 32, 0.0)], &[]);
    held.failed_accounts = names(&["b"]);
    assert_eq!(Plan::make(&held).scale_down, ScaleDown::Held);
    // Nothing would go either way.
    held.records = vec![sized_vm("s", Ready, 16, 32)];
    assert_eq!(Plan::make(&held).scale_down, ScaleDown::Delete(vec![]));
}

#[test]
fn warm_vms_are_evicted_for_a_large_job() {
    let mut warm = vm("w", Warm);
    (warm.pooled, warm.platform) = (Some(true), None);
    let mut fleet = input(vec![warm], vec![job(14, 16, 0.0)], &[]);
    fleet.warm.targets = [(String::new(), 1)].into();
    fleet.now = at(1.0);
    let plan = Plan::make(&fleet);
    assert_eq!(cpus(&plan), [Some(14)]);
    assert_eq!(plan.evict, ["w"]);
    // A warm VM has the configured size.
    assert_eq!(claims(&plan), [""; 0]);
    assert_eq!(plan.warm_spawn, BTreeMap::new());
}

#[test]
fn a_held_or_missing_runtime_starts_nothing() {
    let mut held = input(vec![], vec![job(4, 8, 0.0)], &[]);
    held.held_runtimes = [Tart].into();
    assert_eq!(Plan::make(&held).slots, []);
    held.held_runtimes.clear();
    held.runtimes.clear();
    assert_eq!(Plan::make(&held).slots, []);
}

#[test]
fn the_slots_of_docker_and_the_limits_of_a_pool_hold() {
    let on = |runtime: RuntimeId, sized: Vec<SizedJob>| {
        let mut input = input(vec![], sized, &[]);
        input.runtimes = [runtime].into();
        input.sized.budgets = [(runtime, Budget::new(8, 8))].into();
        input
    };
    let mut docker = on(Docker, vec![job_on(IdleKey::runtime(Docker), 1, 1); 2]);
    assert_eq!(Plan::make(&docker).slots.len(), 2);
    docker.sized.most = jobs([(Docker, 1)]);
    assert_eq!(Plan::make(&docker).slots.len(), 1);

    let key = || IdleKey::container_pool("p");
    let mut pools = on(AppleContainer, vec![job_on(key(), 1, 2); 2]);
    pools.containers.pools = [("p".to_owned(), pool(2, 4, Some(1)))].into();
    "p".clone_into(&mut pools.containers.default_pool);
    let plan = Plan::make(&pools);
    assert_eq!(plan.slots.len(), 1);
    assert_eq!(plan.slots[0].pool.as_deref(), Some("p"));
    pools.containers.unavailable = names(&["p"]);
    assert_eq!(Plan::make(&pools).slots, []);
    pools.containers.unavailable.clear();
    // A record without a size counts at that of its pool.
    pools.containers.pools = [("p".to_owned(), pool(2, 4, None))].into();
    pools.records = vec![VmRecord {
        pool: Some("p".to_owned()),
        ..record("r", Busy, None, AppleContainer)
    }];
    pools.sized.jobs = vec![job_on(key(), 7, 2)];
    assert_eq!(Plan::make(&pools).slots, []);
    pools.sized.jobs = vec![job_on(key(), 6, 2)];
    assert_eq!(Plan::make(&pools).slots.len(), 1);
}

/// A container may take the room that Tart leaves idle, but a job larger than its own share holds nothing back.
#[test]
fn borrowed_room_is_for_who_fits_now() {
    for (cpus_asked, expected) in [(12, vec![Some(12), None]), (14, vec![None])] {
        let sized = vec![job_on(IdleKey::runtime(Docker), cpus_asked, 8)];
        let mut input = input(vec![], sized, &[5.0]);
        input.runtimes = [Tart, Docker].into();
        input.runtime_caps = jobs([(Tart, 2), (Docker, 4)]);
        input.sized.shares = [(Docker, Budget::new(8, 16)), (Tart, Budget::new(8, 16))].into();
        input.shapes.insert(Docker, Budget::new(2, 4));
        input.borrow = Some(Borrow {
            usable: Budget::new(16, 32),
            shapes: input.shapes.clone(),
            docker_max_slots: None,
        });
        assert_eq!(cpus(&Plan::make(&input)), expected, "{cpus_asked}");
    }
}

/// macOS refuses a third VM, also while one of the two is on its way out. No Swift test: Swift does not know this limit.
#[test]
fn a_sized_macos_vm_waits_for_the_room_of_another() {
    let macos = |records, sized: Vec<SizedJob>| {
        let mut input = input(records, sized, &[]);
        input.macos_vms = Some(MacosVms {
            most: 2,
            linux_images: names(&["linux"]),
        });
        let slots = Plan::make(&input).slots;
        slots.iter().map(|slot| slot.waits).collect::<Vec<_>>()
    };
    let three = |key: &str| vec![job_on(IdleKey::image(key), 4, 8); 3];
    assert_eq!(macos(vec![], three("")), [false, false]);
    assert_eq!(macos(vec![], three("linux")), [false; 3]);
    let two = || vec![vm("one", Busy), vm("two", Busy)];
    assert_eq!(macos(two(), three("")), [false; 0]);
    let warm = VmRecord {
        platform: None,
        ..vm("warm", Warm)
    };
    assert_eq!(macos(vec![vm("one", Busy), warm], three("")), [true]);
}

#[test]
fn an_idle_reclaim_takes_a_sized_instance_and_counts_it_for_no_floor() {
    let mut idle = input(vec![sized_vm("s", Ready, 4, 8), vm("r", Ready)], vec![], &[]);
    idle.bounds.min_runners = 1;
    assert_eq!(idle.idle_reclaimable(), ["s"]);
}

#[test]
fn placement_gives_an_ordinary_job_no_sized_instance() {
    let mut fleet = input(vec![sized_vm("s", Ready, 12, 8)], vec![], &[]);
    fleet.bounds.max_runners = 4;
    let key = IdleKey::image("");
    let mut room = Room::new(&fleet);
    assert!(room.claim_sized(
        &key,
        JobResources {
            cpus: Some(4),
            memory_gb: Some(8)
        }
    ));
    assert!(!room.claim_sized(&key, JobResources::default()));
    assert!(!room.claim(&key));
}

/// testPlacementFindsTheInstanceOfASizedJobOnce
#[test]
fn placement_finds_the_instance_of_a_sized_job_once() {
    let mut started = sized_vm("s", Ready, 12, 8);
    started.platform = Some("a".to_owned());
    let size = started.requested.unwrap();
    let fleet = input(vec![started], vec![], &[]);
    let (key, mut room) = (IdleKey::image(""), Room::new(&fleet));
    for (account, size, expected) in [
        ("a", JobResources::default(), false),
        ("b", size, false),
        ("a", size, true),
        ("a", size, false),
    ] {
        assert_eq!(room.claim_started(account, &key, size), expected, "{account} {size:?}");
    }
}
