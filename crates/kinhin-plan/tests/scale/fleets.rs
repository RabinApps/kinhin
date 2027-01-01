//! Any fleet, also ones no config leads to.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{JobResources, RuntimeId, Timestamp, VmPhase, VmRecord};
use kinhin_plan::scale::{
    Borrow, Bounds, Budget, ContainerPool, ContainerPools, IdleKey, Input, MacosVms, OutsideRunners, PerAccount, Pins,
    SingleRunnerTargets, SizedJob, SizedJobs, SlotSize, WarmPool,
};
use proptest::collection::{btree_map, btree_set, vec};
use proptest::option;
use proptest::prelude::*;
use proptest::sample::select;

use crate::support::{at, record};

const ACCOUNTS: [&str; 3] = ["github", "alpha", "beta"];
const IMAGES: [&str; 3] = ["", "mac", "xcode"];
const POOLS: [&str; 2] = ["big", "small"];

fn runtime() -> impl Strategy<Value = RuntimeId> {
    select(RuntimeId::ALL)
}

fn name(names: &'static [&'static str]) -> impl Strategy<Value = String> {
    select(names).prop_map(str::to_owned)
}

fn counts(names: &'static [&'static str]) -> impl Strategy<Value = BTreeMap<String, i64>> {
    btree_map(name(names), 0_i64..4, 0..=names.len())
}

fn by_account<T: std::fmt::Debug>(values: impl Strategy<Value = T>) -> impl Strategy<Value = BTreeMap<String, T>> {
    btree_map(name(&ACCOUNTS), values, 0..=3)
}

fn dates() -> impl Strategy<Value = Vec<Timestamp>> {
    vec((0_u32..50).prop_map(|age| at(f64::from(age))), 0..4)
}

fn budget() -> impl Strategy<Value = Budget> {
    (0_i64..5, 0_i64..9).prop_map(|(cpu, memory_gb)| Budget::new(cpu, memory_gb))
}

fn key() -> impl Strategy<Value = IdleKey> {
    prop_oneof![
        name(&IMAGES).prop_map(IdleKey::image),
        name(&POOLS).prop_map(IdleKey::container_pool),
        runtime().prop_map(IdleKey::runtime),
    ]
}

/// Up to ten records, each of its own age.
fn records() -> impl Strategy<Value = Vec<VmRecord>> {
    let phase = prop_oneof![4 => select(VmPhase::ALL), 2 => Just(VmPhase::Ready), 1 => Just(VmPhase::Warm)];
    let place = (
        prop_oneof![2 => Just(Some(RuntimeId::Tart)), 2 => option::of(runtime())],
        option::of(name(&IMAGES)),
        option::of(name(&["big", "small", "gone"])),
        option::of(1_i64..9),
        option::of(1_i64..17),
    );
    let flags = (
        option::weighted(0.2, any::<bool>()),
        option::weighted(0.2, any::<bool>()),
    );
    vec((phase, option::weighted(0.8, name(&ACCOUNTS)), place, flags), 0..10).prop_map(|records| {
        let mut age = 100.0;
        let mut index = 0;
        let mut next = |(phase, platform, place, (pooled, retiring))| {
            let (runtime, image, pool, cpus, memory_gb): (Option<RuntimeId>, _, _, _, _) = place;
            index += 1;
            age = (age * 7.0) % 101.0;
            VmRecord {
                platform,
                runtime: runtime.map(|runtime| runtime.as_str().to_owned()),
                image,
                pool,
                cpus,
                memory_gb,
                pooled,
                retiring,
                created_at: at(age).into(),
                ..record(&format!("vm-{index}"), phase, None, RuntimeId::Tart)
            }
        };
        records.into_iter().map(&mut next).collect()
    })
}

