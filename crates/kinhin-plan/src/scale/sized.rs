//! Jobs that ask for their own CPUs and memory (`job_resources:`), one instance each. `ScalePlan+Sized.swift`.
//!
//! Such an instance takes room but serves no ordinary demand, which is how a retiring one already counts, so the ordinary
//! plan runs unchanged beside them. A sized job older than the ordinary jobs that still wait for its runtime goes before
//! them, and keeps its room free while it does not fit yet, so a stream of small jobs cannot hold it out for ever. A
//! younger one takes what they leave.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{JobResources, RuntimeId, Timestamp, VmPhase, VmRecord};

use super::instance::{Instance, count_on};
use super::member::Member;
use super::{Budget, IdleKey, Input, Plan, ScaleDown, Slot, SlotReason, at_least_none, count};

/// The queued jobs that ask for their own size, and what they may use.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct SizedJobs {
    /// The jobs. They are in no other part of the demand.
    pub jobs: Vec<SizedJob>,
    /// What the instances of each runtime may use together, with what `borrow_idle` lends it.
    pub budgets: BTreeMap<RuntimeId, Budget>,
    /// The part of that which is the runtime's own.
    pub shares: BTreeMap<RuntimeId, Budget>,
    /// The most instances of a runtime, whatever their size: `max_slots`.
    pub most: BTreeMap<RuntimeId, i64>,
}

/// One queued job with a size of its own.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SizedJob {
    /// The account it is from.
    pub account: String,
    /// Where it runs.
    pub key: IdleKey,
    /// The size of its instance.
    pub size: SlotSize,
    /// When it was created. One without a date counts as the oldest.
    pub enqueued_at: Option<Timestamp>,
    /// Its place among the pinned jobs, if it is one.
    pub pin: Option<usize>,
}

/// The size an instance starts with when a job asked for one.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SlotSize {
    /// What the job asked for.
    pub request: JobResources,
    /// All that it comes to.
    pub budget: Budget,
}

impl SlotSize {
    /// Writes into `record` that its instance has this size and one runner, for the job that asked for it.
    pub fn stamp(&self, record: &mut VmRecord) {
        record.requested = Some(self.request);
        record.cpus = Some(self.budget.cpu);
        record.memory_gb = Some(self.budget.memory_gb);
        record.runners = Some(1);
    }
}

impl SizedJob {
    fn slot(&self) -> Slot {
        let name_on = |runtime| self.key.name().filter(|_| self.key.on() == runtime).map(str::to_owned);
        Slot {
            account: self.account.clone(),
            runtime: self.key.on(),
            image: name_on(RuntimeId::Tart),
            pool: name_on(RuntimeId::AppleContainer),
            claim: None,
            waits: false,
            reason: SlotReason::Fleet,
            size: Some(self.size),
        }
    }
}

/// Which sized instances a job may run on: the account, the place and the size labels of the runner have to match.
type Match = (String, IdleKey, JobResources);

/// `record` as the ordinary plan counts it: a sized one takes its room and serves nothing.
fn as_room_only(mut record: VmRecord) -> VmRecord {
    if record.requested.is_some() {
        record.retiring = Some(true);
    }
    record
}

fn is_parked(record: &VmRecord) -> bool {
    record.phase == VmPhase::Warm || record.pooled == Some(true)
}

impl Plan {
    /// Decides what to start and what to delete.
    #[must_use]
    pub fn make(input: &Input) -> Self {
        if input.sized.jobs.is_empty() && input.records.iter().all(|record| record.requested.is_none()) {
            return Self::ordinary(input);
        }
        Self::with_sized(input)
    }

