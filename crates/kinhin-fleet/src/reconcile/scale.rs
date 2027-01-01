//! Starting and removing what the plan says. `spawn` and `scaleDown` in `FleetReconcile.swift`.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Arc;

use kinhin_config::MACOS_VMS;
use kinhin_domain::{Forge, ForgeRunner, HostOs, InstanceId, RuntimeId, Timestamp, VmPhase, VmRecord};
use kinhin_plan::scale::{
    Disk, IdleKey, Input, MacosVms, OutsideRunners, Plan, ScaleDown, SingleRunnerTargets, SizedJobs, Slot,
    admit_by_disk,
};
use tokio_util::sync::CancellationToken;

use super::demand::Demand;
use crate::fleet::Fleet;
use crate::isolation::{is_outside, runtime_of};
use crate::lifecycle::Entry;
use crate::lock::lock;
use crate::settings::{AccountSettings, Pool};

/// The name of the container pool or the image that `slot` is for, if it has one.
pub(super) fn pool_of(slot: &Slot) -> Option<&str> {
    slot.image.as_deref().or(slot.pool.as_deref())
}

impl Fleet {
    /// Every record with its checked name.
    pub(crate) fn records(&self) -> Vec<(InstanceId, VmRecord)> {
        let named = |record: VmRecord| {
            let id = self.parts.naming.existing_instance_id(&record.id).ok();
            id.map(|id| (id, record))
        };
        self.store.all().into_iter().filter_map(named).collect()
    }

    /// Decides this pass, and shows it.
    pub(super) fn plan(&self, demand: &Demand) -> Plan {
        let plan = Plan::make(&self.plan_input(demand));
        let now = self.now.get();
        self.board.change(|status| {
            status.desired = plan.desired;
            status.updated_at = now;
        });
        plan
    }

    /// The instances an idle fleet can spare: those above `min_runners` and `min_idle`.
    pub(crate) fn reclaimable(&self) -> Vec<(InstanceId, VmRecord)> {
        let ids = self.plan_input(&Demand::default()).idle_reclaimable();
        let mut records = self.records();
        records.retain(|(id, _)| ids.iter().any(|spare| spare == id.as_str()));
        records
    }

    pub(super) fn plan_input(&self, demand: &Demand) -> Input {
        let settings = &self.parts.settings;
        let default = settings.pools.default().runtime;
        let refusals = self.refusals();
        let is_served = |account: &String| settings.account(account).is_some() && !refusals.refuse_all_of(account);
        let now = self.now.get();
        let mut input = settings.plan_frame(now);
        input.records = self.store.all();
        input.attached = self.forges().into_keys().filter(is_served).collect();
        // Such a forge lists a job until it is done, so an instance with a job covers its own.
        let listens = |forge: &Arc<dyn Forge>| forge.listener().is_some();
        let listening = self.forges().into_iter().filter(|(_, forge)| listens(forge));
        input.includes_running = listening.map(|(account, _)| account).collect();
        input.failed_accounts.clone_from(&demand.failed);
        input.pins.clone_from(&demand.pins);
        input.runners_per_vm = settings.density.most();
        input.single_runner = self.single_runners();
        input.bounds = settings.bounds;
        let floors = settings.pools.iter().filter(|pool| pool.is_enabled);
        input.min_idle = floors.map(|pool| (pool.key(), pool.min_idle)).collect();
        input.held_runtimes = self.held_runtimes(now);
        for (account, jobs) in &demand.jobs {
            let counts = jobs.iter().map(|(runtime, (count, _))| (*runtime, *count));
            input.demand.insert(account.clone(), counts.collect());
            let dates = jobs.iter().map(|(runtime, (_, dates))| (*runtime, dates.clone()));
            input.queue_dates.insert(account.clone(), dates.collect());
        }
        // Those of `min_runners` start on the default runtime or, when all accounts keep their runners outside, on one that
        // serves these.
        let is_open = |runtime: &RuntimeId| {
            let mut pools = settings.pools.on(*runtime);
            pools
                .next()
                .is_some_and(|pool| !refusals.refuse_everyone_in(*runtime, pool.name.as_deref()))
        };
        let others = [RuntimeId::Tart, RuntimeId::AppleContainer, RuntimeId::Docker];
        let others = others.into_iter().filter(|_| refusals.keep_every_runner_outside());
        match [default].into_iter().chain(others).find(is_open) {
            Some(runtime) => input.default_runtime = runtime,
            None => input.bounds.min_runners = 0,
        }
        self.plan_pools(&mut input, demand);
        self.plan_images(&mut input, demand);
        self.plan_warm(&mut input, &refusals);
        self.plan_sized(&mut input, demand);
        input.refused = refusals.pairs();
        // Which runtimes they may use is among those pairs.
        input.outside = OutsideRunners {
            refused_images: refusals.outside_images().clone(),
            in_containers: true,
            on_docker: true,
        };
        input.containers.unavailable.extend(refusals.closed_pools());
        // A floor names no account, so it goes only when none may use the pool.
        let is_closed = |key: &IdleKey| {
            let mut pools = settings.pools.iter().filter(|pool| pool.key() == *key);
            pools.any(|pool| refusals.refuse_everyone_in(pool.runtime, pool.name.as_deref()))
        };
        input.min_idle.retain(|key, _| !is_closed(key));
        input
    }

