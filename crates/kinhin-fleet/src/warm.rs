//! The warm pool: VMs that are booted but that no forge knows, for the next jobs. `topUpWarmPool` and `claimWarm` in Swift.
//!
//! A forge gives a job to any of its runners, so a VM without one gets none. It is built as for the strictest account that
//! may use VMs. Only an account whose own new VM would be the same can claim it, once, and then it is that account's alone.
//! Swift gives a strict VM to accounts that are not strict too, although it reaches the internet only.

use std::collections::BTreeMap;
use std::sync::Arc;

use kinhin_core::telemetry::Counter;
use kinhin_domain::{InstanceId, RuntimeId, VmPhase, VmRecord};
use kinhin_plan::scale::{Disk, Input, Plan, Slot, SlotReason, WarmPool, admit_by_disk};

use crate::fleet::Fleet;
use crate::isolation::pool_name;
use crate::lock::lock;
use crate::refusals::Refusals;
use crate::settings::{AccountSettings, Settings, Systems};

/// Why a warm VM is removed that an engine left.
pub(crate) const LEFT: &str = "a warm VM of an earlier engine";

/// What is known about the VMs of the warm pool besides their records.
#[derive(Debug, Default)]
pub(crate) struct WarmVms {
    /// The version of the image that each was made from, as far as it can be told.
    versions: BTreeMap<InstanceId, String>,
    /// An idle fleet gave them back, so there are no new ones until there is work.
    is_held: bool,
}

/// Whether `record`'s VM waits for a job, or is on its way there.
pub(crate) fn is_pooled(record: &VmRecord) -> bool {
    record.pooled == Some(true)
}

impl Settings {
    /// The account that a warm VM is built for: the strictest of those that may use VMs. One whose runner stays outside
    /// has no use for a VM that is there before its step.
    fn warm_builder(&self, refusals: &Refusals) -> Option<&AccountSettings> {
        let able = self
            .accounts
            .iter()
            .filter(|account| !account.needs_outside_runner() && !refusals.refuse(account.name(), RuntimeId::Tart));
        // The modes are ordered from the strictest.
        able.min_by_key(|account| account.isolation)
    }

    /// Whether a new VM for `account` from the image of `record` would be built just as that one is.
    fn is_as_new(&self, record: &VmRecord, account: &AccountSettings, systems: &Systems) -> bool {
        let mut new = record.clone();
        self.stamp(&mut new, Some(self.pool_of(record)), account, systems);
        new == *record
    }
}

impl Fleet {
    /// Tells the plan how many warm VMs to keep, and who cannot use them.
    pub(crate) fn plan_warm(&self, input: &mut Input, refusals: &Refusals) {
        let settings = &self.parts.settings;
        let mut pools = settings.pools.on(RuntimeId::Tart).peekable();
        let Some((builder, shape)) = settings.warm_builder(refusals).zip(pools.peek().map(|pool| pool.shape)) else {
            return;
        };
        let missing = self.unbuilt_images();
        let wanted = pools.filter(|pool| pool.warm > 0 && !missing.contains(pool));
        // The VM of any image will do: the images differ in nothing that depends on the account.
        let mut sample = VmRecord::new("sample", VmPhase::Warm, self.now.get());
        let systems = self.systems();
        settings.stamp(
            &mut sample,
            settings.pools.on(RuntimeId::Tart).next(),
            builder,
            &systems,
        );
        let accounts = settings.accounts().iter();
        // One of Kinhin Relay has its network cut off before it starts, which a warm VM has not.
        let is_stranger =
            |account: &&AccountSettings| account.is_relay() || !settings.is_as_new(&sample, account, &systems);
        let strangers = accounts.filter(is_stranger);
        input.warm = WarmPool {
            targets: wanted
                .map(|pool| (pool.vm_name().unwrap_or_default().to_owned(), pool.warm))
                .collect(),
            max_age: settings.warm_max_age,
            shape: Some(shape),
            strangers: strangers.map(|account| account.name().to_owned()).collect(),
        };
    }

    /// Notes which version of its image the VM of `record` is going to be made from.
    pub(crate) async fn note_version(&self, id: &InstanceId, record: &VmRecord) {
        let image = &self.parts.settings.pool_of(record).image;
        if let Some(version) = self.runtime_of(record).vm_image_version(image).await {
            lock(&self.warm).versions.insert(id.clone(), version);
        }
    }

    /// Removes the warm VMs that a job must not get any more: another one would be built in another way or from another
    /// image by now.
    pub(crate) async fn retire_warm(self: &Arc<Self>) {
        let (settings, refusals, systems) = (&self.parts.settings, self.refusals(), self.systems());
        let mut warm = self.records();
        warm.retain(|(_, record)| is_pooled(record));
        lock(&self.warm)
            .versions
            .retain(|id, _| warm.iter().any(|(warm, _)| warm == id));
        for (id, record) in warm {
            // An old image keeps no warm VMs, which the plan sees to.
            let builder = settings.warm_builder(&refusals);
            let is_fit = builder.is_some_and(|builder| settings.is_as_new(&record, builder, &systems));
            if !record.phase.is_active() || (is_fit && !self.has_new_image(&id, &record).await) {
                continue;
            }
            let reason = if is_fit {
                "its image has changed"
            } else {
                "a new warm VM would be another"
            };
            self.schedule_teardown(&id, reason);
        }
    }

