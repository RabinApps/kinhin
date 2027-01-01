//! The lines of a trace, as `DecisionTrace.swift` and `PlanTrace.swift` write them. A key that is not known here fails: it
//! would be an input that the replay leaves out.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{JobResources, ReferenceDate, RuntimeId, Timestamp, VmRecord};
use kinhin_plan::scale::{Budget, IdleKey, SizedJob, Slot, SlotReason, SlotSize};
use serde::de::value::Error;
use serde::de::{IgnoredAny, IntoDeserializer};
use serde::{Deserialize, Deserializer};

#[derive(Deserialize)]
pub struct Line {
    pub v: u32,
    #[serde(flatten)]
    pub decision: Decision,
}

#[derive(Deserialize)]
#[serde(tag = "kind", content = "body", rename_all = "camelCase")]
pub enum Decision {
    Plan(Box<PlanTrace>),
    Disk(DiskTrace),
    Cadence(CadenceTrace),
    Backoff(BackoffTrace),
    // The engine's own, which `kinhin-fleet` replays with a whole engine.
    Queue(IgnoredAny),
    Start(IgnoredAny),
    Skip(IgnoredAny),
    Retire(IgnoredAny),
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PlanTrace {
    pub input: InputTrace,
    pub plan: AnswerTrace,
}

#[derive(Clone, Copy, Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct Size {
    cpu: i64,
    #[serde(rename = "memoryGB")]
    memory_gb: i64,
}

impl From<Size> for Budget {
    fn from(size: Size) -> Self {
        Self::new(size.cpu, size.memory_gb)
    }
}

/// Something of one runtime, Tart image or container pool.
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Member<T> {
    runtime: RuntimeId,
    image: Option<String>,
    pool: Option<String>,
    value: T,
}

