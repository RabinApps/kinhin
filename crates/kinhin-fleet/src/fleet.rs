//! What the tasks of the engine share.

use std::collections::{BTreeMap, BTreeSet};
use std::future::Future;
use std::sync::{Arc, Mutex};

use kinhin_core::telemetry::{Attributes, Counter, attribute};
use kinhin_domain::{Forge, InstanceId, RedactedText, Runtime, RuntimeId, VmRecord};
use kinhin_plan::backoff::SpawnBackoff;
use tokio::sync::{Notify, Semaphore};
use tokio::task::JoinError;
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;
use tokio_util::task::TaskTracker;

use crate::accounts::Retry;
use crate::board::Board;
use crate::error::EngineError;
use crate::eta::Eta;
use crate::healing::Healer;
use crate::hold::DrainHold;
use crate::image_updates::ImageFollower;
use crate::isolation::runtime_of;
use crate::jobs::Jobs;
use crate::live_log::LiveLogs;
use crate::lock::lock;
use crate::now::Now;
use crate::one_job::{MARKS, OneJobMarks};
use crate::pacer::Pacer;
use crate::parts::Parts;
use crate::pipeline::PipelineCache;
use crate::project_files::ProjectFiles;
use crate::project_images::ProjectBuilds;
use crate::reconcile::Unbuilt;
use crate::refusals::Refusal;
use crate::runners::Directory;
use crate::settings::Systems;
use crate::slots::Line;
use crate::store::Store;
use crate::sweep::Sightings;
use crate::telemetry::Reports;
use crate::usage::Sampler;
use crate::warm::WarmVms;

/// How many teardowns run at once.
const TEARDOWNS: usize = 8;
/// How many forges are asked at once.
const FORGE_READS: usize = 4;

/// The attached forges by account.
pub(crate) type Forges = BTreeMap<String, Arc<dyn Forge>>;

/// The state of the engine. The reconcile task, the lifecycle of each instance and each teardown hold it.
///
/// | Lock | Guards | Held |
/// |---|---|---|
/// | `run` | the token that ends everything the engine started since the last start | to copy it, or put a new one there |
/// | `forges` | the forge of each attached account | to copy it, or add or replace one |
/// | `retry` | when an account that failed is tried again | to read or change it |
/// | `backoff` | the starts that failed in a row | to read or change it |
/// | `held` | the recovered instances nothing drives yet, and since when | to copy it, or add or remove one |
/// | `lifecycles` | how to end each lifecycle and see its end | to add, find or remove one; cancelling under it wakes tasks and runs nothing |
/// | `teardowns` | the instances that are being torn down | to add, find or remove one |
/// | `spared` | the instances whose teardown waits because they may run a job, and since when | to copy or replace it |
/// | `ordered` | the instances a client wants removed, busy or not | to add, find or remove one |
/// | `refused` | what `isolation: strict` refused at the last look | to replace it |
/// | `unbuilt` | the images that are missing, at the last look | to replace it |
/// | `waiting` | why jobs wait that only another config helps, as the log and the status last said | to take it out and put it back |
/// | `systems` | the system in the VMs of each image, at the last look | to copy or replace it |
/// | `warm` | what is known about the VMs of the warm pool | to read or change it |
/// | `line` | what the fleet waits for among the tasks | to read or change it |
/// | `sightings` | what the last sweep did not know | to take it out and put it back |
/// | in `eta`, `jobs`, `reports`, `usage`, `healer`, `follower`, `builds`, `files`, `store`, `board`, `directory`, `pacer`, `hold`, `pipelines`, `live_logs` | see there | |
///
/// `attaching` is no such lock: whoever puts another forge in the place of one holds it until it listens to the new one.
/// Nor is `sharing_pause`, which is held while a forge is asked.
///
/// Each is a leaf: no two of them are held at once, except `writing` in [`Store`] and the file in [`Healer`], and none across an await.
///
/// Every task is spawned on `tasks`, which the engine waits for. One that works for an instance runs inside
/// [`supervised`], so that a panic is a failure of that instance only.
pub(crate) struct Fleet {
    pub(crate) parts: Parts,
    pub(crate) now: Now,
    pub(crate) store: Store,
    pub(crate) board: Board,
    pub(crate) directory: Directory,
    pub(crate) pacer: Pacer,
    pub(crate) marks: OneJobMarks,
    pub(crate) hold: DrainHold,
    pub(crate) healer: Healer,
    pub(crate) follower: ImageFollower,
    pub(crate) builds: ProjectBuilds,
    pub(crate) files: ProjectFiles,
    pub(crate) eta: Eta,
    pub(crate) jobs: Jobs,
    pub(crate) usage: Sampler,
    pub(crate) reports: Reports,
    pub(crate) pipelines: PipelineCache,
    pub(crate) live_logs: LiveLogs,
    pub(crate) run: Mutex<CancellationToken>,
    pub(crate) forges: Mutex<Forges>,
    /// Held while a forge takes the place of another, so that only one of them listens in the end.
    pub(crate) attaching: tokio::sync::Mutex<()>,
    /// Held while a forge is told about a pause.
    pub(crate) sharing_pause: tokio::sync::Mutex<()>,
    pub(crate) retry: Mutex<Retry>,
    pub(crate) backoff: Mutex<SpawnBackoff>,
    pub(crate) held: Mutex<BTreeMap<InstanceId, Instant>>,
    pub(crate) lifecycles: Mutex<BTreeMap<InstanceId, Life>>,
    pub(crate) teardowns: Mutex<BTreeSet<InstanceId>>,
    pub(crate) spared: Mutex<BTreeMap<InstanceId, Instant>>,
    pub(crate) ordered: Mutex<BTreeSet<InstanceId>>,
    pub(crate) refused: Mutex<Vec<(String, Refusal)>>,
    pub(crate) unbuilt: Mutex<Unbuilt>,
    pub(crate) waiting: Mutex<BTreeMap<String, String>>,
    pub(crate) systems: Mutex<Systems>,
    pub(crate) warm: Mutex<WarmVms>,
    pub(crate) line: Mutex<Line>,
    pub(crate) sightings: Mutex<Sightings>,
    pub(crate) tasks: TaskTracker,
    /// One permit for each teardown that may run.
    pub(crate) teardown_slots: Semaphore,
    /// One permit for each forge that may be asked.
    pub(crate) forge_reads: Arc<Semaphore>,
    /// Starts the next pass at once.
    pub(crate) wake: Arc<Notify>,
}