    fn with_sized(input: &Input) -> Self {
        let (waiting, surplus) = input.match_sized();
        // What the ordinary plan sees: the sized instances only take room.
        let mut rest = input.without_sized_jobs();
        let first_ordinary = rest.first_waiting(&waiting);
        let (ahead, younger): (Vec<&SizedJob>, Vec<_>) = waiting.iter().partition(|job| {
            let first = first_ordinary.get(&job.key.on());
            let is_older = job.enqueued_at.zip(first).is_none_or(|(date, first)| date <= *first);
            job.pin.is_some() || is_older
        });

        let mut slots = Vec::new();
        let mut yielded = Vec::new();
        let mut reserved = BTreeSet::new();
        for job in ahead {
            let instance = as_room_only(rest.simulated(&job.slot(), format!("sized-{}", rest.records.len())));
            if rest.fits(job, &rest.present(false)) {
                slots.push(job.slot());
                rest.records.push(instance);
                continue;
            }
            // One reservation for each runtime. A job that needs room lent by another one holds nothing back.
            let runtime = job.key.on();
            if !rest.can_start(runtime) || !rest.is_within_share(job) || !reserved.insert(runtime) {
                continue;
            }
            let idle = rest.idle_in_the_way(job);
            for record in rest.records.iter_mut().filter(|record| idle.contains(&record.id)) {
                record.retiring = Some(true);
            }
            yielded.extend(idle);
            rest.records.push(instance);
        }

        let mut plan = Self::ordinary(&rest);
        let ordinary = std::mem::take(&mut plan.slots);
        for slot in &ordinary {
            let id = format!("plan-{}", rest.records.len());
            rest.records.push(rest.simulated(slot, id));
        }
        slots.extend(ordinary);
        // A warm VM that the ordinary plan claims counts as its slot, and one that it evicts is gone.
        let gone: BTreeSet<String> = slots
            .iter()
            .filter_map(|slot| slot.claim.clone())
            .chain(plan.evict.iter().cloned())
            .collect();
        rest.records.retain(|record| !gone.contains(&record.id));
        for job in younger.into_iter().filter(|_| plan.warm_spawn.is_empty()) {
            if rest.fits(job, &rest.present(true)) {
                slots.push(job.slot());
                let id = format!("younger-{}", rest.records.len());
                rest.records.push(as_room_only(rest.simulated(&job.slot(), id)));
            }
        }
        input.hold_sized_slots(&mut slots);

        let live = input.records.iter().filter(|record| record.phase.is_active());
        plan.active = count(live.filter(|record| !is_parked(record)));
        plan.target = plan.active + count(&slots);
        plan.desired = input.bounds.max_runners.min(plan.desired + count(&input.sized.jobs));
        for job in &waiting {
            *plan.unmet.entry(job.key.on()).or_default() += 1;
        }
        plan.slots = slots;
        plan.scale_down = match plan.scale_down {
            ScaleDown::Delete(mut ids) if input.failed_accounts.is_empty() => {
                ids.extend(yielded);
                ids.extend(surplus);
                ScaleDown::Delete(ids)
            }
            ScaleDown::Delete(ids) if surplus.is_empty() => ScaleDown::Delete(ids),
            _ => ScaleDown::Held,
        };
        plan
    }
}

impl Input {
    /// The same fleet as the ordinary plan sees it, in which sized instances only take room.
    pub(super) fn without_sized_jobs(&self) -> Self {
        let mut rest = self.clone();
        rest.sized.jobs.clear();
        rest.records = rest.records.into_iter().map(as_room_only).collect();
        rest
    }

    /// The sized jobs that no instance is there for, the first in line first, and the idle sized instances that no job
    /// needs, the oldest first.
    pub(super) fn match_sized(&self) -> (Vec<SizedJob>, Vec<String>) {
        let mut free: BTreeMap<Match, Vec<&VmRecord>> = BTreeMap::new();
        for record in self.records.iter().filter(|record| record.phase.is_active()) {
            let instance = self.instance(record);
            if let Some(request) = record.requested.filter(|_| self.covers(&instance)) {
                let account = record.platform.clone().unwrap_or_default();
                let key = (account, instance.member.to_key(), request);
                free.entry(key).or_default().push(record);
            }
        }
        // The last one covers the next job: the one that is furthest along and, of those, the oldest. So a spare one that
        // is still idle is what goes.
        for instances in free.values_mut() {
            instances.sort_by_key(|record| (record.phase == VmPhase::Ready, std::cmp::Reverse(record.created_at)));
        }
        let mut waiting = Vec::new();
        for job in self.sized_in_line() {
            let place = self.simulated(&job.slot(), String::new());
            let key = (job.account.clone(), self.idle_key_of(&place), job.size.request);
            if free.get_mut(&key).and_then(Vec::pop).is_none() {
                waiting.push(job.clone());
            }
        }
        let mut surplus: Vec<_> = free.into_values().flatten().collect();
        surplus.retain(|record| record.phase == VmPhase::Ready);
        surplus.sort_by_key(|record| record.created_at);
        (waiting, surplus.into_iter().map(|record| record.id.clone()).collect())
    }