    /// The runtimes that start nothing now: those whose starts failed, and one without its image.
    pub(crate) fn held_runtimes(&self, now: Timestamp) -> BTreeSet<RuntimeId> {
        let mut held = lock(&self.backoff).held(now);
        held.extend(self.unbuilt_runtime());
        held
    }

    /// Tells the plan about the jobs that ask for their own size. One without its image holds no room.
    fn plan_sized(&self, input: &mut Input, demand: &Demand) {
        let settings = &self.parts.settings;
        let Some(sizing) = &settings.sizing else {
            return;
        };
        let slots = |runtime| {
            let most = settings.pools.on(runtime).next().and_then(|pool| pool.max);
            most.map(|most| (runtime, most))
        };
        let jobs = demand.sized.iter().filter(|job| self.has_image(&job.key));
        input.sized = SizedJobs {
            jobs: jobs.cloned().collect(),
            budgets: sizing.budgets.clone(),
            shares: sizing.shares.clone(),
            most: [RuntimeId::Docker, RuntimeId::HyperV]
                .into_iter()
                .filter_map(slots)
                .collect(),
        };
    }

    /// Tells the plan about the named container pools, if there are any.
    fn plan_pools(&self, input: &mut Input, demand: &Demand) {
        let settings = &self.parts.settings;
        if settings.pools.named().next().is_none() {
            return;
        }
        for (account, by_pool) in &demand.by_pool {
            let mut counts = BTreeMap::new();
            let all_dates = input.per_account.dates.entry(account.clone()).or_default();
            for (pool, _) in settings.pools.named() {
                let key = IdleKey::container_pool(pool);
                let Some((count, dates)) = by_pool.get(&key) else {
                    continue;
                };
                *input.containers.demand.entry(pool.to_owned()).or_default() += count;
                all_dates.insert(key, dates.clone());
                counts.insert(pool.to_owned(), *count);
            }
            input.per_account.container_pools.insert(account.clone(), counts);
        }
        // Nothing starts in a pool that is switched off or has no image. What runs there goes on.
        let off = settings.pools.named().filter(|(_, pool)| !pool.is_enabled);
        let mut excluded: BTreeSet<_> = off.map(|(name, _)| name.to_owned()).collect();
        excluded.extend(self.unbuilt_pools());
        let demand = input.per_account.container_pools.clone();
        input.exclude_container_pools(&excluded, &demand);
    }

