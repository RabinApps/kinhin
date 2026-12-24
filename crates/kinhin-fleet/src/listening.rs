//! The forges that hand out their jobs over a connection, as GitHub does with scale sets. The parts of
//! `FleetEngine+Accounts.swift` and `FleetEngine+Control.swift` about listeners.
//!
//! A job that such a forge has given to this fleet waits for it alone. So the fleet says before every look how many it
//! can run, and that is none while it is paused, waits for a restart or cannot start anything. Swift takes every job it is
//! offered.

use std::collections::BTreeMap;
use std::sync::Arc;

use kinhin_domain::{Forge, RuntimeId};

use crate::fleet::Fleet;
use crate::isolation::runtime_of;
use crate::lock::lock;

impl Fleet {
    /// Listens to `forge` from now on, and not to `old` any more: only one of them can have the connection.
    pub(crate) async fn listen(&self, forge: &dyn Forge, old: Option<Arc<dyn Forge>>) {
        if let Some(listeners) = old.as_ref().and_then(|old| old.listener()) {
            listeners.stop_listeners().await;
        }
        let Some(listeners) = forge.listener().filter(|_| self.board.is_running()) else {
            return;
        };
        let wake = Arc::clone(&self.wake);
        listeners.notify(Arc::new(move || wake.notify_one()));
        let run = lock(&self.run).clone();
        run.run_until_cancelled(listeners.start_listeners()).await;
    }

    /// Ends every connection, so that whoever comes next can open one. No other task runs meanwhile.
    pub(crate) async fn end_listening(&self) {
        for forge in self.forges().into_values() {
            self.tasks.spawn(async move {
                if let Some(listeners) = forge.listener() {
                    listeners.stop_listeners().await;
                }
            });
        }
        self.drain().await;
    }

    /// Tells the forges that hand out jobs how many the fleet can run for them at once.
    pub(crate) fn offer_room(&self) {
        for (account, forge) in self.forges() {
            if let Some(listeners) = forge.listener() {
                listeners.offer(&self.room_of(&account));
            }
        }
    }

    /// How many jobs `account` can have at once on each runtime: those of its own instances, and as many more as there is
    /// room for.
    fn room_of(&self, account: &str) -> BTreeMap<RuntimeId, usize> {
        let settings = &self.parts.settings;
        let refusals = self.refusals();
        if self.is_held_back() || settings.account(account).is_none() {
            return BTreeMap::new();
        }
        let mut active = self.store.all();
        active.retain(|record| record.phase.is_active());
        let count = |matches: &dyn Fn(RuntimeId, bool) -> bool| {
            let is_own = |platform: Option<&str>| platform == Some(account);
            let found = active
                .iter()
                .filter(|record| matches(runtime_of(record), is_own(record.platform.as_deref())));
            i64::try_from(found.count()).unwrap_or(i64::MAX)
        };
        let free_gb = i64::from((self.parts.free_disk_gb)()) - settings.disk_reserve_gb;
        // An instance that needs no disk always has enough of it.
        let on_disk = free_gb.checked_div(settings.disk_per_instance_gb).unwrap_or(i64::MAX);
        let free = (settings.bounds.capacity - count(&|_, _| true)).min(on_disk);
        let in_docker = settings.docker_cap - count(&|runtime, _| runtime == RuntimeId::Docker);
        let held = lock(&self.backoff).held(self.now.get());
        let places = [(RuntimeId::Docker, free.min(in_docker)), (RuntimeId::Host, free)];
        let places = places
            .into_iter()
            .filter(|(runtime, _)| settings.runs(*runtime) && !refusals.refuse(account, *runtime))
            .filter(|(runtime, _)| !held.contains(runtime));
        places
            .map(|(runtime, free)| {
                let own = count(&|on, is_own| is_own && on == runtime);
                let jobs = (own + free.max(0)).saturating_mul(settings.runners);
                (runtime, usize::try_from(jobs).unwrap_or(0))
            })
            .collect()
    }
}
