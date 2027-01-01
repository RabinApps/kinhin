//! `ScalePlanTests`, and the plan of `SizingConfigEditorTests`.

use std::collections::BTreeSet;

use kinhin_domain::RuntimeId::{self, AppleContainer, Docker, Tart};
use kinhin_domain::VmPhase::{self, Booting, Busy, Cloning, Deleting, Failed, Ready};
use kinhin_domain::VmRecord;
use kinhin_plan::scale::{Budget, Input, Plan, ScaleDown, Slot, SlotReason};

use crate::support::{aged, count_on, deleted, fleet, jobs, names, record, runtimes};

const BOTH: &[RuntimeId] = &[Tart, AppleContainer];

fn on(id: &str, phase: VmPhase, runtime: RuntimeId) -> VmRecord {
    record(id, phase, Some("github"), runtime)
}

fn tart(records: &[(&str, VmPhase)], queued: i64) -> Input {
    let mut input = fleet(4, &[Tart], &[("github", &[(Tart, queued)])]);
    input.records = records.iter().map(|(id, phase)| on(id, *phase, Tart)).collect();
    input
}

#[test]
fn only_free_and_starting_instances_cover_queued_jobs() {
    for (records, queued, slots, target) in [
        // A busy instance's job has left the queue.
        (&[("a", Busy), ("b", Busy)][..], 2, 2, 4),
        (&[("a", Busy), ("b", Ready)], 1, 0, 2),
        (&[("a", Booting), ("b", Cloning)], 3, 1, 3),
        // On its way out: it neither serves nor takes room.
        (&[("a", Deleting), ("b", Failed)], 4, 4, 4),
        // Never past the cap.
        (&[("a", Busy), ("b", Busy), ("c", Busy)], 5, 1, 4),
    ] {
        let plan = Plan::make(&tart(records, queued));
        assert_eq!(plan.slots.len(), slots, "{records:?}");
        assert_eq!(plan.target, target, "{records:?}");
        assert_eq!(deleted(&plan), [""; 0], "{records:?}");
    }
}

#[test]
fn the_host_binds_before_max_runners() {
    let mut input = tart(&[], 9);
    input.bounds.max_runners = 8;
    input.bounds.capacity = 2;
    let plan = Plan::make(&input);
    assert_eq!((plan.slots.len(), plan.desired), (2, 2));
}

#[test]
fn several_runners_per_vm_need_fewer_instances() {
    let mut input = tart(&[("a", Busy)], 5);
    input.runners_per_vm = 2;
    assert_eq!(Plan::make(&input).slots.len(), 3);
}

#[test]
fn min_runners_start_on_the_default_runtime() {
    let mut input = fleet(4, &[Tart], &[]);
    input.bounds.min_runners = 2;
    assert_eq!(runtimes(&Plan::make(&input)), [Tart, Tart]);
}

#[test]
fn a_scale_sets_busy_instances_cover_their_own_jobs() {
    for (records, queued, slots) in [(&[("a", Busy), ("b", Busy)][..], 2, 0), (&[("a", Busy)], 3, 2)] {
        let mut input = tart(records, queued);
        input.includes_running = names(&["github"]);
        assert_eq!(Plan::make(&input).slots.len(), slots, "{records:?}");
    }
}

#[test]
fn a_scale_sets_busy_instance_does_not_cover_another_accounts_job() {
    let mut input = fleet(4, &[Tart], &[("classic", &[(Tart, 1)]), ("scaleset", &[(Tart, 1)])]);
    input.records = vec![record("s1", Busy, Some("scaleset"), Tart)];
    input.includes_running = names(&["scaleset"]);
    let slot = Slot {
        account: "classic".to_owned(),
        runtime: Tart,
        image: None,
        pool: None,
        claim: None,
        waits: false,
        reason: SlotReason::Fleet,
        size: None,
    };
    assert_eq!(Plan::make(&input).slots, [slot]);
}

#[test]
fn each_runtime_gets_instances_for_its_own_jobs() {
    let mut input = fleet(4, BOTH, &[("github", &[(Tart, 1), (AppleContainer, 1)])]);
    input.records = vec![on("a", Busy, Tart), on("b", Busy, AppleContainer)];
    assert_eq!(runtimes(&Plan::make(&input)), [AppleContainer, Tart], "ties go by name");

    // An idle container serves no Tart job.
    let mut input = fleet(4, BOTH, &[("github", &[(Tart, 1)])]);
    input.records = vec![on("a", Ready, AppleContainer)];
    let plan = Plan::make(&input);
    assert_eq!(runtimes(&plan), [Tart]);
    assert_eq!(deleted(&plan), [""; 0]);
}

