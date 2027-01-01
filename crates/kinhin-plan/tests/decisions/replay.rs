//! Makes each decision again.

use std::collections::BTreeMap;
use std::fmt::Debug;
use std::time::Duration;

use kinhin_domain::{ForgeRateLimit, RedactedText, RuntimeId, Timestamp};
use kinhin_plan::backoff::SpawnBackoff;
use kinhin_plan::cadence::{Activity, PollCadence, Slowdown};
use kinhin_plan::scale::{
    Borrow, Bounds, Budget, ContainerPool, ContainerPools, Disk, DiskAdmission, DiskShortage, Input, OutsideRunners,
    PerAccount, Pins, Plan, ScaleDown, SingleRunnerTargets, SizedJob, SizedJobs, Slot, WarmPool, admit_by_disk,
};

use crate::trace::{BackoffTrace, CadenceTrace, Decision, DiskTrace, InputTrace, Member, PlanTrace, QueueDate, Size};

/// How many decisions were made again.
#[derive(Clone, Copy, Debug, Default)]
pub struct Counts {
    pub plans: usize,
    pub disks: usize,
    pub cadences: usize,
    pub backoffs: usize,
    /// Of the plans, those that differ as [`counts_images_twice`] says.
    pub deviations: usize,
}

impl Counts {
    pub fn add(&mut self, other: Self) {
        self.plans += other.plans;
        self.disks += other.disks;
        self.cadences += other.cadences;
        self.backoffs += other.backoffs;
        self.deviations += other.deviations;
    }
}

/// One engine. What it remembers from pass to pass comes from its earlier lines.
#[derive(Default)]
pub struct Replay {
    pub counts: Counts,
    cadence: PollCadence,
}

fn same<T: Debug + PartialEq>(rust: &T, swift: &T) -> Result<(), String> {
    if rust == swift {
        return Ok(());
    }
    Err(format!("  swift: {swift:?}\n  rust:  {rust:?}"))
}

fn dates(dates: Vec<QueueDate>) -> Vec<Timestamp> {
    dates.into_iter().map(|date| date.0).collect()
}

impl Replay {
    pub fn check(&mut self, decision: Decision) -> Result<(), String> {
        match decision {
            Decision::Plan(trace) => self.plan(*trace),
            Decision::Disk(trace) => self.disk(trace),
            Decision::Cadence(trace) => self.cadence(trace),
            Decision::Backoff(trace) => self.backoff(&trace),
            Decision::Queue(_) | Decision::Start(_) | Decision::Skip(_) | Decision::Retire(_) => Ok(()),
        }
    }

    fn plan(&mut self, trace: PlanTrace) -> Result<(), String> {
        self.counts.plans += 1;
        let swift = Plan {
            desired: trace.plan.desired,
            target: trace.plan.target,
            active: trace.plan.active,
            unmet: trace.plan.unmet,
            slots: trace.plan.slots.into_iter().map(Slot::from).collect(),
            scale_down: if trace.plan.scale_down_held {
                ScaleDown::Held
            } else {
                ScaleDown::Delete(trace.plan.scale_down)
            },
            evict: trace.plan.evict,
            warm_spawn: trace.plan.warm_spawn,
        };
        let input = input(trace.input);
        let mut rust = Plan::make(&input);
        // Swift has no order for them, so the trace has them by name.
        rust.evict.sort();
        if rust != swift && counts_images_twice(&input) {
            self.counts.deviations += 1;
            return Ok(());
        }
        same(&rust, &swift)
    }

    fn disk(&mut self, trace: DiskTrace) -> Result<(), String> {
        self.counts.disks += 1;
        // The same slot has the same size, so any of them tells it.
        let sizes: Vec<(Slot, i64)> = trace
            .slots
            .into_iter()
            .map(|planned| (planned.slot.into(), planned.instance_gb))
            .collect();
        let size = |slot: &Slot| sizes.iter().find(|(planned, _)| planned == slot).unwrap().1;
        let disk = Disk {
            free_gb: trace.free_gb,
            reserve_gb: trace.reserve_gb,
        };
        let swift = DiskAdmission {
            admitted: trace.admitted.into_iter().map(Slot::from).collect(),
            blocked: trace.blocked.map(|blocked| DiskShortage {
                runtime: blocked.runtime,
                available_gb: blocked.available_gb,
                needed_gb: blocked.needed_gb,
            }),
        };
        let slots = sizes.iter().map(|(slot, _)| slot.clone()).collect();
        same(&admit_by_disk(slots, disk, size), &swift)
    }

    fn cadence(&mut self, trace: CadenceTrace) -> Result<(), String> {
        self.counts.cadences += 1;
        let activity = match (trace.paused, trace.idle) {
            (true, _) => Activity::Paused,
            (false, true) => Activity::Idle,
            (false, false) => Activity::Active,
        };
        let budget = trace.budget.map(|budget| ForgeRateLimit {
            remaining: budget.remaining,
            limit: budget.limit,
            reset_at: budget.reset_at.timestamp(),
        });
        let wait = self.cadence.next(trace.base, activity, budget, trace.now.timestamp());
        let slowdown = wait.slowdown.map(Slowdown::as_str).map(str::to_owned);
        same(&(wait.seconds, slowdown), &(trace.seconds, trace.slowdown))
    }

