//! Fleets to decide about.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{RuntimeId, Timestamp, VmPhase, VmRecord};
use kinhin_plan::scale::{Bounds, Budget, ContainerPool, Input, Plan, ScaleDown, Slot, SlotReason};

/// When the oldest record was created. Decisions are made a minute later.
pub const EPOCH: f64 = 1_000_000.0;

pub fn at(age: f64) -> Timestamp {
    Timestamp::from_unix_seconds(EPOCH + age).unwrap()
}

pub fn record(id: &str, phase: VmPhase, account: Option<&str>, runtime: RuntimeId) -> VmRecord {
    let mut record = VmRecord::new(id, phase, at(0.0));
    record.platform = account.map(str::to_owned);
    record.set_runtime_id(Some(runtime));
    record
}

/// `record`, created `seconds` after the epoch.
pub fn aged(record: VmRecord, seconds: f64) -> VmRecord {
    VmRecord {
        created_at: at(seconds).into(),
        ..record
    }
}

pub fn jobs<K: Ord>(counts: impl IntoIterator<Item = (K, i64)>) -> BTreeMap<K, i64> {
    counts.into_iter().collect()
}

pub fn named(counts: &[(&str, i64)]) -> BTreeMap<String, i64> {
    jobs(counts.iter().map(|(name, count)| ((*name).to_owned(), *count)))
}

pub fn names(names: &[&str]) -> BTreeSet<String> {
    names.iter().map(|name| (*name).to_owned()).collect()
}

/// A fleet of at most `max` instances on `runtimes`, the first of which is the default. Without `demand` the account
/// `github` is attached, else the accounts in it.
pub fn fleet(max: i64, runtimes: &[RuntimeId], demand: &[(&str, &[(RuntimeId, i64)])]) -> Input {
    let mut input = Input::new(at(60.0), runtimes[0]);
    input.bounds = Bounds {
        min_runners: 0,
        max_runners: max,
        capacity: max,
    };
    input.runtimes = runtimes.iter().copied().collect();
    for (account, by_runtime) in demand {
        input
            .demand
            .insert((*account).to_owned(), jobs(by_runtime.iter().copied()));
    }
    input.attached = if demand.is_empty() {
        names(&["github"])
    } else {
        input.demand.keys().cloned().collect()
    };
    input
}

pub fn pool(cpu: i64, memory_gb: i64, max: Option<i64>) -> ContainerPool {
    ContainerPool {
        shape: Budget::new(cpu, memory_gb),
        max,
    }
}

pub fn runtimes(plan: &Plan) -> Vec<RuntimeId> {
    plan.slots.iter().map(|slot| slot.runtime).collect()
}

pub fn count_on(plan: &Plan, runtime: RuntimeId) -> usize {
    runtimes(plan).into_iter().filter(|other| *other == runtime).count()
}

pub fn claims(plan: &Plan) -> Vec<&str> {
    plan.claims().collect()
}

/// The instances to delete; none while the scale-down is held.
pub fn deleted(plan: &Plan) -> Vec<&str> {
    match &plan.scale_down {
        ScaleDown::Delete(ids) => ids.iter().map(String::as_str).collect(),
        ScaleDown::Held => vec![],
    }
}

/// Each slot's image or pool, with ` idle` for a floor; `-` without a name.
pub fn members(plan: &Plan) -> Vec<String> {
    plan.slots.iter().map(member).collect()
}

pub fn member(slot: &Slot) -> String {
    let name = slot.pool.as_deref().or(slot.image.as_deref()).unwrap_or("-");
    let suffix = if slot.reason == SlotReason::MinIdle {
        " idle"
    } else {
        ""
    };
    format!("{name}{suffix}")
}

/// Each slot as `<runtime>/<image or pool>`, in order.
pub fn described(plan: &Plan) -> Vec<String> {
    let slots = plan.slots.iter();
    slots
        .map(|slot| format!("{}/{}", slot.runtime.as_str(), member(slot)))
        .collect()
}
