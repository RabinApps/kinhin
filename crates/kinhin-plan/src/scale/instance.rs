//! The instances a decision counts: the ones that exist, and the ones it plans.

use kinhin_domain::{RuntimeId, Timestamp, VmPhase, VmRecord};

use super::member::Member;
use super::{Budget, IdleKey, Input, Slot, SlotReason, count};

/// What the plan needs to know of an instance.
#[derive(Clone, Copy, Debug)]
pub(super) struct Instance<'a> {
    pub(super) id: &'a str,
    pub(super) phase: VmPhase,
    pub(super) created_at: Timestamp,
    pub(super) account: Option<&'a str>,
    /// What its runner counts for.
    pub(super) member: Member<'a>,
    /// The image the record names, whatever its runtime; "" for the base image.
    pub(super) image: &'a str,
    /// Started for the warm pool.
    pub(super) is_pooled: bool,
    /// Its job is done, and it only waits for its replacement.
    pub(super) is_retiring: bool,
    /// Started for one job that asked for its size.
    pub(super) is_sized: bool,
    pub(super) cpus: Option<i64>,
    pub(super) memory_gb: Option<i64>,
}

impl Instance<'_> {
    /// Whether it belongs to the warm pool: warm, or on its way there.
    pub(super) fn is_parked(&self) -> bool {
        self.phase == VmPhase::Warm || self.is_pooled
    }

    /// What it takes of the host: the size it was started with, `configured` where that is not known.
    pub(super) fn size_or(&self, configured: Budget) -> Budget {
        Budget {
            cpu: self.cpus.unwrap_or(configured.cpu),
            memory_gb: self.memory_gb.unwrap_or(configured.memory_gb),
        }
    }
}

/// How many of `instances` run on `runtime`.
pub(super) fn count_on(runtime: RuntimeId, instances: &[Instance<'_>]) -> i64 {
    count(instances.iter().filter(|instance| instance.member.runtime == runtime))
}

/// An instance to start.
#[derive(Clone, Copy, Debug)]
pub(super) struct Planned<'a> {
    pub(super) account: &'a str,
    pub(super) member: Member<'a>,
    pub(super) reason: SlotReason,
    /// The warm VM it takes over instead.
    pub(super) claim: Option<&'a str>,
    /// Its room is still taken.
    pub(super) waits: bool,
}

impl Planned<'_> {
    pub(super) fn to_slot(self) -> Slot {
        let name_on = |runtime| {
            let is_named = self.member.runtime == runtime && !self.member.name.is_empty();
            is_named.then(|| self.member.name.to_owned())
        };
        Slot {
            account: self.account.to_owned(),
            runtime: self.member.runtime,
            image: name_on(RuntimeId::Tart),
            pool: name_on(RuntimeId::AppleContainer),
            claim: self.claim.map(str::to_owned),
            waits: self.waits,
            reason: self.reason,
            size: None,
        }
    }
}

/// The active instances, by what they are there for.
pub(super) struct Fleet<'a> {
    /// The ones that serve, or will serve, jobs.
    pub(super) active: Vec<Instance<'a>>,
    /// The ones still starting for the warm pool. They serve no job and cannot be claimed yet, but hold their room.
    pub(super) in_flight: Vec<Instance<'a>>,
    /// The warm ones, oldest first. They serve no job until one is claimed, and give way to one.
    pub(super) warm: Vec<Instance<'a>>,
}

impl Fleet<'_> {
    /// The room on `runtime` that in-flight instances hold.
    pub(super) fn reserved_on(&self, runtime: RuntimeId) -> i64 {
        count_on(runtime, &self.in_flight)
    }

    /// How many of the active instances only wait for their replacement.
    pub(super) fn retiring(&self) -> i64 {
        count(self.active.iter().filter(|instance| instance.is_retiring))
    }
}

impl Input {
    /// What the runner of `record` counts for.
    #[must_use]
    pub fn idle_key_of(&self, record: &VmRecord) -> IdleKey {
        self.instance(record).member.to_key()
    }

    pub(super) fn instance<'a>(&'a self, record: &'a VmRecord) -> Instance<'a> {
        let image = record.image.as_deref().unwrap_or_default();
        let runtime = self.runtime_of(record);
        let name = if runtime == RuntimeId::Tart {
            image
        } else {
            self.pool_on(runtime, record.pool.as_deref())
        };
        Instance {
            id: &record.id,
            phase: record.phase,
            created_at: record.created_at.timestamp(),
            account: record.platform.as_deref(),
            member: Member::new(runtime, name),
            image,
            is_pooled: record.pooled == Some(true),
            is_retiring: record.retiring == Some(true),
            is_sized: record.requested.is_some(),
            cpus: record.cpus,
            memory_gb: record.memory_gb,
        }
    }

    /// The instance `planned` becomes, for counting what the plan already covers.
    pub(super) fn started<'a>(&'a self, planned: &Planned<'a>) -> Instance<'a> {
        let Member { runtime, name } = planned.member;
        let (image, name) = if runtime == RuntimeId::Tart {
            (name, name)
        } else {
            ("", self.pool_on(runtime, Some(name)))
        };
        Instance {
            id: "",
            phase: VmPhase::Cloning,
            created_at: self.now,
            account: Some(planned.account),
            member: Member::new(runtime, name),
            image,
            is_pooled: false,
            is_retiring: false,
            is_sized: false,
            cpus: None,
            memory_gb: None,
        }
    }

    /// The instances that are not on their way out, in the order of the records.
    pub(super) fn active_instances(&self) -> Vec<Instance<'_>> {
        let active = self.records.iter().filter(|record| record.phase.is_active());
        active.map(|record| self.instance(record)).collect()
    }

    pub(super) fn fleet(&self) -> Fleet<'_> {
        let (parked, active) = self.active_instances().into_iter().partition(Instance::is_parked);
        let parked: Vec<Instance<'_>> = parked;
        let (mut warm, in_flight): (Vec<_>, _) =
            parked.into_iter().partition(|instance| instance.phase == VmPhase::Warm);
        warm.sort_by_key(|instance| instance.created_at);
        Fleet {
            active,
            in_flight,
            warm,
        }
    }

    /// The container pool on `runtime`; "" on a runtime without them.
    fn pool_on<'a>(&'a self, runtime: RuntimeId, pool: Option<&'a str>) -> &'a str {
        if runtime == RuntimeId::AppleContainer {
            self.containers.resolve(pool)
        } else {
            ""
        }
    }
}
