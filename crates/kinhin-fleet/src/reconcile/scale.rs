//! Starting and removing what the plan says. `spawn` and `scaleDown` in `FleetReconcile.swift`.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Arc;

use kinhin_domain::{Forge, ForgeRunner, InstanceId, RuntimeId, VmPhase, VmRecord};
use kinhin_plan::scale::{Disk, IdleKey, Input, Pins, Plan, ScaleDown, Slot, admit_by_disk};

use super::demand::Demand;
use crate::fleet::Fleet;
use crate::lifecycle::Entry;
use crate::lock::lock;
use crate::settings::AccountSettings;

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
        let docker = RuntimeId::Docker;
        let refusals = self.refusals();
        let is_served = |account: &String| settings.account(account).is_some() && !refusals.refuse_all_of(account);
        let now = self.now.get();
        let mut input = Input::new(now, docker);
        input.records = self.store.all();
        input.attached = self.forges().into_keys().filter(is_served).collect();
        // Such a forge lists a job until it is done, so an instance with a job covers its own.
        let listens = |forge: &Arc<dyn Forge>| forge.listener().is_some();
        let listening = self.forges().into_iter().filter(|(_, forge)| listens(forge));
        input.includes_running = listening.map(|(account, _)| account).collect();
        input.failed_accounts.clone_from(&demand.failed);
        input.pins = Pins {
            runtimes: demand.pins.clone(),
            images: Vec::new(),
        };
        input.runners_per_vm = settings.runners;
        input.bounds = settings.bounds;
        input.runtimes = BTreeSet::from([docker, RuntimeId::Host]);
        input.runtimes.retain(|runtime| settings.runs(*runtime));
        // An instance on the machine itself has no size, so only the limits of the fleet count for it.
        input.runtime_caps = BTreeMap::from([(docker, settings.docker_cap)]);
        input.shapes = BTreeMap::from([(docker, settings.shape)]);
        input.min_idle = BTreeMap::from([(IdleKey::runtime(docker), settings.min_idle)]);
        input.held_runtimes = lock(&self.backoff).held(now);
        for (account, jobs) in &demand.jobs {
            let counts = jobs.iter().map(|(runtime, (count, _))| (*runtime, *count));
            input.demand.insert(account.clone(), counts.collect());
            let dates = jobs.iter().map(|(runtime, (_, dates))| (*runtime, dates.clone()));
            input.queue_dates.insert(account.clone(), dates.collect());
        }
        input.refused = refusals.pairs();
        // The floors are of runners in Docker.
        if refusals.refuse_everyone(docker) {
            input.bounds.min_runners = 0;
            input.min_idle.clear();
        }
        input
    }

    /// Starts the planned instances, as far as the disk can hold them. Nothing in here waits.
    pub(super) fn scale_up(self: &Arc<Self>, plan: &Plan, depth: usize) {
        self.note_servers();
        let slots = self.admit(plan.slots.clone());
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
            let settings = settings.filter(|_| !refusals.refuse(&slot.account, slot.runtime));
            settings.zip(self.forge(&slot.account))
        };
        for ((settings, forge), slot) in slots.iter().filter_map(|slot| account(slot).zip(Some(slot))) {
            self.start(settings, slot.runtime, forge);
        }
        let summary = lock(&self.backoff).summary(self.now.get());
        self.board.alert("spawn-backoff", summary);
    }

    /// The slots the free disk can hold. The disk is measured once: each instance then takes its share of that.
    fn admit(&self, slots: Vec<Slot>) -> Vec<Slot> {
        let settings = &self.parts.settings;
        let (size_gb, reserve_gb) = (settings.disk_per_instance_gb, settings.disk_reserve_gb);
        let free_gb = if slots.is_empty() {
            0
        } else {
            (self.parts.free_disk_gb)().into()
        };
        let admission = admit_by_disk(slots, Disk { free_gb, reserve_gb }, |_| size_gb);
        let notice = admission.blocked.map(|shortage| {
            format!(
                "disk pressure: {} GB free, a new docker instance needs {size_gb} GB + {reserve_gb} GB reserve — holding \
                 spawns",
                shortage.available_gb
            )
        });
        if let Some(notice) = &notice {
            self.warn("engine", notice);
        }
        self.board.alert("disk", notice.clone());
        self.board.change(|status| status.disk_pressure_notice = notice);
        admission.admitted
    }

    fn start(self: &Arc<Self>, account: &AccountSettings, runtime: RuntimeId, forge: Arc<dyn Forge>) {
        let mut entropy = [0; 4];
        if let Err(error) = self.parts.os.random(&mut entropy) {
            self.error("engine", &format!("could not name a new instance: {error}"));
            return;
        }
        let now = self.now.get();
        let id = self.parts.naming.mint(now, u32::from_be_bytes(entropy));
        let mut record = VmRecord::new(id.as_str(), VmPhase::Cloning, now);
        record.platform = Some(account.name().to_owned());
        self.parts.settings.stamp(&mut record, runtime, account.isolation);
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
                self.job_began(id);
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
