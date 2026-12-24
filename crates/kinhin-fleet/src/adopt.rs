//! Taking over the instances an earlier engine left. `recoverIfNeeded` in `FleetReconcile.swift` and
//! `FleetAdoption.swift`.

mod decide;
mod sort;

use std::collections::BTreeMap;
use std::sync::Arc;

use kinhin_domain::{Forge, InstanceId, VmPhase, VmRecord};
use tokio::time::Instant;

use self::decide::{Decision, Finding, Listing, decide, needs_listing};
use self::sort::sort;
use crate::fleet::{Fleet, Forges};
use crate::lock::lock;
use crate::runners::Unread;

impl Fleet {
    /// Matches the records with the instances that exist. What is still there is held until its forge says how to go on.
    pub(crate) async fn recover(self: &Arc<Self>) {
        self.info("engine", "reconciling existing instances after (re)start");
        let listed = self.parts.runtime.existing_instance_ids().await;
        let listed = listed.inspect_err(|error| {
            let text = format!("could not list docker instances ({error}); keeping their records");
            self.warn("engine", &text);
        });
        let sorted = sort(self.store.all(), listed.ok().as_deref(), &self.parts.naming);
        for note in &sorted.notes {
            self.warn("engine", note);
        }
        let active = sorted.kept.iter().filter(|(_, record)| record.phase.is_active());
        let now = Instant::now();
        *lock(&self.held) = active.map(|(id, _)| (id.clone(), now)).collect();
        let records = sorted.kept.into_iter().map(|(_, record)| record).collect();
        self.store.replace_all(records);
        for id in &sorted.unknown {
            self.schedule_teardown(id, "no record says which account it is for");
        }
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
        for (id, since, record) in records {
            let account = record.platform.as_deref().unwrap_or_default();
            let decision = decide(&Finding {
                record: &record,
                names: self.runner_names(&record),
                settings: &self.parts.settings,
                timings: &self.parts.timings,
                forge: forges.get(account),
                listing: listings.get(account),
                held: since.elapsed(),
            });
            self.follow(id, record, decision);
        }
        let held = lock(&self.held).keys().map(InstanceId::to_string).collect::<Vec<_>>();
        let alert = format!(
            "holding {} recovered instance(s) until their forge answers, not registering them: {}",
            held.len(),
            held.join(", ")
        );
        self.board.alert("adoption", (!held.is_empty()).then_some(alert));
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
                self.update(&id, |record| {
                    if record.phase != VmPhase::Deleting {
                        record.phase = phase;
                    }
                });
                record.phase = phase;
                self.drive(id, record, forge, entry);
            }
        }
    }

    /// The runners on each forge that some of `records` cannot do without. Each forge is asked once. One that does not
    /// answer is left out, so its instances are held.
    async fn listings(&self, records: impl Iterator<Item = &VmRecord>, forges: &Forges) -> BTreeMap<String, Listing> {
        let accounts = records
            .filter(|record| needs_listing(record))
            .filter_map(|record| record.platform.as_deref());
        let asked: Forges = accounts
            .filter_map(|account| forges.get_key_value(account))
            .map(|(account, forge)| (account.clone(), Arc::clone(forge)))
            .collect();
        let mut listings = BTreeMap::new();
        for (account, forge) in asked {
            match self.listing(&*forge).await {
                Ok(listing) => drop(listings.insert(account, listing)),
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
