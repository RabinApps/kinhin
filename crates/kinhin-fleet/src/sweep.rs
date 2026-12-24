//! Finding what nobody looks after: instances without a record, runners without an instance, and recovered instances that
//! are gone. The sweeps of `FleetEngine+Watchdog.swift`.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::{Forge, ForgeRunner, InstanceId, InstanceState, RuntimeId};
use tokio::time::Instant;

use crate::fleet::Fleet;
use crate::isolation::{instance_of_runner, runtime_of};
use crate::lock::lock;

/// Since when something is unknown.
type Since<K> = BTreeMap<K, Instant>;

/// What the last sweep did not know.
#[derive(Clone, Debug, Default)]
pub(crate) struct Sightings {
    swept: Option<Instant>,
    /// By runtime and name.
    instances: Since<(RuntimeId, InstanceId)>,
    /// By account and runner id.
    runners: Since<(String, String)>,
}

/// Remembers since when each of `unknown` is that, and forgets the others.
fn since<K: Ord>(seen: &Since<K>, unknown: impl IntoIterator<Item = K>, now: Instant) -> Since<K> {
    let since = |key: K| {
        let first = seen.get(&key).copied().unwrap_or(now);
        (key, first)
    };
    unknown.into_iter().map(since).collect()
}

/// Those that have been unknown for `grace`.
fn overdue<K: Clone>(seen: &Since<K>, grace: Duration, now: Instant) -> Vec<K> {
    let is_overdue = |since: Instant| now - since >= grace;
    let overdue = seen.iter().filter(|(_, since)| is_overdue(**since));
    overdue.map(|(key, _)| key.clone()).collect()
}

impl Fleet {
    /// Sweeps when it is time to. A runtime or a forge that does not answer proves nothing, so nothing is removed then.
    pub(crate) async fn sweep(self: &Arc<Self>) {
        let now = Instant::now();
        let mut sightings = lock(&self.sightings).clone();
        let is_due = |swept: Instant| now - swept >= self.parts.timings.sweep;
        if !sightings.swept.is_none_or(is_due) {
            return;
        }
        sightings.swept = Some(now);
        self.sweep_instances(&mut sightings.instances, now).await;
        self.sweep_runners(&mut sightings.runners, now).await;
        self.sweep_held().await;
        self.sweep_leftovers().await;
        *lock(&self.sightings) = sightings;
    }

    /// Lets each runtime remove what an instance of its own left behind, such as a network.
    async fn sweep_leftovers(&self) {
        for (runtime, instances) in self.runtimes() {
            let swept = instances
                .sweep_leftovers(self.parts.timings.orphan, self.now.get())
                .await;
            if let Err(error) = swept.or_else(|error| if self.needs(runtime) { Err(error) } else { Ok(()) }) {
                let runtime = runtime.as_str();
                self.warn(
                    "engine",
                    &format!("could not clean up after the instances on {runtime}: {error}"),
                );
            }
        }
    }

    /// The instances that have a record or are being removed.
    fn known(&self) -> BTreeSet<InstanceId> {
        let mut known = lock(&self.teardowns).clone();
        known.extend(self.records().into_iter().map(|(id, _)| id));
        known
    }