impl<T> Member<T> {
    pub fn into_entry(self) -> (IdleKey, T) {
        let key = match (self.image, self.pool) {
            (Some(image), None) if self.runtime == RuntimeId::Tart => IdleKey::image(image),
            (None, Some(pool)) if self.runtime == RuntimeId::AppleContainer => IdleKey::container_pool(pool),
            (None, None) => IdleKey::runtime(self.runtime),
            other => panic!("{:?} has no member {other:?}", self.runtime),
        };
        (key, self.value)
    }
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct SingleRunner {
    pub runtimes: BTreeSet<RuntimeId>,
    pub images: BTreeSet<String>,
    #[serde(rename = "macOSImages")]
    pub macos_images: Option<BTreeSet<String>>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct Pool {
    pub cpus: i64,
    #[serde(rename = "memoryGB")]
    pub memory_gb: i64,
    pub max: Option<i64>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct BorrowTrace {
    pub usable: Size,
    pub shapes: BTreeMap<RuntimeId, Size>,
    pub docker_max_slots: Option<i64>,
}

#[derive(Default, Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct Outside {
    pub refused_images: BTreeMap<String, BTreeSet<String>>,
    pub in_containers: bool,
    pub on_docker: bool,
}

/// When a job was created. Swift gives a running job without a date `Date.distantPast`, two days before the year 1 where
/// the dates here begin.
pub struct QueueDate(pub Timestamp);

impl<'de> Deserialize<'de> for QueueDate {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        const DISTANT_PAST: f64 = -63_114_076_800.0;
        const YEAR_ONE: f64 = -63_113_904_000.0;
        let seconds = f64::deserialize(deserializer)?;
        let seconds = if seconds == DISTANT_PAST { YEAR_ONE } else { seconds };
        let date: Result<_, Error> = ReferenceDate::deserialize(seconds.into_deserializer());
        date.map(|date| Self(date.timestamp()))
            .map_err(serde::de::Error::custom)
    }
}

type ByAccount<T> = BTreeMap<String, T>;

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct InputTrace {
    pub now: ReferenceDate,
    #[serde(default)]
    pub records: Vec<VmRecord>,
    #[serde(default)]
    pub demand: ByAccount<BTreeMap<RuntimeId, i64>>,
    #[serde(default)]
    pub includes_running: BTreeSet<String>,
    pub attached: BTreeSet<String>,
    #[serde(default)]
    pub failed_accounts: BTreeSet<String>,
    #[serde(default)]
    pub queue_dates: ByAccount<BTreeMap<RuntimeId, Vec<QueueDate>>>,
    #[serde(default)]
    pub account_container_pools: ByAccount<BTreeMap<String, i64>>,
    #[serde(default)]
    pub account_images: ByAccount<BTreeMap<String, i64>>,
    #[serde(default)]
    pub account_dates: ByAccount<Vec<Member<Vec<QueueDate>>>>,
    #[serde(rename = "runnersPerVM")]
    pub runners_per_vm: i64,
    pub single_runner: Option<SingleRunner>,
    pub min_runners: i64,
    pub max_runners: i64,
    pub capacity: i64,
    #[serde(default)]
    pub runtime_caps: BTreeMap<RuntimeId, i64>,
    #[serde(default)]
    pub held_runtimes: BTreeSet<RuntimeId>,
    pub runtimes: BTreeSet<RuntimeId>,
    pub default_runtime: RuntimeId,
    #[serde(default)]
    pub warm_pool: BTreeMap<String, i64>,
    pub warm_max_age: f64,
    pub warm_shape: Option<Size>,
    #[serde(default)]
    pub shapes: BTreeMap<RuntimeId, Size>,
    #[serde(default)]
    pub image_demand: BTreeMap<String, i64>,
    #[serde(default)]
    pub min_idle: Vec<Member<i64>>,
    #[serde(default)]
    pub container_pool_demand: BTreeMap<String, i64>,
    #[serde(default)]
    pub container_pools: BTreeMap<String, Pool>,
    #[serde(default)]
    pub default_container_pool: String,
    pub container_budget: Option<Size>,
    #[serde(default)]
    pub unavailable_container_pools: BTreeSet<String>,
    pub borrow: Option<BorrowTrace>,
    pub outside: Option<Outside>,
    #[serde(default)]
    pub pinned_runtimes: Vec<RuntimeId>,
    #[serde(default)]
    pub pinned_images: Vec<String>,
    #[serde(default)]
    pub sized_jobs: Vec<SizedJobTrace>,
    #[serde(default)]
    pub job_budgets: BTreeMap<RuntimeId, Size>,
    #[serde(default)]
    pub job_shares: BTreeMap<RuntimeId, Size>,
    pub docker_max_slots: Option<i64>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct SizedJobTrace {
    account: String,
    runtime: RuntimeId,
    image: Option<String>,
    pool: Option<String>,
    request: JobResources,
    size: Size,
    enqueued_at: Option<QueueDate>,
    pin: Option<usize>,
}

impl From<SizedJobTrace> for SizedJob {
    fn from(job: SizedJobTrace) -> Self {
        Self {
            account: job.account,
            key: match (job.image, job.pool) {
                (Some(image), None) => IdleKey::image(image),
                (None, Some(pool)) => IdleKey::container_pool(pool),
                _ => IdleKey::runtime(job.runtime),
            },
            size: SlotSize {
                request: job.request,
                budget: job.size.into(),
            },
            enqueued_at: job.enqueued_at.map(|date| date.0),
            pin: job.pin,
        }
    }
}

/// `ScalePlan.SlotSize`.
#[derive(Clone, Copy, Deserialize)]
#[serde(deny_unknown_fields)]
struct SlotSizeTrace {
    request: JobResources,
    cpus: i64,
    #[serde(rename = "memoryGB")]
    memory_gb: i64,
}

#[derive(Clone, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct SlotTrace {
    account: String,
    runtime: RuntimeId,
    image: Option<String>,
    pool: Option<String>,
    claim: Option<String>,
    #[serde(default)]
    idle: bool,
    size: Option<SlotSizeTrace>,
}

impl From<SlotTrace> for Slot {
    fn from(slot: SlotTrace) -> Self {
        Self {
            account: slot.account,
            runtime: slot.runtime,
            image: slot.image,
            pool: slot.pool,
            claim: slot.claim,
            // Swift does not know the limit of two macOS VMs, and the replay gives none.
            waits: false,
            reason: if slot.idle {
                SlotReason::MinIdle
            } else {
                SlotReason::Fleet
            },
            size: slot.size.map(|size| SlotSize {
                request: size.request,
                budget: Budget::new(size.cpus, size.memory_gb),
            }),
        }
    }
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct AnswerTrace {
    pub desired: i64,
    pub target: i64,
    pub active: i64,
    #[serde(default)]
    pub unmet: BTreeMap<RuntimeId, i64>,
    #[serde(default)]
    pub slots: Vec<SlotTrace>,
    #[serde(default)]
    pub scale_down: Vec<String>,
    #[serde(default)]
    pub scale_down_held: bool,
    #[serde(default)]
    pub evict: Vec<String>,
    #[serde(default)]
    pub warm_spawn: BTreeMap<String, i64>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct PlannedTrace {
    pub slot: SlotTrace,
    #[serde(rename = "instanceGB")]
    pub instance_gb: i64,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct ShortageTrace {
    pub runtime: RuntimeId,
    #[serde(rename = "availableGB")]
    pub available_gb: i64,
    #[serde(rename = "neededGB")]
    pub needed_gb: i64,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct DiskTrace {
    #[serde(rename = "freeGB")]
    pub free_gb: i64,
    #[serde(rename = "reserveGB")]
    pub reserve_gb: i64,
    pub slots: Vec<PlannedTrace>,
    pub admitted: Vec<SlotTrace>,
    pub blocked: Option<ShortageTrace>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct BudgetTrace {
    pub remaining: i32,
    pub limit: i32,
    pub reset_at: ReferenceDate,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct CadenceTrace {
    pub base: u32,
    pub idle: bool,
    pub paused: bool,
    pub budget: Option<BudgetTrace>,
    pub now: ReferenceDate,
    pub seconds: u32,
    pub slowdown: Option<String>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
pub struct BackoffTrace {
    pub runtime: RuntimeId,
    /// In a row.
    pub failures: usize,
    pub hold_seconds: f64,
}
