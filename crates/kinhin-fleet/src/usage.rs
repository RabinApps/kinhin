//! The CPU and memory in use by the machine and its instances. Ported from `UsageSampler.swift`.
//!
//! Docker needs a second or two to measure, and clients ask for the status every few seconds. So a sample serves everyone
//! for a moment, and an older one is given out while the next is made. A failure is logged and reads as "not measured"; it
//! never fails a status.

use std::collections::BTreeMap;
use std::mem::replace;
use std::sync::{Arc, Mutex};
use std::time::Duration;

use kinhin_domain::{HostUsage, ResourceUsage, RuntimeError, RuntimeId, VmRecord};
use tokio::sync::watch;

use crate::fleet::{Fleet, supervised};
use crate::isolation::{requested_size, runtime_of};
use crate::lock::lock;

/// How long a sample is new.
const FRESH: Duration = Duration::from_secs(2);
/// Up to this age a sample is given out while the next one is made. Then the caller waits.
const USABLE: Duration = Duration::from_secs(30);

/// What is in use.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Usage {
    /// By the whole machine. `None` when it cannot be measured.
    pub host: Option<HostUsage>,
    /// By each instance that was measured, by its id. None of those on the machine itself is, as in Swift.
    pub by_instance: BTreeMap<String, ResourceUsage>,
}

#[derive(Clone)]
struct Sample {
    /// When it was begun, on the clock that counts sleep.
    at: Duration,
    usage: Usage,
}

/// The last sample. Both locks are leaves.
#[derive(Default)]
pub(crate) struct Sampler {
    last: watch::Sender<Option<Sample>>,
    state: Mutex<State>,
}

#[derive(Default)]
struct State {
    /// Whether a sample is being made. There is never more than one.
    is_busy: bool,
    /// What was wrong with the last one on each runtime, so that it is logged once.
    problems: BTreeMap<RuntimeId, String>,
}

/// What people call `runtime`, at the start of a sentence.
fn name_of(runtime: RuntimeId) -> &'static str {
    match runtime {
        RuntimeId::Docker => "Docker",
        RuntimeId::HyperV => "Hyper-V",
        RuntimeId::Tart => "Tart",
        RuntimeId::AppleContainer | RuntimeId::Host => "Apple container",
    }
}

impl Fleet {
    /// What is in use now, or was a moment ago.
    pub(crate) async fn usage(self: &Arc<Self>) -> Usage {
        let mut samples = self.usage.last.subscribe();
        let last = samples.borrow_and_update().clone();
        let now = self.now.clock().elapsed();
        let younger_than = |age| last.clone().filter(|last| now.saturating_sub(last.at) < age);
        if let Some(last) = younger_than(FRESH) {
            return last.usage;
        }
        self.begin_sample(now);
        if let Some(last) = younger_than(USABLE) {
            return last.usage;
        }
        // Its sender is in this fleet, so the only answer is that there is a new one.
        drop(samples.changed().await);
        let next = samples.borrow().clone();
        next.map(|next| next.usage).unwrap_or_default()
    }

    /// Makes a sample beside the caller, unless one is being made.
    fn begin_sample(self: &Arc<Self>, at: Duration) {
        if replace(&mut lock(&self.usage.state).is_busy, true) {
            return;
        }
        let fleet = Arc::clone(self);
        self.tasks.spawn(async move {
            let worker = Arc::clone(&fleet);
            let usage = supervised(&fleet.tasks, async move { worker.sample().await }).await;
            // Whoever comes in between begins another one. The other way round they could wait for one that is over.
            lock(&fleet.usage.state).is_busy = false;
            let usage = usage.unwrap_or_default();
            fleet.usage.last.send_replace(Some(Sample { at, usage }));
        });
    }

    async fn sample(&self) -> Usage {
        let measure = Arc::clone(&self.parts.host_usage);
        let host = self.tasks.spawn_blocking(move || measure());
        let by_instance = self.usage_in_containers().await;
        let host = host.await.ok().flatten();
        Usage { host, by_instance }
    }

    async fn usage_in_containers(&self) -> BTreeMap<String, ResourceUsage> {
        let mut by_instance = BTreeMap::new();
        // The end of the engine does not wait for them.
        let run = lock(&self.run).clone();
        let records = self.store.all();
        for (runtime, instances) in self.runtimes().filter(|(runtime, _)| *runtime != RuntimeId::Host) {
            let is_there = |record: &VmRecord| record.phase.is_active() && runtime_of(record) == runtime;
            if !records.iter().any(is_there) {
                continue;
            }
            let naming = &self.parts.naming;
            let size_of = |record: &VmRecord| {
                let id = naming.existing_instance_id(&record.id).ok()?;
                Some((id, requested_size(record)?))
            };
            instances.know_sizes(
                records
                    .iter()
                    .filter(|record| is_there(record))
                    .filter_map(size_of)
                    .collect(),
            );
            let problem = match instances.usage(&run).await {
                Ok(usage) => {
                    by_instance.extend(usage.into_iter().map(|(id, usage)| (id.to_string(), usage)));
                    None
                }
                Err(RuntimeError::Cancelled) => return by_instance,
                Err(error) => Some(error.to_string()),
            };
            self.note_unmeasured(runtime, problem);
        }
        by_instance
    }

    /// Says once that the instances on `runtime` cannot be measured.
    fn note_unmeasured(&self, runtime: RuntimeId, problem: Option<String>) {
        let problems = &mut lock(&self.usage.state).problems;
        let Some(problem) = problem else {
            problems.remove(&runtime);
            return;
        };
        if problems.insert(runtime, problem.clone()).as_ref() != Some(&problem) {
            let name = name_of(runtime);
            self.warn("usage", &format!("{name} stats unavailable: {problem}"));
        }
    }
}
