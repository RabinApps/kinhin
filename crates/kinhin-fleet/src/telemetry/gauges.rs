//! What there is at the moment: `publishTelemetry` and its neighbours in `FleetEngine+Telemetry.swift`. A line that nobody
//! can measure is left out, never shown as zero.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Arc;
use std::sync::atomic::Ordering;

use kinhin_core::telemetry::{Attributes, Counter, Gauge, Series, attribute};
use kinhin_domain::{RuntimeId, VmPhase};
use kinhin_plan::healing::Outcome;

use crate::fleet::{Fleet, supervised};
use crate::lock::lock;
use crate::status::QueuedJob;
use crate::usage::Usage;

const MEBIBYTE: f64 = 1_048_576.0;
const GIBIBYTE: f64 = 1_073_741_824.0;

/// What the runners of one kind use.
#[derive(Default)]
struct Used {
    cpu: Vec<f64>,
    memory: Vec<f64>,
    memory_limit: Vec<f64>,
}

impl Fleet {
    /// Publishes what the engine knows without asking anyone.
    pub(crate) fn show_gauges(&self) {
        if !self.telemetry().is_on() {
            return;
        }
        let status = self.board.read();
        let records = self.store.all();
        let active = records.iter().filter(|record| record.phase.is_active()).count();
        let mut workers = BTreeMap::<Attributes, usize>::new();
        for record in &records {
            let mut kind = self.kind_of(Some(record));
            kind.insert(attribute::STATE, record.phase.as_str().to_owned());
            *workers.entry(kind).or_default() += 1;
        }
        let mut warm = BTreeMap::<Attributes, usize>::new();
        for record in records.iter().filter(|record| record.phase == VmPhase::Warm) {
            *warm.entry(self.kind_of(Some(record))).or_default() += 1;
        }
        let warm = warm.into_iter().map(|(kind, count)| line(kind, number(count)));
        let jobs = records.iter().map(|record| {
            let named = record.running_jobs.as_ref().map(Vec::len);
            named.unwrap_or_else(|| usize::from(record.job.is_some()))
        });
        let capacity = status.capacity_by_runtime.iter();
        let capacity = capacity.map(|(runtime, cap)| line(pool(*runtime), number(*cap)));
        for (gauge, series) in [
            (
                Gauge::Workers,
                workers
                    .into_iter()
                    .map(|(kind, count)| line(kind, number(count)))
                    .collect(),
            ),
            (Gauge::WarmSize, warm.collect()),
            (Gauge::FleetDesired, one(number(status.desired))),
            (Gauge::FleetActive, one(number(active))),
            (Gauge::PoolCapacity, capacity.collect()),
            (Gauge::FleetPaused, one(f64::from(u8::from(status.paused)))),
            (Gauge::FleetRunning, one(f64::from(u8::from(status.running)))),
            (Gauge::JobsActive, one(number(jobs.sum::<usize>()))),
        ] {
            self.telemetry().publish(gauge, series);
        }
        self.show_budgets();
        self.show_health(status.disk_pressure_notice.is_some());
        self.show_healing();
    }

    /// The requests that the forges still allow.
    fn show_budgets(&self) {
        let (mut remaining, mut limits) = (Vec::new(), Vec::new());
        for (account, forge) in self.forges() {
            if let Some(limit) = forge.rate_limit() {
                let attributes = Attributes::from([
                    (attribute::FORGE, forge.id().as_str().to_owned()),
                    (attribute::ACCOUNT, account),
                ]);
                remaining.push(line(attributes.clone(), limit.remaining.into()));
                limits.push(line(attributes, limit.limit.into()));
            }
        }
        self.telemetry().publish(Gauge::RateLimitRemaining, remaining);
        self.telemetry().publish(Gauge::RateLimitLimit, limits);
    }

    /// How the engine is, and what keeps it from starting instances.
    fn show_health(&self, has_full_disk: bool) {
        let now = self.now.get();
        let uptime = now.seconds_since(self.now.started()).max(0.0);
        self.telemetry().publish(Gauge::DaemonUptime, one(uptime));
        let last = *lock(&self.reports.last_pass);
        let last = last
            .into_iter()
            .map(|last| line(Attributes::new(), last.unix_seconds()));
        self.telemetry().publish(Gauge::ReconcileLastSuccess, last.collect());
        let held = lock(&self.backoff).held(now);
        let mut holds: Vec<_> = held
            .into_iter()
            .map(|runtime| {
                let mut attributes = pool(runtime);
                attributes.insert(attribute::HOLD_REASON, "backoff".to_owned());
                line(attributes, 1.0)
            })
            .collect();
        if has_full_disk {
            let reason = (attribute::HOLD_REASON, "disk_pressure".to_owned());
            holds.push(line(Attributes::from([reason]), 1.0));
        }
        self.telemetry().publish(Gauge::SpawnHeld, holds);
    }

    /// The repairs that wait, and those that ended since the last time.
    fn show_healing(&self) {
        let events = self.healing_status(true).events;
        let pending = events.iter().filter(|event| event.outcome == Outcome::Pending).count();
        self.telemetry().publish(Gauge::HealingPending, one(number(pending)));
        let ended = events
            .iter()
            .filter(|event| matches!(event.outcome, Outcome::Succeeded | Outcome::Failed));
        let ids: BTreeSet<_> = ended.clone().map(|event| event.id.clone()).collect();
        // The journal outlives the engine: what had ended before is history.
        let Some(counted) = lock(&self.reports.healed).replace(ids) else {
            return;
        };
        for event in ended.filter(|event| !counted.contains(&event.id)) {
            let result = (attribute::HEALING_RESULT, event.outcome.as_str().to_owned());
            self.telemetry()
                .count(Counter::HealingActions, Attributes::from([result]));
        }
    }