/// The lifecycle of one instance, seen from outside.
#[derive(Clone, Default)]
pub(crate) struct Life {
    /// Ends it.
    pub(crate) cancel: CancellationToken,
    /// Is cancelled when it has ended and will not touch the instance again.
    pub(crate) ended: CancellationToken,
}

impl Fleet {
    pub(crate) fn new(parts: Parts) -> Result<Self, EngineError> {
        let now = Now::new(Arc::clone(&parts.clock))?;
        let file = parts.state_directory.join("fleet.json");
        let (store, set_aside) = Store::open(Arc::clone(&parts.os), now.clone(), parts.log.clone(), file);
        let board = Board::new(&parts.settings, now.get(), Arc::clone(&parts.redactor));
        if let Some(set_aside) = set_aside {
            board.alert("store:fleet", Some(set_aside.message()));
        }
        Ok(Self {
            store,
            board,
            directory: Directory::new(parts.timings.runner_list),
            pacer: Pacer::new(parts.timings.spawn),
            marks: OneJobMarks::new(Arc::clone(&parts.os), parts.state_directory.join(MARKS)),
            hold: DrainHold::default(),
            healer: Healer::new(&parts, now.clone()),
            follower: ImageFollower::default(),
            builds: ProjectBuilds::default(),
            files: ProjectFiles::default(),
            eta: Eta::new(&parts.settings.eta, parts.eta_file.clone()),
            jobs: Jobs::default(),
            usage: Sampler::default(),
            reports: Reports::default(),
            pipelines: PipelineCache::default(),
            live_logs: LiveLogs::default(),
            run: Mutex::default(),
            forges: Mutex::default(),
            attaching: tokio::sync::Mutex::default(),
            sharing_pause: tokio::sync::Mutex::default(),
            retry: Mutex::new(Retry::new(parts.timings.retry)),
            backoff: Mutex::default(),
            held: Mutex::default(),
            lifecycles: Mutex::default(),
            teardowns: Mutex::default(),
            spared: Mutex::default(),
            ordered: Mutex::default(),
            refused: Mutex::default(),
            unbuilt: Mutex::default(),
            waiting: Mutex::default(),
            systems: Mutex::new(parts.settings.systems.clone()),
            warm: Mutex::default(),
            line: Mutex::default(),
            sightings: Mutex::default(),
            tasks: TaskTracker::new(),
            teardown_slots: Semaphore::new(TEARDOWNS),
            forge_reads: Arc::new(Semaphore::new(FORGE_READS)),
            wake: Arc::default(),
            now,
            parts,
        })
    }

