//! `ScalePlanMinIdleTests`: a floor of registered, idle runners for each runtime and Tart image.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::RuntimeId::{AppleContainer, Docker, Tart};
use kinhin_domain::VmPhase::{self, Booting, Busy, Cloning, Ready, Registering, Warm};
use kinhin_domain::{RuntimeId, VmRecord};
use kinhin_plan::scale::{IdleKey, Input, Plan};

use crate::support::{aged, claims, deleted, described, fleet, jobs, named, names, record};

const NOTHING: [&str; 0] = [];

fn macos() -> IdleKey {
    IdleKey::image("macos-27")
}

fn xcode() -> IdleKey {
    IdleKey::image("xcode")
}

fn linux() -> IdleKey {
    IdleKey::runtime(AppleContainer)
}

fn vm(id: &str, phase: VmPhase, image: Option<&str>) -> VmRecord {
    VmRecord {
        image: image.map(str::to_owned),
        ..record(id, phase, Some("github"), Tart)
    }
}

fn container(id: &str, phase: VmPhase) -> VmRecord {
    record(id, phase, Some("github"), AppleContainer)
}

/// Tart for two instances and Apple container, the default, for six, in a fleet of ten.
fn input(records: Vec<VmRecord>, demand: &[(RuntimeId, i64)], floors: &[(IdleKey, i64)]) -> Input {
    let mut input = fleet(10, &[AppleContainer, Tart], &[]);
    if !demand.is_empty() {
        input.demand = [("github".to_owned(), demand.iter().copied().collect())].into();
    }
    input.records = records;
    input.runtime_caps = jobs([(Tart, 2), (AppleContainer, 6)]);
    input.min_idle = floors.iter().cloned().collect();
    input
}

fn started(input: &Input) -> Vec<String> {
    described(&Plan::make(input))
}

#[test]
fn floors_of_zero_change_nothing() {
    let busy = || vm("b1", Busy, Some("macos-27"));
    let ready = || container("r1", Ready);
    let mut queued = input(vec![busy()], &[(Tart, 2), (AppleContainer, 1)], &[]);
    queued.image_demand = named(&[("xcode", 1)]);
    for mut input in [
        input(vec![], &[], &[]),
        input(vec![busy(), ready()], &[], &[]),
        queued,
        input(vec![ready(), aged(container("r2", Ready), 1.0)], &[], &[]),
    ] {
        let without = Plan::make(&input);
        input.min_idle = [(macos(), 0), (xcode(), 0), (linux(), 0)].into();
        assert_eq!(Plan::make(&input), without);
    }
}

#[test]
fn an_idle_fleet_starts_one_runner_for_each_floor() {
    let plan = Plan::make(&input(vec![], &[], &[(macos(), 1), (xcode(), 1), (linux(), 1)]));
    assert_eq!(
        described(&plan),
        ["appleContainer/- idle", "tart/macos-27 idle", "tart/xcode idle"]
    );
    assert!(plan.slots.iter().all(|slot| slot.account == "github"));
    assert_eq!((plan.target, plan.desired), (3, 0));
}

#[test]
fn starting_and_idle_runners_meet_their_own_floor() {
    for phase in [Cloning, Booting, Registering, Ready] {
        let plan = Plan::make(&input(vec![vm("m1", phase, Some("macos-27"))], &[], &[(macos(), 1)]));
        assert_eq!(described(&plan), NOTHING, "{phase:?}");
        assert_eq!(deleted(&plan), NOTHING, "{phase:?}");
    }
    let other = input(vec![vm("x1", Ready, Some("xcode"))], &[], &[(macos(), 1)]);
    assert_eq!(started(&other), ["tart/macos-27 idle"]);
}

#[test]
fn a_warm_vm_is_claimed_for_a_top_up() {
    let mut warm = vm("w1", Warm, Some("macos-27"));
    warm.platform = None;
    let mut input = input(vec![warm], &[], &[(macos(), 1)]);
    input.warm.targets = named(&[("macos-27", 1)]);
    let plan = Plan::make(&input);
    assert_eq!(claims(&plan), ["w1"]);
    assert_eq!(described(&plan), ["tart/macos-27 idle"]);
    assert_eq!(plan.warm_spawn, BTreeMap::new(), "the pool fills in a later pass");
}

#[test]
fn a_busy_runner_is_replaced_at_once() {
    let macos_busy = || vm("m1", Busy, Some("macos-27"));
    assert_eq!(
        started(&input(vec![macos_busy()], &[], &[(macos(), 1)])),
        ["tart/macos-27 idle"]
    );
    assert_eq!(
        started(&input(vec![container("c1", Busy)], &[], &[(linux(), 1)])),
        ["appleContainer/- idle"]
    );
    // A scale set's queue counts the running job, which its busy runner covers: one replacement, not two.
    let mut scale_set = input(vec![macos_busy()], &[(Tart, 1)], &[(macos(), 1)]);
    scale_set.image_demand = named(&[("macos-27", 1)]);
    scale_set.includes_running = names(&["github"]);
    assert_eq!(started(&scale_set), ["tart/macos-27 idle"]);
}