    /// Whether the image of `record` is another one than its VM was made from. One that cannot be read says nothing.
    async fn has_new_image(&self, id: &InstanceId, record: &VmRecord) -> bool {
        let before = lock(&self.warm).versions.get(id).cloned();
        let Some(before) = before else {
            return false;
        };
        let image = &self.parts.settings.pool_of(record).image;
        let now = self.runtime_of(record).vm_image_version(image).await;
        now.is_some_and(|now| now != before)
    }

    /// Removes the warm VMs that `plan` has no use for or whose room it needs.
    pub(crate) fn evict_warm(self: &Arc<Self>, plan: &Plan) {
        let mut records = self.records();
        records.retain(|(_, record)| plan.evict.contains(&record.id));
        records.retain(|(id, _)| self.schedule_teardown(id, "warm VM evicted").is_some());
        for (_, record) in records {
            self.telemetry()
                .count(Counter::WarmEvictions, self.attributes_of(Some(&record)));
        }
    }

    /// Gives the warm VM `id` to `account`, if it still waits and is what that account needs. Its lifecycle goes on from
    /// there. The record is changed in one step, so nobody else can have it, and after a crash it is no warm VM any more.
    /// `None` for one that somebody removed since the plan: the next pass plans anew.
    pub(crate) fn claim_warm(&self, id: &str, account: &AccountSettings) -> Option<VmRecord> {
        let (settings, systems) = (&self.parts.settings, self.systems());
        let is_free = |record: &&mut VmRecord| {
            record.phase == VmPhase::Warm && is_pooled(record) && settings.is_as_new(record, account, &systems)
        };
        let mut claimed = None;
        self.store.update(id, |record| {
            claimed = Some(record).filter(is_free).map(|record| {
                record.platform = Some(account.name().to_owned());
                record.pooled = None;
                record.phase = VmPhase::Registering;
                record.clone()
            });
        });
        claimed
    }

    /// Tells of the VM of `claimed`, which [`claim_warm`](Self::claim_warm) gave to its account.
    pub(crate) fn note_claim(&self, claimed: &VmRecord) {
        self.board.touch();
        self.telemetry()
            .count(Counter::WarmClaims, self.attributes_of(Some(claimed)));
        let account = claimed.platform.as_deref().unwrap_or_default();
        self.info(&claimed.id, &format!("claimed for {account}"));
    }

    /// Starts the warm VMs that `plan` wants, as far as the disk can hold them and nobody waits for the room. They are a
    /// convenience, so a short disk is no news here.
    pub(crate) async fn top_up_warm(self: &Arc<Self>, plan: &Plan, depth: usize) {
        let is_held = {
            let mut warm = lock(&self.warm);
            warm.is_held = warm.is_held && depth == 0;
            warm.is_held
        };
        let settings = &self.parts.settings;
        let builder = settings.warm_builder(&self.refusals());
        let Some(builder) = builder.filter(|_| !is_held && !plan.warm_spawn.is_empty()) else {
            return;
        };
        let slot = |image: &String| Slot {
            account: String::new(),
            runtime: RuntimeId::Tart,
            image: Some(image.clone()).filter(|image| !image.is_empty()),
            pool: None,
            claim: None,
            waits: false,
            reason: SlotReason::Fleet,
        };
        let wanted = plan.warm_spawn.iter();
        let wanted = wanted.flat_map(|(image, count)| (0..*count).map(move |_| slot(image)));
        let disk = Disk {
            free_gb: (self.parts.free_disk_gb)().into(),
            reserve_gb: settings.disk_reserve_gb,
        };
        let pool = |slot: &Slot| settings.pools.of(RuntimeId::Tart, slot.image.as_deref());
        let admitted = admit_by_disk(wanted.collect(), disk, |slot| pool(slot).disk_gb).admitted;
        let new = admitted
            .into_iter()
            .filter_map(|slot| self.new_record().map(|new| (slot, new)));
        for (slot, (id, mut record)) in new {
            settings.stamp(&mut record, Some(pool(&slot)), builder, &self.systems());
            record.pooled = Some(true);
            if !self.takes_slot(&record, None).await {
                continue;
            }
            self.info(
                id.as_str(),
                &format!(
                    "starting a warm VM of {}",
                    pool_name(&record).unwrap_or(&pool(&slot).image)
                ),
            );
            // Before the VM exists, so that it is never without a record.
            self.store.upsert(record.clone());
            self.board.touch();
            self.drive_warm(id, record);
        }
    }

    /// Takes the warm VM `id` for its removal, unless a job claimed it. Then there are no new ones until there is work.
    pub(crate) fn give_back_warm(&self, id: &InstanceId) -> bool {
        let mut is_taken = false;
        self.update(id, |record| {
            is_taken = is_pooled(record) && record.phase == VmPhase::Warm;
            if is_taken {
                record.phase = VmPhase::Deleting;
            }
        });
        lock(&self.warm).is_held |= is_taken;
        is_taken
    }
}