    /// Tells the plan about the images of the VMs, if there are any.
    fn plan_images(&self, input: &mut Input, demand: &Demand) {
        let settings = &self.parts.settings;
        let vms = || settings.pools.on(RuntimeId::Tart);
        if vms().next().is_none() {
            return;
        }
        // Each image for projects is counted like one of `images:`.
        let keys = demand.by_pool.values().flat_map(BTreeMap::keys);
        let keys = keys.filter(|key| key.on() == RuntimeId::Tart);
        let projects: BTreeSet<&str> = keys
            .filter_map(|key| settings.pools.project_image(key.name()))
            .collect();
        let used = input.records.iter().map(|record| record.image.as_deref());
        let used = used.filter_map(|image| settings.pools.project_image(image));
        let names = vms().map(|pool| (pool.vm_name().unwrap_or_default(), pool));
        let clones = projects.iter().copied().chain(used);
        let clones = clones.map(|image| (image, settings.pools.of(RuntimeId::Tart, Some(image))));
        let linux = names.chain(clones.clone()).filter(|(_, pool)| !pool.is_macos);
        input.macos_vms = Some(MacosVms {
            most: MACOS_VMS - self.vms_for_images(),
            linux_images: linux.map(|(image, _)| image.to_owned()).collect(),
        });
        // A clone is shared like its image.
        let shared = input.single_runner.macos_images.as_mut();
        if let Some(shared) = shared.filter(|shared| shared.contains("")) {
            shared.extend(clones.map(|(image, _)| image.to_owned()));
        }
        if !settings.pools.has_images() && projects.is_empty() {
            return;
        }
        for (account, by_pool) in &demand.by_pool {
            let mut jobs = BTreeMap::new();
            let all_dates = input.per_account.dates.entry(account.clone()).or_default();
            let mut has_jobs = false;
            let keys = vms().map(Pool::key);
            for key in keys.chain(projects.iter().copied().map(IdleKey::image)) {
                let Some((count, dates)) = by_pool.get(&key) else {
                    continue;
                };
                has_jobs = true;
                all_dates.insert(key.clone(), dates.clone());
                // Those of the default image are the ones that no other has.
                if let Some(image) = key.name() {
                    *input.image_demand.entry(image.to_owned()).or_default() += count;
                    jobs.insert(image.to_owned(), *count);
                }
            }
            if has_jobs {
                input.per_account.images.insert(account.clone(), jobs);
            }
        }
        let accounts: Vec<_> = input.per_account.images.keys().cloned().collect();
        for pool in self.unbuilt_images() {
            let image = pool.vm_name().unwrap_or_default();
            for account in &accounts {
                input.exclude_tart_image_for(account, image);
            }
            input.min_idle.remove(&pool.key());
            // `min_runners` is of the default image.
            if image.is_empty() && input.default_runtime == RuntimeId::Tart {
                input.bounds.min_runners = 0;
            }
        }
    }

    /// Where an instance gets one runner although others get more.
    fn single_runners(&self) -> SingleRunnerTargets {
        let settings = &self.parts.settings;
        let systems = self.systems();
        // Which VMs are shared depends on their image, so with several of them the runtime says nothing.
        let depends = settings.pools.has_images() && !settings.density.vm_images().is_empty();
        let is_single = |runtime: &RuntimeId| {
            let is_of_image = depends && *runtime == RuntimeId::Tart;
            !is_of_image && self.runners_on(*runtime) == 1
        };
        let is_macos = |pool: &&Pool| systems.of(&pool.image) == Some(HostOs::MacOs);
        let shared = settings.pools.on(RuntimeId::Tart).filter(is_macos);
        SingleRunnerTargets {
            runtimes: RuntimeId::ALL.iter().copied().filter(is_single).collect(),
            macos_images: depends.then(|| {
                shared
                    .map(|pool| pool.vm_name().unwrap_or_default().to_owned())
                    .collect()
            }),
            ..SingleRunnerTargets::default()
        }
    }