    /// Pinned jobs in the order of the pins, then first in, first out.
    fn sized_in_line(&self) -> Vec<&SizedJob> {
        let mut jobs: Vec<_> = self.sized.jobs.iter().collect();
        jobs.sort_by_key(|job| (job.pin.is_none(), job.pin, job.enqueued_at));
        jobs
    }

    /// When the oldest ordinary job was created that still waits, for each runtime that `waiting` jobs are for. A runtime is
    /// missing when none waits or their forges give no dates: those cannot be compared, so they never go before.
    fn first_waiting(&self, waiting: &[SizedJob]) -> BTreeMap<RuntimeId, Timestamp> {
        let live = self.fleet().active;
        let unmet = self.unmet(&live);
        let runtimes: BTreeSet<RuntimeId> = waiting.iter().map(|job| job.key.on()).collect();
        let first = |runtime: RuntimeId| {
            let open = unmet.get(&runtime)? * self.jobs_per_instance(runtime, "");
            let all = self.queue_dates.values().filter_map(|dates| dates.get(&runtime));
            let mut dates: Vec<Timestamp> = all.flatten().copied().collect();
            dates.sort_unstable();
            // The covered jobs are the oldest ones.
            dates.get(at_least_none(count(&dates) - open)).copied()
        };
        runtimes
            .into_iter()
            .filter_map(|runtime| Some((runtime, first(runtime)?)))
            .collect()
    }

    /// The record of the instance that `slot` becomes.
    fn simulated(&self, slot: &Slot, id: String) -> VmRecord {
        let mut record = VmRecord::new(id, VmPhase::Cloning, self.now);
        record.platform = Some(slot.account.clone());
        record.set_runtime_id(Some(slot.runtime));
        record.image.clone_from(&slot.image);
        record.pool.clone_from(&slot.pool);
        if let Some(size) = &slot.size {
            size.stamp(&mut record);
        }
        record
    }