fn containers() -> impl Strategy<Value = ContainerPools> {
    let pool = (budget(), option::of(0_i64..4)).prop_map(|(shape, max)| ContainerPool { shape, max });
    let named = (
        btree_map(name(&POOLS), pool, 1..=2),
        name(&["big", "small", "gone"]),
        option::of((0_i64..20, 0_i64..40).prop_map(|(cpu, memory_gb)| Budget::new(cpu, memory_gb))),
        counts(&POOLS),
        btree_set(name(&POOLS), 0..2),
    );
    let named = named.prop_map(|(pools, default_pool, budget, demand, unavailable)| ContainerPools {
        pools,
        default_pool,
        budget,
        demand,
        unavailable,
    });
    prop_oneof![Just(ContainerPools::default()), named]
}

fn borrow() -> impl Strategy<Value = Borrow> {
    (
        (0_i64..40, 0_i64..80),
        btree_map(runtime(), budget(), 0..=4),
        option::of(0_i64..6),
    )
        .prop_map(|((cpu, memory_gb), shapes, docker_max_slots)| Borrow {
            usable: Budget::new(cpu, memory_gb),
            shapes,
            docker_max_slots,
        })
}

fn single_runner() -> impl Strategy<Value = SingleRunnerTargets> {
    let images = || btree_set(name(&IMAGES), 0..3);
    let targets = (btree_set(runtime(), 0..3), images(), option::of(images()));
    let targets = targets.prop_map(|(runtimes, images, macos_images)| SingleRunnerTargets {
        runtimes,
        images,
        macos_images,
    });
    prop_oneof![Just(SingleRunnerTargets::default()), targets]
}

fn per_account() -> impl Strategy<Value = PerAccount> {
    let known = (
        by_account(counts(&POOLS)),
        by_account(counts(&IMAGES)),
        by_account(btree_map(key(), dates(), 0..4)),
    );
    let known = known.prop_map(|(container_pools, images, dates)| PerAccount {
        container_pools,
        images,
        dates,
    });
    prop_oneof![Just(PerAccount::default()), known]
}

fn warm() -> impl Strategy<Value = WarmPool> {
    (counts(&IMAGES), option::weighted(0.3, budget())).prop_map(|(targets, shape)| WarmPool {
        targets,
        shape,
        ..WarmPool::default()
    })
}

fn outside() -> impl Strategy<Value = OutsideRunners> {
    let runners = (by_account(btree_set(name(&IMAGES), 0..3)), any::<bool>(), any::<bool>());
    let runners = runners.prop_map(|(refused_images, in_containers, on_docker)| OutsideRunners {
        refused_images,
        in_containers,
        on_docker,
    });
    prop_oneof![2 => Just(OutsideRunners::default()), 1 => runners]
}

fn macos_vms() -> impl Strategy<Value = Option<MacosVms>> {
    let limit = (0_i64..4, btree_set(name(&IMAGES), 0..3));
    option::of(limit.prop_map(|(most, linux_images)| MacosVms { most, linux_images }))
}

type Limits = (
    Option<MacosVms>,
    Bounds,
    BTreeSet<RuntimeId>,
    BTreeMap<RuntimeId, i64>,
    BTreeSet<RuntimeId>,
    BTreeMap<RuntimeId, Budget>,
);

fn limits() -> impl Strategy<Value = Limits> {
    let bounds = (0_i64..5, 0_i64..15, 0_i64..15).prop_map(|(min_runners, max_runners, capacity)| Bounds {
        min_runners,
        max_runners,
        capacity,
    });
    (
        macos_vms(),
        bounds,
        btree_set(runtime(), 1..=4),
        btree_map(runtime(), 0_i64..7, 0..=4),
        btree_set(runtime(), 0..2),
        btree_map(runtime(), budget(), 0..3),
    )
}