    /// Starts the planned instances, as far as the disk can hold them and tasks leave room. Waits for nothing but the
    /// files of the ledger.
    pub(super) async fn scale_up(self: &Arc<Self>, plan: &Plan, depth: usize, run: &CancellationToken) {
        self.note_servers();
        self.evict_warm(plan);
        // The pass that comes once the VMs in the way are gone starts the others.
        let ready = plan.slots.iter().filter(|slot| !slot.waits).cloned();
        let slots = self.admit(ready.collect());
        if !slots.is_empty() {
            let text = format!(
                "scaling up: {} active, want {} (queue {depth})",
                plan.active, plan.target
            );
            self.info("engine", &text);
        }
        let refusals = self.refusals();
        let account = |slot: &Slot| {
            let settings = self.parts.settings.account(&slot.account);
            // Where no account may start, the plan names one all the same.
            let pool = self.parts.settings.pools.of(slot.runtime, pool_of(slot));
            let is_refused = refusals.refuse_in(&slot.account, slot.runtime, pool.name.as_deref());
            let settings = settings.filter(|_| !is_refused);
            settings.zip(self.forge(&slot.account))
        };
        let mut claimed = Vec::new();
        let mut places = 0;
        for ((settings, forge), slot) in slots.iter().filter_map(|slot| account(slot).zip(Some(slot))) {
            match &slot.claim {
                Some(id) => claimed.extend(self.claim_warm(id, settings)),
                // A pause or a stop may have come while the ledger was asked.
                None if self.starts_nothing(run) => {}
                None => {
                    self.start(settings, slot, forge, places).await;
                    places += 1;
                }
            }
        }
        self.keep_places(places).await;
        for record in &claimed {
            self.note_claim(record);
        }
        if self.board.read().disk_pressure_notice.is_none() && !self.starts_nothing(run) {
            self.top_up_warm(plan, depth).await;
        }
        let summary = lock(&self.backoff).summary(self.now.get());
        self.board.alert("spawn-backoff", summary);
    }

    /// The slots the free disk can hold. The disk is measured once: each instance then takes its share of that.
    fn admit(&self, slots: Vec<Slot>) -> Vec<Slot> {
        let settings = &self.parts.settings;
        let reserve_gb = settings.disk_reserve_gb;
        let free_gb = if slots.is_empty() {
            0
        } else {
            i64::from((self.parts.free_disk_gb)()) - self.disk_of_coming_steps_gb()
        };
        let admission = admit_by_disk(slots, Disk { free_gb, reserve_gb }, |slot| {
            settings.pools.of(slot.runtime, pool_of(slot)).disk_gb
        });
        let notice = admission.blocked.map(|shortage| {
            format!(
                "disk pressure: {} GB free, a new {} instance needs {} GB + {reserve_gb} GB reserve — holding spawns",
                shortage.available_gb,
                shortage.runtime.as_str(),
                shortage.needed_gb - reserve_gb
            )
        });
        if let Some(notice) = &notice {
            self.warn("engine", notice);
        }
        self.board.alert("disk", notice.clone());
        self.board.change(|status| status.disk_pressure_notice = notice);
        admission.admitted
    }

    /// The disk that the next step of each idle runner outside its VMs is going to take: its VM is cloned only then, so the
    /// free disk does not show it yet. `unclonedOutsideDiskGB` in Swift, which asks Tart what is there already.
    fn disk_of_coming_steps_gb(&self) -> i64 {
        let records = self.store.all().into_iter();
        let waiting = records.filter(|record| {
            let is_idle = record.phase.is_active() && record.phase != VmPhase::Busy;
            is_idle && is_outside(record) && runtime_of(record) == RuntimeId::Tart
        });
        waiting.map(|record| self.parts.settings.pool_of(&record).disk_gb).sum()
    }

    /// The record of a new instance, with a name of its own.
    pub(crate) fn new_record(&self) -> Option<(InstanceId, VmRecord)> {
        let mut entropy = [0; 4];
        if let Err(error) = self.parts.os.random(&mut entropy) {
            self.error("engine", &format!("could not name a new instance: {error}"));
            return None;
        }
        let now = self.now.get();
        let id = self.parts.naming.mint(now, u32::from_be_bytes(entropy));
        let record = VmRecord::new(id.as_str(), VmPhase::Cloning, now);
        Some((id, record))
    }

    /// Starts the instance of `slot`, or keeps `place` in the line for it.
    async fn start(self: &Arc<Self>, account: &AccountSettings, slot: &Slot, forge: Arc<dyn Forge>, place: usize) {
        let Some((id, mut record)) = self.new_record() else {
            return;
        };
        record.platform = Some(account.name().to_owned());
        let settings = &self.parts.settings;
        let pool = Some(slot).filter(|slot| slot.runtime != RuntimeId::Host);
        let pool = pool.map(|slot| settings.pools.of(slot.runtime, pool_of(slot)));
        settings.stamp(&mut record, pool, account, &self.systems());
        let project = settings.pools.project_image(slot.image.as_deref());
        record.image = project.map(str::to_owned).or(record.image);
        if let Some(size) = &slot.size {
            size.stamp(&mut record);
        }
        if slot.runtime != RuntimeId::Host && !self.takes_slot(&record, Some(place)).await {
            return;
        }
        // Before the instance exists, so that it is never without a record.
        self.store.upsert(record.clone());
        self.board.touch();
        self.drive(id, record, forge, Entry::New);
    }