    /// The instances that take room. Warm ones only do `with_warm`: they are evicted for a slot.
    fn present(&self, with_warm: bool) -> Vec<Instance<'_>> {
        let mut instances = self.active_instances();
        instances.retain(|instance| with_warm || instance.phase != VmPhase::Warm);
        instances
    }

    fn can_start(&self, runtime: RuntimeId) -> bool {
        self.runtimes.contains(&runtime) && !self.held_runtimes.contains(&runtime)
    }

    /// Whether an instance for `job` fits beside `instances`, by CPUs and memory and not by the caps on the count, which are
    /// made for the configured size.
    fn fits(&self, job: &SizedJob, instances: &[Instance<'_>]) -> bool {
        let member = job.key.member();
        let runtime = member.runtime;
        let has_place = match runtime {
            RuntimeId::AppleContainer if !self.containers.pools.is_empty() => {
                let name = self.containers.resolve(job.key.name());
                let most = self.containers.pools.get(name).and_then(|pool| pool.max);
                let running = super::containers::count_of(Member::new(runtime, name), instances);
                !self.containers.unavailable.contains(name) && most.is_none_or(|most| running < most)
            }
            // The room of a VM that is being removed is free again before long. Until then the slot waits.
            RuntimeId::Tart => {
                let room = self.macos_room_beside(member.name, instances.iter().copied());
                room.is_none_or(|room| room > 0)
            }
            _ => true,
        };
        let most = self.sized.most.get(&runtime);
        let has_slot = most.is_none_or(|most| count_on(runtime, instances) < *most);
        if !self.can_start(runtime) || count(instances) >= self.bounds.max_runners || !has_place || !has_slot {
            return false;
        }
        let free = match &self.borrow {
            Some(borrow) => Some(self.free_room(borrow, runtime, instances)),
            None => self.sized.budgets.get(&runtime).map(|budget| {
                let mine = instances.iter().filter(|instance| instance.member.runtime == runtime);
                *budget - mine.map(|instance| self.taken_by(instance)).sum()
            }),
        };
        free.is_some_and(|free| free.holds(job.size.budget))
    }

    /// What `instance` takes: the size it was started with, or what is configured for its pool or its runtime.
    fn taken_by(&self, instance: &Instance<'_>) -> Budget {
        let pool = self.containers.pools.get(instance.member.name);
        let pool = pool
            .filter(|_| instance.member.is_container_pool())
            .map(|pool| pool.shape);
        let shape = pool.or_else(|| self.shapes.get(&instance.member.runtime).copied());
        instance.size_or(shape.unwrap_or_default())
    }

    /// Whether `job` fits the own share of its runtime, so that room for it comes free as that runtime's instances finish.
    fn is_within_share(&self, job: &SizedJob) -> bool {
        let share = self.sized.shares.get(&job.key.on());
        share.is_some_and(|share| share.holds(job.size.budget))
    }

    /// The idle ordinary instances whose removal makes room for `job`, the oldest first; none while that would not be
    /// enough. A floor of `min_runners` or `min_idle` would otherwise keep them for ever.
    fn idle_in_the_way(&self, job: &SizedJob) -> Vec<String> {
        if !self.failed_accounts.is_empty() {
            return Vec::new();
        }
        let mut remaining = self.present(false);
        let mut idle = remaining.clone();
        idle.retain(|instance| instance.phase == VmPhase::Ready && !instance.is_retiring && !instance.is_pooled);
        idle.sort_by_key(|instance| instance.created_at);
        let mut chosen: Vec<Instance<'_>> = Vec::new();
        for instance in idle {
            let mut without = remaining.clone();
            without.retain(|other| other.id != instance.id);
            if !self.keeps_demand(instance.member.runtime, &remaining, &without) {
                continue;
            }
            remaining = without;
            chosen.push(instance);
            if self.fits(job, &remaining) {
                // Some may not be in the way, such as those of another runtime.
                chosen.retain(|kept| {
                    remaining.push(*kept);
                    let is_harmless = self.fits(job, &remaining);
                    if !is_harmless {
                        remaining.pop();
                    }
                    !is_harmless
                });
                return chosen.into_iter().map(|instance| instance.id.to_owned()).collect();
            }
        }
        Vec::new()
    }

    /// Marks the sized `slots` whose VM macOS would refuse now, because those that make room for it are not gone yet.
    fn hold_sized_slots(&self, slots: &mut [Slot]) {
        let started = |slot: &Slot| self.simulated(slot, String::new());
        let ready: Vec<_> = slots
            .iter()
            .filter(|slot| !slot.waits && slot.claim.is_none())
            .map(started)
            .collect();
        // The ordinary slots made sure of theirs beside the sized ones, so only what is there already can be in the way.
        let mut present = self.active_instances();
        present.extend(
            ready
                .iter()
                .filter(|record| record.requested.is_none())
                .map(|record| self.instance(record)),
        );
        let mut sized = ready.iter().filter(|record| record.requested.is_some());
        for slot in slots.iter_mut().filter(|slot| slot.size.is_some()) {
            let image = slot.image.as_deref().unwrap_or_default();
            slot.waits = slot.runtime == RuntimeId::Tart && !self.tart_image_fits(image, &present, &[]);
            if let Some(record) = sized.next().filter(|_| !slot.waits) {
                present.push(self.instance(record));
            }
        }
    }

    /// How many more instances of the configured size the sized Tart VMs of `instances` take than there are of them, so that
    /// the warm pool gives way to a large one.
    pub(super) fn oversized_vms(&self, instances: &[Instance<'_>]) -> i64 {
        if instances.iter().all(|instance| !instance.is_sized) {
            return 0;
        }
        self.occupied_slots(RuntimeId::Tart, instances) - count_on(RuntimeId::Tart, instances)
    }
}