    /// Publishes the queue that the forges just told: how many jobs wait in each account, and those jobs, the oldest first.
    pub(crate) fn show_queue_gauges<'a>(
        &self,
        by_account: impl Iterator<Item = (&'a String, usize)>,
        jobs: &[QueuedJob],
    ) {
        let depths = by_account.map(|(account, count)| {
            let attributes = Attributes::from([(attribute::ACCOUNT, account.clone())]);
            line(attributes, number(count))
        });
        self.telemetry().publish(Gauge::QueueDepth, depths.collect());
        let mut pools = BTreeMap::<Attributes, usize>::new();
        for job in jobs {
            *pools.entry(pool(job.pool)).or_default() += 1;
        }
        let pools = pools.into_iter().map(|(pool, count)| line(pool, number(count)));
        self.telemetry().publish(Gauge::QueueDepthByPool, pools.collect());
        // Those without a date come last.
        let oldest = jobs.first().and_then(|job| job.enqueued_at);
        let age = oldest.map(|oldest| self.now.get().seconds_since(oldest).max(0.0));
        let age = age.into_iter().map(|age| line(Attributes::new(), age));
        self.telemetry().publish(Gauge::QueueAge, age.collect());
    }

    /// Measures what is in use beside the caller, and publishes it.
    pub(crate) fn measure(self: &Arc<Self>) {
        if !self.telemetry().is_on() || self.reports.is_measuring.swap(true, Ordering::AcqRel) {
            return;
        }
        let fleet = Arc::clone(self);
        self.tasks.spawn(async move {
            let worker = Arc::clone(&fleet);
            // One that breaks down shows nothing new. The next pass tries again.
            let _ = supervised(&fleet.tasks, async move { worker.measure_now().await }).await;
            fleet.reports.is_measuring.store(false, Ordering::Release);
        });
    }

    async fn measure_now(self: &Arc<Self>) {
        let free = Arc::clone(&self.parts.free_disk_gb);
        let process = Arc::clone(&self.reports.process);
        let own = self.tasks.spawn_blocking(move || (free(), process.sample()));
        let usage = self.usage().await;
        self.show_usage(&usage);
        if let Ok((free_gb, process)) = own.await {
            self.telemetry()
                .publish(Gauge::HostDiskFree, one(f64::from(free_gb) * GIBIBYTE));
            self.telemetry()
                .publish(Gauge::ProcessCpu, process.cpu.into_iter().flat_map(one).collect());
            let memory = process.memory.map(|bytes| number(bytes >> 20) * MEBIBYTE);
            self.telemetry()
                .publish(Gauge::ProcessMemory, memory.into_iter().flat_map(one).collect());
        }
    }

    /// Publishes what the machine and its runners use. The runners are added up by their kind: the id of an instance never
    /// is in a metric.
    pub(crate) fn show_usage(&self, usage: &Usage) {
        let mut kinds = BTreeMap::<Attributes, Used>::new();
        for (id, sample) in &usage.by_instance {
            let Some(record) = self.store.get(id) else {
                continue;
            };
            let used = kinds.entry(self.kind_of(Some(&record))).or_default();
            used.cpu.extend(sample.cpu_percent.map(|percent| percent / 100.0));
            used.memory
                .extend(sample.memory_used_mb.map(|size| number(size) * MEBIBYTE));
            used.memory_limit
                .extend(sample.memory_limit_mb.map(|size| number(size) * MEBIBYTE));
        }
        let (mut cpu, mut memory, mut limits) = (Vec::new(), Vec::new(), Vec::new());
        for (kind, used) in kinds {
            let mean = sum(&used.cpu).map(|sum| sum / number(used.cpu.len()));
            cpu.extend(mean.map(|value| line(kind.clone(), value)));
            memory.extend(sum(&used.memory).map(|value| line(kind.clone(), value)));
            limits.extend(sum(&used.memory_limit).map(|value| line(kind, value)));
        }
        self.telemetry().publish(Gauge::RunnerCpu, cpu);
        self.telemetry().publish(Gauge::RunnerMemoryUsage, memory);
        self.telemetry().publish(Gauge::RunnerMemoryLimit, limits);
        if let Some(host) = &usage.host {
            let cpu = host.cpu_percent.map(|percent| percent / 100.0);
            self.telemetry()
                .publish(Gauge::HostCpu, cpu.into_iter().flat_map(one).collect());
            self.telemetry()
                .publish(Gauge::HostMemoryUsage, one(host.memory_used_gb * GIBIBYTE));
            self.telemetry()
                .publish(Gauge::HostMemoryLimit, one(host.memory_total_gb * GIBIBYTE));
        }
    }
}

fn pool(runtime: RuntimeId) -> Attributes {
    Attributes::from([(attribute::POOL, runtime.as_str().to_owned())])
}

fn line(attributes: Attributes, value: f64) -> Series {
    Series { attributes, value }
}

/// The only line of a gauge.
fn one(value: f64) -> Vec<Series> {
    vec![line(Attributes::new(), value)]
}

/// Nothing here comes near the edge.
fn number(count: impl TryInto<u32>) -> f64 {
    count.try_into().unwrap_or(u32::MAX).into()
}

/// `None` when nothing was measured.
fn sum(values: &[f64]) -> Option<f64> {
    (!values.is_empty()).then(|| values.iter().sum())
}
