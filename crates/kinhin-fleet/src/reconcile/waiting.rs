//! Says why jobs wait that only another config helps. Swift says it of no pool without room.

use std::collections::BTreeMap;

use kinhin_domain::RuntimeId;

use super::demand::Demand;
use crate::fleet::Fleet;
use crate::lock::lock;

/// The alert about the jobs that nothing here can run.
const UNSERVABLE: &str = "unservable-jobs";

impl Fleet {
    /// Shows in the status why jobs of `demand` wait, for as long as they do, and says it in the log, once until it changes.
    pub(super) fn show_waiting(&self, demand: &Demand) {
        let mut notices = self.without_room(demand);
        if !demand.unservable.is_empty() {
            let reasons: Vec<_> = demand.unservable.iter().map(String::as_str).collect();
            let notice = format!("jobs wait that no runner here could take: {}", reasons.join("; "));
            notices.insert(UNSERVABLE.to_owned(), notice);
        }
        let before = std::mem::take(&mut *lock(&self.waiting));
        if !demand.failed.is_empty() {
            // The jobs of an account whose queue could not be read may still wait.
            for (source, notice) in &before {
                notices.entry(source.clone()).or_insert_with(|| notice.clone());
            }
        }
        for (source, notice) in notices
            .iter()
            .filter(|(source, notice)| before.get(*source) != Some(notice))
        {
            self.warn("engine", notice);
            self.board.alert(source, Some(notice.clone()));
        }
        for source in before.keys().filter(|source| !notices.contains_key(*source)) {
            self.board.alert(source, None);
        }
        *lock(&self.waiting) = notices;
    }

    /// The pools that jobs of `demand` wait for although not one instance of them fits on this machine, by the source of
    /// their alert.
    fn without_room(&self, demand: &Demand) -> BTreeMap<String, String> {
        let settings = &self.parts.settings;
        let input = self.plan_input(demand);
        let keys = demand.by_pool.values().flat_map(BTreeMap::keys);
        keys.filter(|key| !input.can_ever_start(key))
            .map(|key| {
                let pool = settings.pools.of(key.on(), key.name());
                // All VMs have one size.
                let source = match key.on() {
                    RuntimeId::Tart => "no-room:tart".to_owned(),
                    _ => format!("no-room:{key}"),
                };
                (source, settings.no_room(pool))
            })
            .collect()
    }
}