    /// The attached forges.
    pub(crate) fn forges(&self) -> Forges {
        lock(&self.forges).clone()
    }

    /// The forge of `account`, if it is attached.
    pub(crate) fn forge(&self, account: &str) -> Option<Arc<dyn Forge>> {
        lock(&self.forges).get(account).cloned()
    }

    /// Changes the record of `id` and tells those who look at the status.
    pub(crate) fn update(&self, id: &InstanceId, change: impl FnOnce(&mut VmRecord)) {
        if self.store.update(id.as_str(), change) {
            self.board.touch();
        }
    }

    /// The runtimes this engine has.
    pub(crate) fn runtimes(&self) -> impl Iterator<Item = (RuntimeId, &Arc<dyn Runtime>)> {
        let apple = self.parts.apple.iter().map(|apple| (RuntimeId::AppleContainer, apple));
        let others = [
            (RuntimeId::Docker, &self.parts.runtime),
            (RuntimeId::Host, &self.parts.host),
        ];
        let tart = self.parts.tart.iter().map(|tart| (RuntimeId::Tart, tart));
        let hyperv = self.parts.hyperv.iter().map(|hyperv| (RuntimeId::HyperV, hyperv));
        apple.chain(tart).chain(hyperv).chain(others)
    }

    /// Whether it matters that `runtime` does not answer. One that the config does not name may not be installed at all.
    pub(crate) fn needs(&self, runtime: RuntimeId) -> bool {
        let is_there = |record: &VmRecord| runtime_of(record) == runtime;
        self.parts.settings.runs(runtime) || self.store.all().iter().any(is_there)
    }

    /// The one `record`'s instance is on.
    pub(crate) fn runtime_of(&self, record: &VmRecord) -> &Arc<dyn Runtime> {
        self.runtime(runtime_of(record))
    }

    /// The runtime `id`, or Docker where there is none such.
    pub(crate) fn runtime(&self, id: RuntimeId) -> &Arc<dyn Runtime> {
        let found = self.runtimes().find(|(runtime, _)| *runtime == id);
        found.map_or(&self.parts.runtime, |(_, runtime)| runtime)
    }

    /// Counts an instance on `runtime` that never got a runner online.
    pub(crate) fn start_failed(&self, runtime: RuntimeId, reason: &str) {
        let reason = self.redacted(reason);
        let attributes = Attributes::from([(attribute::POOL, runtime.as_str().to_owned())]);
        self.telemetry().count(Counter::SpawnFailures, attributes);
        let delay = lock(&self.backoff).record_failure(runtime, reason.clone(), self.now.get());
        if delay > 0 {
            let runtime = runtime.as_str();
            let text =
                format!("{runtime} runners failed to start repeatedly; holding new ones for {delay}s — {reason}");
            self.warn("engine", &text);
        }
    }

    /// A runner came online on `runtime`: starts work there.
    pub(crate) fn start_worked(&self, runtime: RuntimeId) {
        lock(&self.backoff).record_success(runtime);
    }

    pub(crate) fn redacted(&self, text: &str) -> RedactedText {
        RedactedText::new(text, &*self.parts.redactor)
    }

    pub(crate) fn info(&self, component: &str, text: &str) {
        self.log_of(component).info(component, text);
    }

    pub(crate) fn warn(&self, component: &str, text: &str) {
        self.log_of(component).warn(component, text);
    }

    pub(crate) fn error(&self, component: &str, text: &str) {
        self.log_of(component).error(component, text);
    }

    /// Waits until every task has ended. No new one may be started meanwhile, except by those tasks.
    pub(crate) async fn drain(&self) {
        self.tasks.close();
        self.tasks.wait().await;
        self.tasks.reopen();
    }
}

/// Runs `work` in a task of its own, so that a panic in it is an error here.
pub(crate) async fn supervised<T: Send + 'static>(
    tasks: &TaskTracker,
    work: impl Future<Output = T> + Send + 'static,
) -> Result<T, JoinError> {
    tasks.spawn(work).await
}
