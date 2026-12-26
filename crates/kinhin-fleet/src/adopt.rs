//! Taking over the instances an earlier engine left. `recoverIfNeeded` in `FleetReconcile.swift` and
//! `FleetAdoption.swift`.

mod claim;
mod decide;
mod sort;

use std::collections::BTreeMap;
use std::sync::Arc;

use kinhin_domain::{Forge, InstanceId, RuntimeId, VmPhase, VmRecord, counted};
use tokio::time::Instant;

use self::claim::{Claim, claim};
use self::decide::{Decision, Finding, Listing, decide, needs_listing};
use self::sort::{Listed, sort};
use crate::fleet::{Fleet, Forges};
use crate::isolation::stamp_outside;
use crate::lifecycle::Entry;
use crate::lock::lock;
use crate::runners::Unread;
use crate::warm::{LEFT, is_pooled};

impl Fleet {
    /// Matches the records with the instances that exist. What is still there is held until its forge says how to go on.
    pub(crate) async fn recover(self: &Arc<Self>) {
        self.info("engine", "reconciling existing instances after (re)start");
        self.look_at_guests().await;
        let mut listed = Listed::new();
        for (runtime, instances) in self.runtimes() {
            match instances.existing_instance_ids().await {
                Ok(ids) => drop(listed.insert(runtime, ids)),
                // Nothing is known to be there, and that it may not be installed is no news.
                Err(_) if !self.needs(runtime) => {}
                Err(error) => {
                    let runtime = runtime.as_str();
                    let text = format!("could not list {runtime} instances ({error}); keeping their records");
                    self.warn("engine", &text);
                }
            }
        }
        let of_one_system = [
            (RuntimeId::AppleContainer, &self.parts.apple),
            (RuntimeId::Tart, &self.parts.tart),
            (RuntimeId::HyperV, &self.parts.hyperv),
        ];
        // A record from there, in a state folder that was copied here.
        let gone = of_one_system.iter().filter(|(_, runtime)| runtime.is_none());
        listed.extend(gone.map(|(id, _)| (*id, Vec::new())));
        let new = |id: &InstanceId, runtime| self.unclaimed(id, runtime);
        let sorted = sort(self.store.all(), &listed, &self.parts.naming, new);
        for note in &sorted.notes {
            self.warn("engine", note);
        }
        let (warm, kept): (Vec<_>, Vec<_>) = sorted.kept.iter().partition(|(_, record)| is_pooled(record));
        let active = kept.into_iter().filter(|(_, record)| record.phase.is_active());
        let warm: Vec<_> = warm.into_iter().map(|(id, _)| id.clone()).collect();
        let now = Instant::now();
        *lock(&self.held) = active.map(|(id, _)| (id.clone(), now)).collect();
        let records = sorted.kept.into_iter().map(|(_, record)| record).collect();
        self.store.replace_all(records);
        // No job has claimed them, and nobody knows whether the config or their image is still the one they were made with.
        // Swift keeps them.
        for id in warm {
            self.schedule_teardown(&id, LEFT);
        }
    }

    /// Holds an instance on `runtime` that has no record until the forges say whether it runs a job.
    pub(crate) fn hold_unclaimed(&self, id: InstanceId, runtime: RuntimeId) {
        self.store.upsert(self.unclaimed(&id, runtime));
        lock(&self.held).insert(id, Instant::now());
    }

    /// A record for an instance that has lost its own: which account it is for, and how it was built, is not known.
    fn unclaimed(&self, id: &InstanceId, runtime: RuntimeId) -> VmRecord {
        let mut record = VmRecord::new(id.as_str(), VmPhase::Registering, self.now.get());
        record.set_runtime_id(Some(runtime));
        // Their names depend on it.
        record.runners = Some(self.runners_on(runtime));
        let mode = self.parts.settings.lost_mode(runtime);
        record.isolation = mode.map(|mode| mode.as_str().to_owned());
        if self.runtime(runtime).keeps_runner_outside(id) {
            stamp_outside(&mut record);
        }
        record
    }