    /// A record is written before its instance is made, so an instance that stays without one was lost. Only names that
    /// kinhin generates count: a person may have named another one.
    async fn sweep_instances(self: &Arc<Self>, seen: &mut Since<(RuntimeId, InstanceId)>, now: Instant) {
        let mut unknown = Vec::new();
        for (runtime, instances) in self.runtimes() {
            match instances.existing_instance_ids().await {
                Ok(ids) => {
                    let known = self.known();
                    let is_unknown =
                        |id: &InstanceId| self.parts.naming.is_generated(id.as_str()) && !known.contains(id);
                    unknown.extend(ids.into_iter().filter(is_unknown).map(|id| (runtime, id)));
                }
                Err(_) if !self.needs(runtime) && !seen.keys().any(|(on, _)| *on == runtime) => {}
                Err(error) => {
                    let name = runtime.as_str();
                    self.warn("engine", &format!("orphan sweep could not list {name}: {error}"));
                    // What was unknown there still is.
                    unknown.extend(seen.keys().filter(|(other, _)| *other == runtime).cloned());
                }
            }
        }
        *seen = since(seen, unknown, now);
        let names = seen.keys().map(|(_, id)| id.as_str()).collect::<Vec<_>>().join(", ");
        let alert = format!("unmanaged instance(s) with no record: {names} (removed if they stay unclaimed)");
        self.board.alert("orphans", (!seen.is_empty()).then_some(alert));
        let grace = self.parts.timings.orphan;
        for (runtime, id) in overdue(seen, grace, now) {
            let text = format!(
                "no record for {} s; asking every forge whether it runs a job",
                grace.as_secs()
            );
            self.warn(id.as_str(), &text);
            self.hold_unclaimed(id, runtime);
        }
    }

    /// Runners that an engine registered and did not live to remove. Only offline ones with a generated name go, after
    /// longer than another engine on the same account needs to bring its own online.
    async fn sweep_runners(&self, seen: &mut Since<(String, String)>, now: Instant) {
        for (account, forge) in self.forges() {
            // A server may have no runner list at all, so a failure is not worth a word.
            let Ok(runners) = self.directory.fresh(&*forge).await else {
                continue;
            };
            let known = self.known();
            let is_orphan = |runner: &&ForgeRunner| {
                let instance = instance_of_runner(&runner.name);
                let is_known = known.iter().any(|id| id.as_str() == instance);
                !runner.online && !runner.busy && self.parts.naming.is_generated(instance) && !is_known
            };
            let orphans: BTreeMap<_, _> = runners
                .iter()
                .filter(is_orphan)
                .map(|runner| ((account.clone(), runner.id.clone()), runner))
                .collect();
            let own = since(seen, orphans.keys().cloned(), now);
            let overdue = overdue(&own, self.parts.timings.orphan, now);
            for (_, runner) in orphans.iter().filter(|(key, _)| overdue.contains(key)) {
                self.remove_orphan(&*forge, runner).await;
            }
            seen.retain(|(other, _), _| *other != account);
            seen.extend(own);
        }
    }

    async fn remove_orphan(&self, forge: &dyn Forge, runner: &ForgeRunner) {
        self.warn("engine", &format!("removing orphaned runner {}", runner.name));
        if let Err(error) = forge.delete_runner(&runner.id).await {
            let text = format!("could not remove orphaned runner {}: {error}", runner.name);
            self.warn("engine", &text);
        }
    }

    /// Nothing watches an instance that is held, so this notices when it is gone.
    async fn sweep_held(self: &Arc<Self>) {
        let held = lock(&self.held).clone();
        let ids = overdue(&held, self.parts.timings.unwatched, Instant::now());
        for (runtime, instances) in self.runtimes() {
            let is_here = |id: &InstanceId| {
                let record = self.store.get(id.as_str());
                record.is_some_and(|record| runtime_of(&record) == runtime)
            };
            let ids: Vec<_> = ids.iter().filter(|id| is_here(id)).cloned().collect();
            if ids.is_empty() {
                continue;
            }
            match instances.states(&ids).await {
                Ok(states) => {
                    let gone = states.iter().filter(|(_, state)| **state != InstanceState::Running);
                    // One that is being removed already was recorded, or somebody asked for it.
                    let begun = |id| self.schedule_teardown(id, "the held instance no longer runs").is_some();
                    for (id, state) in gone.filter(|(id, _)| begun(id)) {
                        self.note_recycled(id.as_str(), *state);
                    }
                }
                Err(error) => {
                    self.warn("engine", &format!("could not check the held instances: {error}"));
                }
            }
        }
    }
}
