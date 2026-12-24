//! `ScalePlanRetiringTests`: a retiring instance takes room but counts as no runner.

use kinhin_domain::RuntimeId::Tart;
use kinhin_domain::VmPhase::{self, Busy, Cloning, Ready};
use kinhin_domain::VmRecord;
use kinhin_plan::scale::{IdleKey, Input, Plan};

use crate::support::{aged, deleted, fleet, jobs, names, record};

fn vm(id: &str, phase: VmPhase, age: f64) -> VmRecord {
    aged(record(id, phase, Some("bb"), Tart), age)
}

fn retiring() -> VmRecord {
    VmRecord {
        retiring: Some(true),
        ..vm("old", Ready, 0.0)
    }
}

fn input(records: Vec<VmRecord>, min_runners: i64) -> Input {
    let mut input = fleet(4, &[Tart], &[]);
    input.attached = names(&["bb"]);
    input.records = records;
    input.bounds.min_runners = min_runners;
    input
}

fn started(input: &Input) -> usize {
    Plan::make(input).slots.len()
}

#[test]
fn its_replacement_starts_beside_it() {
    assert_eq!(started(&input(vec![vm("old", Ready, 0.0)], 1)), 0);
    assert_eq!(started(&input(vec![retiring()], 1)), 1);
    let mut floored = input(vec![retiring()], 0);
    assert_eq!(started(&floored), 0, "no floor, no replacement");
    floored.min_idle = [(IdleKey::runtime(Tart), 1)].into();
    assert_eq!(started(&floored), 1);
}

#[test]
fn one_replacement_is_enough_and_neither_is_surplus() {
    for phase in [Cloning, Ready] {
        let plan = Plan::make(&input(vec![retiring(), vm("new", phase, 1.0)], 1));
        assert_eq!(plan.slots, []);
        assert_eq!(deleted(&plan), [""; 0], "{phase:?}");
    }
}

/// Apple allows two macOS VMs: a replacement never starts a third, nor passes `max_runners`.
#[test]
fn its_replacement_needs_room() {
    for (tart_cap, max, expected) in [(Some(2), 4, 0), (None, 2, 0), (Some(3), 4, 1)] {
        let mut input = input(vec![retiring(), vm("b", Busy, 1.0)], 2);
        input.runtime_caps = jobs(tart_cap.map(|cap| (Tart, cap)));
        input.bounds.max_runners = max;
        assert_eq!(started(&input), expected, "{tart_cap:?} {max}");
    }
}

#[test]
fn a_surplus_runner_still_goes() {
    let input = input(vec![retiring(), vm("a", Ready, 1.0), vm("b", Ready, 2.0)], 1);
    assert_eq!(deleted(&Plan::make(&input)), ["a"]);
    assert_eq!(input.idle_reclaimable(), ["a"]);
}
