//! `ScalePlanAccountMemberTests`: several accounts with named container pools or Tart images. An instance registers with
//! an account that has jobs for its pool or image, and does not cover another account's job.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::RuntimeId::{self, AppleContainer, Tart};
use kinhin_domain::VmPhase::{self, Busy, Cloning, Ready};
use kinhin_domain::VmRecord;
use kinhin_plan::scale::{IdleKey, Input, Plan};

use crate::support::{at, deleted, fleet, jobs, member, named, names, pool, record};

type Jobs<'a> = &'a [(&'a str, &'a [(&'a str, i64)])];

const ONE_EACH: Jobs<'_> = &[("alpha", &[("app", 1)]), ("beta", &[("native", 1)])];
const ONE_IMAGE_EACH: Jobs<'_> = &[("alpha", &[("app", 1)]), ("beta", &[("", 1)])];
const ORDERS: [[&str; 2]; 2] = [["alpha", "beta"], ["beta", "alpha"]];

fn vm(id: &str, account: &str, runtime: RuntimeId, name: &str, phase: VmPhase) -> VmRecord {
    let name = Some(name.to_owned());
    let mut record = record(id, phase, Some(account), runtime);
    if runtime == Tart {
        record.image = name;
    } else {
        record.pool = name;
    }
    record
}

fn key(runtime: RuntimeId, name: &str) -> IdleKey {
    if runtime == Tart {
        IdleKey::image(name)
    } else {
        IdleKey::container_pool(name)
    }
}

/// `queued` jobs per account and member, and the accounts in `order`, the one with the oldest jobs first.
fn input(runtime: RuntimeId, queued: Jobs<'_>, order: [&str; 2]) -> Input {
    let mut input = fleet(7, &[runtime], &[]);
    input.attached = names(&["alpha", "beta"]);
    let mut by_member: BTreeMap<String, i64> = BTreeMap::new();
    let mut by_account = BTreeMap::new();
    for (account, members) in queued {
        let created = at(if *account == order[0] { 0.0 } else { 1.0 });
        let total: i64 = members.iter().map(|(_, count)| count).sum();
        input.demand.insert((*account).to_owned(), jobs([(runtime, total)]));
        let dates = |count: i64| vec![created; usize::try_from(count).unwrap()];
        input
            .queue_dates
            .insert((*account).to_owned(), [(runtime, dates(total))].into());
        let by_key = members.iter().map(|(name, count)| (key(runtime, name), dates(*count)));
        input.per_account.dates.insert((*account).to_owned(), by_key.collect());
        by_account.insert((*account).to_owned(), named(members));
        for (name, count) in *members {
            *by_member.entry((*name).to_owned()).or_default() += count;
        }
    }
    if runtime == Tart {
        input.image_demand = by_member;
        input.per_account.images = by_account;
    } else {
        input.containers.demand = by_member;
        input.per_account.container_pools = by_account;
        input.containers.pools = BTreeMap::from([
            ("native".to_owned(), pool(2, 4, None)),
            ("app".to_owned(), pool(2, 4, None)),
        ]);
        "native".clone_into(&mut input.containers.default_pool);
    }
    input
}

fn containers(queued: Jobs<'_>) -> Input {
    input(AppleContainer, queued, ORDERS[0])
}

fn limit_app(input: &mut Input, max: i64) {
    input.containers.pools.insert("app".to_owned(), pool(2, 4, Some(max)));
}

/// Each slot as `<account>/<member>`, sorted.
fn placed(plan: &Plan) -> Vec<String> {
    let slots = plan.slots.iter();
    let mut placed: Vec<String> = slots.map(|slot| format!("{}/{}", slot.account, member(slot))).collect();
    placed.sort();
    placed
}

/// What the next pass deletes, with the slots of `plan` starting.
fn deleted_next(plan: &Plan, mut input: Input) -> BTreeSet<String> {
    for (index, slot) in plan.slots.iter().enumerate() {
        let name = slot.pool.as_deref().or(slot.image.as_deref()).unwrap_or_default();
        let id = format!("new-{index}");
        input.records.push(vm(&id, &slot.account, slot.runtime, name, Cloning));
    }
    let next = Plan::make(&input);
    deleted(&next).into_iter().map(str::to_owned).collect()
}

#[test]
fn a_runner_registers_with_the_account_queued_for_its_member() {
    assert_eq!(
        placed(&Plan::make(&containers(&[("alpha", &[("app", 1)])]))),
        ["alpha/app"]
    );
    for order in ORDERS {
        let plan = Plan::make(&input(AppleContainer, ONE_EACH, order));
        assert_eq!(placed(&plan), ["alpha/app", "beta/native"], "{order:?}");
        let plan = Plan::make(&input(Tart, ONE_IMAGE_EACH, order));
        assert_eq!(placed(&plan), ["alpha/app", "beta/-"], "{order:?}");
    }
}

#[test]
fn within_a_member_the_oldest_uncovered_job_is_served_first() {
    let queued: Jobs<'_> = &[("alpha", &[("app", 2)]), ("beta", &[("app", 2)])];
    for order in ORDERS {
        let mut input = input(AppleContainer, queued, order);
        limit_app(&mut input, 1);
        assert_eq!(placed(&Plan::make(&input)), [format!("{}/app", order[0])]);
    }
}

#[test]
fn a_full_pool_does_not_push_its_account_into_another() {
    let mut more = containers(&[("alpha", &[("app", 3)]), ("beta", &[("native", 1)])]);
    limit_app(&mut more, 2);
    assert_eq!(placed(&Plan::make(&more)), ["alpha/app", "alpha/app", "beta/native"]);

    let app = |id| vm(id, "alpha", AppleContainer, "app", Busy);
    let mut busy = containers(ONE_EACH);
    limit_app(&mut busy, 2);
    busy.records = vec![app("a1"), app("a2")];
    assert_eq!(placed(&Plan::make(&busy)), ["beta/native"]);

    // One of the two has gone.
    busy.records = vec![app("a1"), vm("i", "alpha", AppleContainer, "native", Ready)];
    assert_eq!(placed(&Plan::make(&busy)), ["alpha/app", "beta/native"]);
}

#[test]
fn runners_registered_with_the_wrong_account_are_replaced() {
    for (runtime, queued, other) in [(AppleContainer, ONE_EACH, "native"), (Tart, ONE_IMAGE_EACH, "")] {
        let mut input = input(runtime, queued, ORDERS[0]);
        input.records = vec![
            vm("b", "beta", runtime, "app", Ready),
            vm("a", "alpha", runtime, other, Ready),
        ];
        let plan = Plan::make(&input);
        let shown = if other.is_empty() { "-" } else { other };
        assert_eq!(placed(&plan), ["alpha/app".to_owned(), format!("beta/{shown}")]);
        assert_eq!(deleted_next(&plan, input), names(&["a", "b"]));
    }
}

#[test]
fn a_runner_without_an_account_serves_any() {
    let mut input = containers(ONE_EACH);
    input.records = vec![VmRecord {
        platform: None,
        ..vm("x", "", AppleContainer, "app", Ready)
    }];
    assert_eq!(placed(&Plan::make(&input)), ["beta/native"]);
}

/// Nothing waits for `app`, so the account with the fewest instances gets it. A busy one counts too.
#[test]
fn a_top_up_goes_to_the_account_with_the_fewest_instances() {
    let mut input = containers(&[]);
    let native = |id, account, phase| vm(id, account, AppleContainer, "native", phase);
    input.records = vec![
        native("a1", "alpha", Busy),
        native("a2", "alpha", Busy),
        native("a3", "alpha", Busy),
        native("b1", "beta", Ready),
    ];
    input.min_idle = [(IdleKey::container_pool("app"), 1)].into();
    assert_eq!(placed(&Plan::make(&input)), ["beta/app idle"]);
}

#[test]
fn a_top_up_is_not_steered_by_another_members_jobs() {
    for (runtime, queued, other) in [
        (AppleContainer, &[("beta", &[("native", 1)][..])], "beta/native"),
        (Tart, &[("beta", &[("", 1)][..])], "beta/-"),
    ] {
        let mut input = input(runtime, queued, ORDERS[0]);
        input.min_idle = [(key(runtime, "app"), 1)].into();
        assert_eq!(placed(&Plan::make(&input)), ["alpha/app idle", other]);
    }
}