    /// Removes the idle instances the plan can spare.
    pub(super) async fn scale_down(self: &Arc<Self>, plan: &Plan, demand: &Demand) {
        let surplus = match &plan.scale_down {
            ScaleDown::Delete(ids) => ids,
            ScaleDown::Held => {
                let accounts = demand.failed.iter().map(String::as_str).collect::<Vec<_>>();
                let text = format!(
                    "holding scale-down: could not read the queue of {}",
                    accounts.join(", ")
                );
                self.warn("engine", &text);
                return;
            }
        };
        for (id, record) in self.records() {
            if surplus.contains(&record.id) && self.may_remove(&id, &record).await {
                self.schedule_teardown(&id, "scale down");
            }
        }
    }

    /// Whether `record`'s instance is `ready` and its forge says now that no runner of it works. The phase comes from a
    /// list that is a few seconds old: a job that a runner took since then may be the one that left the queue.
    pub(crate) async fn is_still_idle(&self, id: &InstanceId, record: &VmRecord) -> bool {
        self.idle_runners(id, record).await.is_some()
    }

    /// [`Fleet::is_still_idle`], for a caller that removes the instance next. Where the forge refuses to remove a runner
    /// that has a job, its runners go first, so that none gets one before the teardown. A refusal keeps the instance, as
    /// does any other failure; a later pass tries again.
    pub(crate) async fn may_remove(&self, id: &InstanceId, record: &VmRecord) -> bool {
        let Some((forge, runners)) = self.idle_runners(id, record).await else {
            return false;
        };
        for runner in runners.iter().filter(|_| forge.refuses_to_remove_busy_runners()) {
            if let Err(error) = forge.delete_runner(&runner.id).await {
                let text = format!("keeping: {} did not remove its runner ({error})", forge.name());
                self.info(id.as_str(), &text);
                return false;
            }
        }
        true
    }

    /// The runners of `record`'s instance and their forge, while the instance is idle.
    async fn idle_runners(&self, id: &InstanceId, record: &VmRecord) -> Option<(Arc<dyn Forge>, Vec<ForgeRunner>)> {
        let forge = record.platform.as_deref().and_then(|account| self.forge(account));
        let forge = forge.filter(|_| record.phase == VmPhase::Ready)?;
        match self.observe(&*forge, record, true).await {
            Ok(runners) if runners.iter().any(|runner| runner.busy) => {
                self.info(id.as_str(), "keeping: its runner took a job since the pass began");
                // Its lifecycle finds it busy already, and would not count from any time.
                // Unless that job is over by now.
                if self
                    .store
                    .get(id.as_str())
                    .is_some_and(|now| now.phase == VmPhase::Ready)
                {
                    self.job_began(id);
                }
                self.update(id, |record| {
                    // It may be being deleted by now. A failed teardown is only tried again while the record says so.
                    if record.phase == VmPhase::Ready {
                        record.phase = VmPhase::Busy;
                    }
                });
                None
            }
            // One that waited for a job may have claimed one meanwhile.
            Ok(runners) => {
                let now = self.store.get(id.as_str());
                now.filter(|now| now.phase == VmPhase::Ready).map(|_| (forge, runners))
            }
            Err(error) => {
                let text = format!("holding scale-down: the runner list failed ({error})");
                self.warn(id.as_str(), &text);
                None
            }
        }
    }

    /// Records what each server can do for `kinhin doctor`.
    fn note_servers(&self) {
        for (account, forge) in self.forges() {
            if let Some(is_enforced) = forge.runners_limited_to_one_job() {
                self.record_one_job(&account, is_enforced);
            }
        }
    }
}