    /// Looks at every held instance again. The pass does it before the plan, which counts them.
    pub(crate) async fn settle(self: &Arc<Self>) {
        let held = lock(&self.held).clone();
        if held.is_empty() {
            return;
        }
        let forges = self.forges();
        let records: Vec<_> = held
            .into_iter()
            .filter_map(|(id, since)| self.store.get(id.as_str()).map(|record| (id, since, record)))
            .collect();
        let listings = self.listings(records.iter().map(|(.., record)| record), &forges).await;
        let (refusals, systems) = (self.refusals(), self.systems());
        for (id, since, record) in records {
            let decision = match &record.platform {
                Some(account) => decide(&Finding {
                    record: &record,
                    account,
                    names: self.runner_names(&record),
                    settings: &self.parts.settings,
                    refusals: &refusals,
                    systems: &systems,
                    timings: &self.parts.timings,
                    forge: forges.get(account),
                    listing: listings.get(account),
                    held: since.elapsed(),
                }),
                None => self.claim(&id, since, &forges, &listings),
            };
            self.follow(id, record, decision);
        }
        let held = lock(&self.held).keys().map(InstanceId::to_string).collect::<Vec<_>>();
        let alert = format!(
            "holding {} until the forge answers, without registering again: {}",
            counted(held.len(), "recovered instance", "recovered instances"),
            held.join(", ")
        );
        self.board.alert("adoption", (!held.is_empty()).then_some(alert));
    }

    /// How an instance goes on whose record names no account.
    fn claim(
        &self,
        id: &InstanceId,
        since: Instant,
        forges: &Forges,
        listings: &BTreeMap<String, Listing>,
    ) -> Decision {
        let accounts = self.parts.settings.accounts().iter();
        let answers = accounts.map(|account| (account.name(), listings.get(account.name())));
        match claim(id, answers, since.elapsed(), self.parts.timings.longest_job()) {
            Claim::Unclear => Decision::Hold,
            Claim::Nobody => Decision::Delete("it has no record, and no forge has a job in it".to_owned()),
            Claim::Busy(account) => forges.get(&account).map_or(Decision::Hold, |forge| Decision::Drive {
                forge: Arc::clone(forge),
                entry: Entry::Registered,
                phase: VmPhase::Busy,
            }),
        }
    }

    fn follow(self: &Arc<Self>, id: InstanceId, mut record: VmRecord, decision: Decision) {
        match decision {
            Decision::Hold => {}
            Decision::Delete(reason) => {
                self.schedule_teardown(&id, reason);
            }
            Decision::Drive { forge, entry, phase } => {
                lock(&self.held).remove(&id);
                self.info(id.as_str(), &format!("recovered; going on from {}", phase.as_str()));
                let account = forge.account().to_string();
                self.update(&id, |record| {
                    if record.phase != VmPhase::Deleting {
                        record.phase = phase;
                    }
                    record.platform = Some(account.clone());
                });
                record.phase = phase;
                record.platform = Some(account);
                self.drive(id, record, forge, entry);
            }
        }
    }

    /// The runners on each forge that some of `records` cannot do without. Each forge is asked once. One that does not
    /// answer is left out, so its instances are held.
    async fn listings(&self, records: impl Iterator<Item = &VmRecord>, forges: &Forges) -> BTreeMap<String, Listing> {
        let records: Vec<_> = records.collect();
        let is_asked = |account: &str| {
            records.iter().any(|record| match record.platform.as_deref() {
                Some(own) => own == account && needs_listing(record),
                None => true,
            })
        };
        let mut listings = BTreeMap::new();
        for (account, forge) in forges.iter().filter(|(account, _)| is_asked(account)) {
            match self.listing(&**forge).await {
                Ok(listing) => drop(listings.insert(account.clone(), listing)),
                Err(error) => {
                    let text = format!("could not read the runners of account '{account}' for recovery: {error}");
                    self.warn("engine", &text);
                }
            }
        }
        listings
    }

    async fn listing(&self, forge: &dyn Forge) -> Result<Listing, Unread> {
        // The list comes first: that call shows whether there is one.
        let runners = self.directory.fresh(forge).await?;
        let running = forge.unlisted_runner_activity(true).await?;
        Ok(Listing { runners, running })
    }
}