#[test]
fn top_ups_stop_at_the_caps_and_take_turns() {
    // A busy VM leaves one of Tart's two slots.
    let one_left = input(
        vec![vm("m1", Busy, Some("macos-27"))],
        &[],
        &[(macos(), 1), (xcode(), 1)],
    );
    assert_eq!(started(&one_left), ["tart/macos-27 idle"]);

    let mut two = input(vec![], &[], &[(linux(), 2), (macos(), 2)]);
    two.bounds.max_runners = 2;
    assert_eq!(started(&two), ["appleContainer/- idle", "tart/macos-27 idle"]);

    // A VM on its way to the warm pool holds the other slot.
    let mut in_flight = vm("p1", Cloning, Some("xcode"));
    in_flight.pooled = Some(true);
    in_flight.platform = None;
    let full = input(vec![vm("m1", Busy, Some("macos-27")), in_flight], &[], &[(macos(), 1)]);
    assert_eq!(started(&full), NOTHING);
}

#[test]
fn a_runtime_that_cannot_start_gets_no_top_up() {
    let mut held = input(vec![], &[], &[(macos(), 1), (linux(), 1)]);
    held.held_runtimes = BTreeSet::from([Tart]);
    assert_eq!(started(&held), ["appleContainer/- idle"]);

    let mut missing = input(vec![], &[], &[(IdleKey::runtime(Docker), 1)]);
    missing.runtimes = BTreeSet::from([Tart]);
    assert_eq!(started(&missing), NOTHING);

    let mut detached = input(vec![], &[], &[(linux(), 1)]);
    detached.attached.clear();
    assert_eq!(started(&detached), NOTHING);
}

#[test]
fn queued_jobs_go_before_the_floors_and_do_not_fill_them() {
    let mut scarce = input(vec![], &[(AppleContainer, 2)], &[(macos(), 1)]);
    scarce.bounds.max_runners = 2;
    assert_eq!(started(&scarce), ["appleContainer/-", "appleContainer/-"]);

    let queued = input(vec![], &[(AppleContainer, 1)], &[(linux(), 1)]);
    assert_eq!(started(&queued), ["appleContainer/-", "appleContainer/- idle"]);

    let mut image = input(vec![], &[(Tart, 1)], &[(macos(), 1), (xcode(), 1)]);
    image.image_demand = named(&[("xcode", 1)]);
    assert_eq!(started(&image), ["tart/xcode", "tart/macos-27 idle"]);
}

#[test]
fn an_instance_of_min_runners_fills_the_default_runtimes_floor() {
    let mut input = input(vec![], &[], &[(linux(), 1)]);
    input.bounds.min_runners = 1;
    assert_eq!(started(&input), ["appleContainer/-"]);
}

#[test]
fn an_idle_runner_does_not_hide_another_images_job() {
    let mut input = input(vec![vm("m1", Ready, Some("macos-27"))], &[(Tart, 1)], &[(macos(), 1)]);
    input.image_demand = named(&[("xcode", 1)]);
    assert_eq!(started(&input), ["tart/xcode"]);
}

#[test]
fn a_busy_runner_does_not_steer_the_next_slot_to_another_image() {
    let mut input = input(vec![vm("m1", Busy, Some("macos-27"))], &[(Tart, 1)], &[(macos(), 1)]);
    input.image_demand = named(&[("macos-27", 1)]);
    input.runtime_caps.insert(Tart, 3);
    assert_eq!(started(&input), ["tart/macos-27", "tart/macos-27 idle"]);

    // Without a floor it does, as in Swift: the new VM clones the base image, which cannot take the job.
    input.min_idle.clear();
    assert_eq!(started(&input), ["tart/-"]);
}

#[test]
fn scale_down_keeps_the_floor() {
    let records = vec![
        vm("m1", Ready, Some("macos-27")),
        aged(vm("m2", Ready, Some("macos-27")), 1.0),
        aged(container("c1", Ready), 2.0),
    ];
    assert_eq!(
        deleted(&Plan::make(&input(records, &[], &[(macos(), 1)]))),
        ["m1", "c1"]
    );
}

#[test]
fn a_surplus_runner_makes_way_for_another_images_job() {
    let records = vec![vm("m1", Ready, Some("macos-27")), aged(vm("b1", Ready, None), 1.0)];
    let mut input = input(records, &[(Tart, 1)], &[(macos(), 1)]);
    input.image_demand = named(&[("xcode", 1)]);
    let plan = Plan::make(&input);
    assert_eq!(described(&plan), NOTHING, "Tart is full in this pass");
    assert_eq!(deleted(&plan), ["b1"]);
}

#[test]
fn a_floors_runner_does_not_make_way() {
    let records = vec![
        vm("m1", Ready, Some("macos-27")),
        aged(vm("x1", Ready, Some("xcode")), 1.0),
    ];
    let plan = Plan::make(&input(records, &[(Tart, 1)], &[(macos(), 1), (xcode(), 1)]));
    assert_eq!(described(&plan), NOTHING);
    assert_eq!(deleted(&plan), NOTHING);
}
