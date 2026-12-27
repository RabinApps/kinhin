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
use crate::warm::is_pooled;

impl Fleet {
    /// Listens to `forge` from now on, and not to `old` any more: only one of them can have the connection.
    pub(crate) async fn listen(&self, forge: &dyn Forge, old: Option<Arc<dyn Forge>>) {
        if let Some(listeners) = old.as_ref().and_then(|old| old.listener()) {
            listeners.stop_listeners().await;
        }
        // One that waits to try its start again begins with this forge.
        let listens = self.board.is_running() || self.board.is_waiting();
        let Some(listeners) = forge.listener().filter(|_| listens) else {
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

    /// Has the forges that push jobs do so only while the fleet is not paused. It does not wait for them, and one that cannot
    /// be reached goes on: the pause holds here all the same.
    pub(crate) fn share_pause(self: &Arc<Self>) {
        for forge in self
            .forges()
            .into_values()
            .filter(|forge| forge.pushed_runs().is_some())
        {
            let (fleet, run) = (Arc::clone(self), lock(&self.run).clone());
            self.tasks.spawn(async move {
                let share = async {
                    // One after another, and each says what holds then, so that the last word is the right one.
                    let _turn = fleet.sharing_pause.lock().await;
                    let is_paused = fleet.board.is_paused();
                    match forge.pushed_runs() {
                        Some(runs) => runs.set_paused(is_paused).await,
                        None => Ok(()),
                    }
                };
                if let Some(Err(error)) = run.run_until_cancelled(share).await {
                    let (name, account) = (forge.name(), forge.account());
                    fleet.warn(
                        "engine",
                        &format!("could not tell {name} about the pause of '{account}': {error}"),
                    );
                }
            });
        }
    }

    /// Tells the forges that hand out jobs how many the fleet can run for them at once.
    pub(crate) fn offer_room(&self) {
        let closed = self.unbuilt_images().into_iter().map(|pool| pool.image.clone());
        let closed = closed.collect();
        for (account, forge) in self.forges() {
            if let Some(listeners) = forge.listener() {
                listeners.offer(&self.room_of(&account), &closed);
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
        // A warm VM gives way to a job, or gets it.
        active.retain(|record| record.phase.is_active() && !is_pooled(record));
        let count = |matches: &dyn Fn(RuntimeId, bool) -> bool| {
            let is_own = |platform: Option<&str>| platform == Some(account);
            let found = active
                .iter()
                .filter(|record| matches(runtime_of(record), is_own(record.platform.as_deref())));
            i64::try_from(found.count()).unwrap_or(i64::MAX)
        };
        let free_gb = i64::from((self.parts.free_disk_gb)()) - settings.disk_reserve_gb;
        let in_all = settings.bounds.capacity - count(&|_, _| true);
        let room = |runtime| {
            let there = count(&|on, _| on == runtime);
            let cap = settings.shares.caps.get(&runtime).map(|cap| cap - there);
            // An instance that needs no disk always has enough of it.
            let size_gb = settings.pools.on(runtime).map(|pool| pool.disk_gb).max().unwrap_or(0);
            let on_disk = free_gb.checked_div(size_gb).unwrap_or(i64::MAX);
            in_all.min(on_disk).min(cap.unwrap_or(i64::MAX))
        };
        let held = self.held_runtimes(self.now.get());
        let places = settings
            .runtimes()
            .filter(|runtime| !refusals.refuse(account, *runtime) && !held.contains(runtime))
            .map(|runtime| (runtime, room(runtime)));
        places
            .map(|(runtime, free)| {
                let own = count(&|on, is_own| is_own && on == runtime);
                let jobs = (own + free.max(0)).saturating_mul(self.runners_on(runtime));
                (runtime, usize::try_from(jobs).unwrap_or(0))
            })
            .collect()
    }
}