    fn backoff(&mut self, trace: &BackoffTrace) -> Result<(), String> {
        self.counts.backoffs += 1;
        // Swift notes failures after it counted them, so the lines of two at once can be in any order. Each says how many
        // there were.
        let mut backoff = SpawnBackoff::default();
        let reason: RedactedText = serde_json::from_str("\"failed\"").unwrap();
        let now = Timestamp::from_unix_seconds(0.0).unwrap();
        let waits = (0..trace.failures).map(|_| backoff.record_failure(trace.runtime, reason.clone(), now));
        same(&waits.last().map(f64::from), &Some(trace.hold_seconds))
    }
}

/// Whether Swift may ask for VMs that no job waits for, the one difference that is meant: with images that differ in their
/// runners per VM it counts the jobs of every image at the density of the base image too, and takes the larger number.
/// See "Suspected bugs in the Swift runtimes" in `docs/plans/rust-flutter/05-runtimes-images.md`.
fn counts_images_twice(input: &Input) -> bool {
    input.runners_per_vm > 1 && input.single_runner.depends_on_image()
}

fn input(trace: InputTrace) -> Input {
    let outside = trace.outside.unwrap_or_default();
    Input {
        records: trace.records,
        demand: trace.demand,
        includes_running: trace.includes_running,
        attached: trace.attached,
        failed_accounts: trace.failed_accounts,
        queue_dates: by_account(trace.queue_dates, |runtimes| {
            runtimes
                .into_iter()
                .map(|(runtime, created)| (runtime, dates(created)))
                .collect()
        }),
        per_account: PerAccount {
            container_pools: trace.account_container_pools,
            images: trace.account_images,
            dates: by_account(trace.account_dates, |members| {
                let entries = members.into_iter().map(Member::into_entry);
                entries.map(|(key, created)| (key, dates(created))).collect()
            }),
        },
        image_demand: trace.image_demand,
        pins: Pins {
            runtimes: trace.pinned_runtimes,
            images: trace.pinned_images,
        },
        runners_per_vm: trace.runners_per_vm,
        single_runner: trace
            .single_runner
            .map_or_else(SingleRunnerTargets::default, |single| SingleRunnerTargets {
                runtimes: single.runtimes,
                images: single.images,
                macos_images: single.macos_images,
            }),
        bounds: Bounds {
            min_runners: trace.min_runners,
            max_runners: trace.max_runners,
            capacity: trace.capacity,
        },
        runtimes: trace.runtimes,
        runtime_caps: trace.runtime_caps,
        held_runtimes: trace.held_runtimes,
        shapes: sizes(trace.shapes),
        min_idle: trace.min_idle.into_iter().map(Member::into_entry).collect(),
        warm: WarmPool {
            targets: trace.warm_pool,
            max_age: Duration::from_secs_f64(trace.warm_max_age),
            shape: trace.warm_shape.map(Budget::from),
            ..WarmPool::default()
        },
        containers: ContainerPools {
            pools: trace
                .container_pools
                .into_iter()
                .map(|(name, pool)| {
                    let shape = Budget::new(pool.cpus, pool.memory_gb);
                    (name, ContainerPool { shape, max: pool.max })
                })
                .collect(),
            default_pool: trace.default_container_pool,
            budget: trace.container_budget.map(Budget::from),
            demand: trace.container_pool_demand,
            unavailable: trace.unavailable_container_pools,
        },
        borrow: trace.borrow.map(|borrow| Borrow {
            usable: borrow.usable.into(),
            shapes: sizes(borrow.shapes),
            docker_max_slots: borrow.docker_max_slots,
        }),
        outside: OutsideRunners {
            refused_images: outside.refused_images,
            in_containers: outside.in_containers,
            on_docker: outside.on_docker,
        },
        sized: SizedJobs {
            jobs: trace.sized_jobs.into_iter().map(SizedJob::from).collect(),
            budgets: sizes(trace.job_budgets),
            shares: sizes(trace.job_shares),
            most: trace
                .docker_max_slots
                .map(|most| (RuntimeId::Docker, most))
                .into_iter()
                .collect(),
        },
        ..Input::new(trace.now.timestamp(), trace.default_runtime)
    }
}

fn sizes(sizes: BTreeMap<RuntimeId, Size>) -> BTreeMap<RuntimeId, Budget> {
    sizes
        .into_iter()
        .map(|(runtime, size)| (runtime, size.into()))
        .collect()
}

fn by_account<T, U>(values: BTreeMap<String, T>, change: impl Fn(T) -> U) -> BTreeMap<String, U> {
    values
        .into_iter()
        .map(|(account, value)| (account, change(value)))
        .collect()
}