#[test]
fn a_full_runtime_does_not_raise_the_target_or_spill_over() {
    let mut input = fleet(4, BOTH, &[("github", &[(AppleContainer, 2)])]);
    input.runtime_caps = jobs([(AppleContainer, 2), (Tart, 2)]);
    input.records = vec![on("a", Busy, AppleContainer), on("b", Busy, AppleContainer)];
    let plan = Plan::make(&input);
    assert_eq!((plan.slots.len(), plan.target), (0, 2));

    input.records = vec![];
    input.demand = [("github".to_owned(), jobs([(AppleContainer, 3)]))].into();
    let plan = Plan::make(&input);
    assert_eq!(runtimes(&plan), [AppleContainer, AppleContainer]);
    assert_eq!(plan.unmet, jobs([(AppleContainer, 3)]));
}

#[test]
fn a_held_runtime_starts_nothing() {
    let mut input = fleet(4, BOTH, &[("github", &[(Tart, 2), (AppleContainer, 1)])]);
    input.held_runtimes = BTreeSet::from([Tart]);
    assert_eq!(runtimes(&Plan::make(&input)), [AppleContainer]);

    input.demand.clear();
    input.bounds.min_runners = 1;
    assert_eq!(runtimes(&Plan::make(&input)), [], "nor for min_runners");
}

#[test]
fn a_new_instance_goes_to_the_account_with_the_most_unmet_demand() {
    let demand: &[(&str, &[(RuntimeId, i64)])] = &[("work", &[(Tart, 1)]), ("side", &[(Tart, 3)])];
    let mut input = fleet(4, &[Tart], demand);
    input.records = vec![record("a", Ready, Some("work"), Tart)];
    assert_eq!(Plan::make(&input).slots[0].account, "side");

    // work's busy instance covers nothing, so the two are equal and the first by name goes first.
    let mut input = fleet(4, &[Tart], &[("work", &[(Tart, 1)]), ("side", &[(Tart, 1)])]);
    input.records = vec![record("a", Busy, Some("work"), Tart)];
    let accounts: Vec<String> = Plan::make(&input).slots.into_iter().map(|slot| slot.account).collect();
    assert_eq!(accounts, ["side", "work"]);
}

#[test]
fn idle_instances_beyond_the_desired_count_go_oldest_first() {
    let mut input = fleet(4, &[Tart], &[]);
    let old = on("old", Ready, Tart);
    input.records = vec![aged(on("new", Ready, Tart), 10.0), old, on("busy", Busy, Tart)];
    assert_eq!(deleted(&Plan::make(&input)), ["old", "new"]);

    input.records.pop();
    input.bounds.min_runners = 1;
    assert_eq!(deleted(&Plan::make(&input)), ["old"]);
    assert_eq!(input.idle_reclaimable(), ["old"]);
}

#[test]
fn instances_of_the_same_age_go_in_the_order_of_the_records() {
    let mut input = fleet(4, &[Tart], &[]);
    input.records = ["b", "a", "c"].map(|id| on(id, Ready, Tart)).to_vec();
    assert_eq!(deleted(&Plan::make(&input)), ["b", "a", "c"]);
}

#[test]
fn an_instance_that_serves_a_queued_job_stays() {
    let mut input = fleet(4, BOTH, &[("github", &[(AppleContainer, 1)])]);
    input.records = vec![
        on("c1", Ready, AppleContainer),
        aged(on("t1", Ready, Tart), 1.0),
        on("t2", Busy, Tart),
        on("t3", Busy, Tart),
    ];
    assert_eq!(deleted(&Plan::make(&input)), ["t1"]);
}

#[test]
fn an_unreadable_queue_holds_the_scale_down() {
    let mut input = tart(&[("a", Ready)], 0);
    input.failed_accounts = names(&["github"]);
    assert_eq!(Plan::make(&input).scale_down, ScaleDown::Held);
    input.bounds.min_runners = 1;
    assert_eq!(
        Plan::make(&input).scale_down,
        ScaleDown::Delete(vec![]),
        "nothing to hold"
    );
}

// SizingConfigEditorTests.testMinRunnersTopUpStopsBesideALargerInstance
#[test]
fn min_runners_do_not_overfill_the_host_beside_a_larger_instance() {
    let mut input = fleet(5, &[Docker], &[]);
    input.bounds.max_runners = 10;
    input.bounds.min_runners = 3;
    input.runtime_caps = jobs([(Docker, 5)]);
    input.shapes = [(Docker, Budget::new(2, 4))].into();
    let mut large = on("large", Busy, Docker);
    large.cpus = Some(8);
    large.memory_gb = Some(16);
    input.records = vec![large];
    assert_eq!(count_on(&Plan::make(&input), Docker), 1);
}

// The records of PlacementTests name no runtime either.
#[test]
fn a_record_without_a_known_runtime_counts_for_the_default() {
    let mut input = fleet(4, BOTH, &[("github", &[(Tart, 1)])]);
    for runtime in [None, Some("firecracker".to_owned())] {
        let old = VmRecord {
            runtime,
            ..on("old", Ready, Tart)
        };
        input.records = vec![old];
        assert_eq!(Plan::make(&input).slots, []);
    }
}
