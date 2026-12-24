//! `ScalePlanDensityTests`: runtimes and images that differ in how many jobs an instance takes.

use std::collections::BTreeSet;

use kinhin_domain::RuntimeId::{self, AppleContainer, Docker, Host, Tart};
use kinhin_domain::VmPhase::Ready;
use kinhin_plan::scale::{Input, Plan, SingleRunnerTargets};

use crate::support::{count_on, deleted, fleet, named, names, record};

fn input(demand: &[(RuntimeId, i64)], images: &[(&str, i64)]) -> Input {
    let mut input = fleet(10, &[Tart, AppleContainer], &[("gh", demand)]);
    input.runners_per_vm = 2;
    input.image_demand = named(images);
    if !images.is_empty() {
        input.per_account.images = [("gh".to_owned(), named(images))].into();
    }
    input.single_runner = SingleRunnerTargets {
        runtimes: BTreeSet::from([AppleContainer, Docker, Host]),
        images: BTreeSet::new(),
        macos_images: Some(names(&["", "mac"])),
    };
    input
}

#[test]
fn containers_take_one_job_each_while_macos_vms_take_two() {
    let mut input = input(&[(Tart, 4), (AppleContainer, 3)], &[]);
    let plan = Plan::make(&input);
    assert_eq!((count_on(&plan, Tart), count_on(&plan, AppleContainer)), (2, 3));
    assert_eq!(plan.desired, 5);

    // Outside strict, one number applies everywhere.
    input.single_runner = SingleRunnerTargets::default();
    let plan = Plan::make(&input);
    assert_eq!((count_on(&plan, Tart), count_on(&plan, AppleContainer)), (2, 2));
    assert_eq!(plan.desired, 4);
}

#[test]
fn a_linux_image_gets_one_vm_per_job() {
    let plan = Plan::make(&input(&[(Tart, 4)], &[("linux", 2)]));
    let linux = plan.slots.iter().filter(|slot| slot.image.as_deref() == Some("linux"));
    assert_eq!(linux.count(), 2);
    assert_eq!(count_on(&plan, Tart), 3, "two Linux VMs, and a shared macOS one");
    assert_eq!(plan.desired, 3);
}

#[test]
fn image_demand_without_tart_demand_wants_nothing() {
    let plan = Plan::make(&input(&[(AppleContainer, 1)], &[("linux", 0)]));
    assert_eq!(plan.desired, 1);
}

#[test]
fn idle_containers_with_a_job_each_stay() {
    let mut input = input(&[(AppleContainer, 2)], &[]);
    input.records = ["a", "b"]
        .map(|id| record(id, Ready, Some("gh"), AppleContainer))
        .to_vec();
    let plan = Plan::make(&input);
    assert_eq!(deleted(&plan), [""; 0]);
    assert_eq!(plan.slots, []);
}