/// Any input. Most of its parts are often absent, so that the plain cases are common too.
pub fn input() -> impl Strategy<Value = Input> {
    let accounts = || btree_set(name(&ACCOUNTS), 0..3);
    let queue = (
        by_account(btree_map(runtime(), 0_i64..6, 0..4)),
        accounts(),
        btree_set(name(&ACCOUNTS), 0..=3),
        prop_oneof![3 => Just(BTreeSet::new()), 1 => accounts()],
        by_account(btree_map(runtime(), dates(), 0..4)),
        per_account(),
        counts(&IMAGES),
        (vec(runtime(), 0..3), vec(name(&IMAGES), 0..3)),
    );
    let members = (
        1_i64..4,
        single_runner(),
        prop_oneof![Just(BTreeMap::new()), btree_map(key(), 0_i64..3, 0..4)],
        warm(),
        containers(),
        option::of(borrow()),
        (outside(), btree_set((name(&ACCOUNTS), runtime()), 0..2)),
    );
    (records(), queue, limits(), members, runtime()).prop_map(|(records, queue, limits, members, default_runtime)| {
        let (demand, includes_running, attached, failed_accounts, queue_dates, per_account, image_demand, pins) = queue;
        let (macos_vms, bounds, runtimes, runtime_caps, held_runtimes, shapes) = limits;
        let (runners_per_vm, single_runner, min_idle, warm, containers, borrow, (outside, refused)) = members;
        Input {
            now: at(60.0),
            records,
            demand,
            includes_running,
            attached,
            failed_accounts,
            queue_dates,
            per_account,
            image_demand,
            pins: Pins {
                runtimes: pins.0,
                images: pins.1,
            },
            runners_per_vm,
            single_runner,
            bounds,
            runtimes,
            default_runtime,
            runtime_caps,
            macos_vms,
            held_runtimes,
            shapes,
            min_idle,
            warm,
            containers,
            borrow,
            outside,
            refused,
            sized: SizedJobs::default(),
        }
    })
}

/// A size that few jobs differ in, so that instances and jobs match often.
fn slot_size() -> impl Strategy<Value = SlotSize> {
    let sizes = vec![(1, 2, true), (4, 4, true), (4, 8, false), (8, 16, true)];
    select(sizes).prop_map(|(cpu, memory_gb, names_memory)| SlotSize {
        request: JobResources {
            cpus: Some(cpu),
            memory_gb: names_memory.then_some(memory_gb),
        },
        budget: Budget::new(cpu, memory_gb),
    })
}

fn sized_job() -> impl Strategy<Value = SizedJob> {
    let date = option::weighted(0.9, 0_u32..50);
    let pin = option::weighted(0.1, 0_usize..5);
    (name(&ACCOUNTS), key(), slot_size(), date, pin).prop_map(|(account, key, size, age, pin)| SizedJob {
        account,
        key,
        size,
        enqueued_at: age.map(|age| at(f64::from(age))),
        pin,
    })
}

/// Any input, with jobs and instances that have a size of their own.
pub fn with_sizes() -> impl Strategy<Value = Input> {
    let budgets = || {
        let budget = (0_i64..30, 0_i64..60).prop_map(|(cpu, memory_gb)| Budget::new(cpu, memory_gb));
        btree_map(runtime(), budget, 0..=8)
    };
    let sized = (
        vec(sized_job(), 1..6),
        budgets(),
        budgets(),
        btree_map(runtime(), 0_i64..5, 0..2),
    );
    let sized = sized.prop_map(|(jobs, budgets, shares, most)| SizedJobs {
        jobs,
        budgets,
        shares,
        most,
    });
    let of_records = vec(option::weighted(0.3, slot_size()), 10);
    (input(), sized, of_records).prop_map(|(mut input, sized, of_records)| {
        for (record, size) in input.records.iter_mut().zip(of_records) {
            // Warm instances have the configured size.
            if let Some(size) = size.filter(|_| record.phase != VmPhase::Warm && record.pooled != Some(true)) {
                size.stamp(record);
            }
        }
        input.sized = sized;
        input
    })
}
