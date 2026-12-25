//! A Docker whose registration script really registers.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{
    HostOs, InstanceId, InstanceState, IsolationMode, OutputSink, RegistrationRequest, RepoRoute, ResourceUsage,
    Runtime, RuntimeError, RuntimeHealth, RuntimeId, Secret, ShellResult, Timestamp,
};
use kinhin_testkit::control::FakeError;
use kinhin_testkit::runtime::{FakeRuntime, RuntimeOperation};
use tokio::sync::Notify;
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use crate::forge::TestForge;

/// What the script says that removes a runner, before its number.
pub const REMOVES: &str = "remove runner ";

/// The testkit's runtime. A script that succeeds brings the runners of its instance online.
pub struct TestRuntime {
    pub fake: Arc<FakeRuntime>,
    pub forges: BTreeMap<String, Arc<TestForge>>,
    /// Whether the runners come online.
    pub registers: AtomicBool,
    /// The next call of this operation panics.
    pub panics: Mutex<Option<RuntimeOperation>>,
    pub teardowns: Teardowns,
    /// The isolation each registration was asked for.
    pub modes: Mutex<Vec<IsolationMode>>,
    /// A stream of output goes on after what there is, until it is cancelled.
    pub keeps_streams: AtomicBool,
    /// How many streams have delivered what there is.
    pub delivered: AtomicUsize,
    /// When each stream began.
    pub streams: Mutex<Vec<Instant>>,
    /// Every instance keeps its runner outside.
    pub has_outside_runners: AtomicBool,
    /// The container pools without an image, or the images that are missing; `None` when they cannot be listed.
    pub without_image: Mutex<Option<BTreeSet<String>>>,
    /// The system in its VMs.
    pub guest: Mutex<Option<HostOs>>,
    /// The images that are of Linux, whatever `guest` says.
    pub linux_images: Mutex<BTreeSet<String>>,
    /// The versions of the images that say so.
    pub versions: Mutex<BTreeMap<String, String>>,
    /// The instances that were made here and are not removed yet.
    present: Mutex<BTreeSet<InstanceId>>,
    /// The most of them there were at once.
    pub crowd: AtomicUsize,
    /// How often it was asked to clean up after its instances.
    pub leftovers: AtomicUsize,
    /// Cleaning up fails.
    pub is_untidy: AtomicBool,
}

/// Counts the teardowns that run at the same time.
#[derive(Default)]
pub struct Teardowns {
    /// While this is set they do not end.
    pub are_held: AtomicBool,
    pub release: Notify,
    pub running: AtomicUsize,
    pub most: AtomicUsize,
}

impl TestRuntime {
    /// One where everything works, with an image of macOS.
    pub fn new(id: RuntimeId, forges: BTreeMap<String, Arc<TestForge>>) -> Self {
        Self {
            fake: Arc::new(FakeRuntime::new(id)),
            forges,
            registers: AtomicBool::new(true),
            panics: Mutex::default(),
            teardowns: Teardowns::default(),
            modes: Mutex::default(),
            keeps_streams: AtomicBool::new(true),
            delivered: AtomicUsize::new(0),
            streams: Mutex::default(),
            has_outside_runners: AtomicBool::new(false),
            without_image: Mutex::new(Some(BTreeSet::new())),
            guest: Mutex::new(Some(HostOs::MacOs)),
            linux_images: Mutex::default(),
            versions: Mutex::default(),
            present: Mutex::default(),
            crowd: AtomicUsize::new(0),
            leftovers: AtomicUsize::new(0),
            is_untidy: AtomicBool::new(false),
        }
    }

    fn may_panic(&self, operation: RuntimeOperation) {
        let mut panics = self.panics.lock().unwrap_or_else(PoisonError::into_inner);
        if *panics == Some(operation) {
            *panics = None;
            panic!("the runtime panics");
        }
    }

    /// Reads `register <instance> x<count> at https://<account>.example.com with <token>`.
    fn bring_online(&self, script: &str) {
        let words: Vec<_> = script.split(' ').collect();
        let (id, count) = (words[1], words[2].trim_start_matches('x').parse::<usize>().unwrap());
        let account = words[4].trim_start_matches("https://").trim_end_matches(".example.com");
        for index in 1..=count {
            let name = if count == 1 {
                id.to_owned()
            } else {
                format!("{id}-r{index}")
            };
            self.forges[account].set_runner(&name, true, false);
        }
    }
}

#[async_trait]
impl Runtime for TestRuntime {
    fn id(&self) -> RuntimeId {
        self.fake.id()
    }

    async fn health(&self) -> RuntimeHealth {
        self.fake.health().await
    }

    async fn provision(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.may_panic(RuntimeOperation::Provision);
        self.fake.provision(id, route, cancel).await?;
        let mut present = self.present.lock().unwrap();
        present.insert(id.clone());
        self.crowd.fetch_max(present.len(), Ordering::SeqCst);
        Ok(())
    }

    async fn await_ready(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError> {
        self.fake.await_ready(id, timeout, cancel).await
    }

    async fn exec_registration(
        &self,
        id: &InstanceId,
        ip: Option<&str>,
        script: Secret<String>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let text = script.expose().clone();
        let result = self.fake.exec_registration(id, ip, script, timeout, cancel).await?;
        if result.succeeded() && text.starts_with("register ") && self.registers.load(Ordering::SeqCst) {
            self.bring_online(&text);
        }
        Ok(result)
    }

    /// Runs `remove runner <number>`.
    async fn remove_runner(
        &self,
        id: &InstanceId,
        ip: Option<&str>,
        number: usize,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let script = Secret::new(format!("{REMOVES}{number}"));
        self.fake.exec_registration(id, ip, script, timeout, cancel).await
    }

    async fn stream_exec(
        &self,
        id: &InstanceId,
        ip: Option<&str>,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
        out: &dyn OutputSink,
    ) -> Result<(), RuntimeError> {
        self.streams.lock().unwrap().push(Instant::now());
        self.fake.stream_exec(id, ip, script, timeout, cancel, out).await?;
        self.delivered.fetch_add(1, Ordering::SeqCst);
        if self.keeps_streams.load(Ordering::SeqCst) {
            cancel.cancelled().await;
            return Err(RuntimeError::Cancelled);
        }
        Ok(())
    }

    async fn usage(&self, cancel: &CancellationToken) -> Result<BTreeMap<InstanceId, ResourceUsage>, RuntimeError> {
        self.may_panic(RuntimeOperation::Usage);
        self.fake.usage(cancel).await
    }

    async fn existing_instance_ids(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        self.may_panic(RuntimeOperation::List);
        self.fake.existing_instance_ids().await
    }

    async fn pools_without_image(&self) -> Result<BTreeSet<String>, RuntimeError> {
        let pools = self.without_image.lock().unwrap().clone();
        pools.ok_or_else(|| FakeError::new("no list").into())
    }

    async fn vm_images_missing(&self, images: &[String]) -> Result<BTreeSet<String>, RuntimeError> {
        let mut missing = self.pools_without_image().await?;
        missing.retain(|image| images.contains(image));
        Ok(missing)
    }

    async fn vm_image_version(&self, image: &str) -> Option<String> {
        self.versions.lock().unwrap().get(image).cloned()
    }

    async fn guest_os(&self, image: &str) -> Option<HostOs> {
        let is_linux = self.linux_images.lock().unwrap().contains(image);
        if is_linux {
            return Some(HostOs::Linux);
        }
        *self.guest.lock().unwrap()
    }

    async fn sweep_leftovers(&self, _: Duration, _: Timestamp) -> Result<(), RuntimeError> {
        self.leftovers.fetch_add(1, Ordering::SeqCst);
        if self.is_untidy.load(Ordering::SeqCst) {
            return Err(FakeError::new("a busy network").into());
        }
        Ok(())
    }

    fn keeps_runner_outside(&self, id: &InstanceId) -> bool {
        self.has_outside_runners.load(Ordering::SeqCst) || self.fake.keeps_runner_outside(id)
    }

    async fn state(&self, id: &InstanceId) -> Result<InstanceState, RuntimeError> {
        self.fake.state(id).await
    }

    async fn states(&self, ids: &[InstanceId]) -> Result<BTreeMap<InstanceId, InstanceState>, RuntimeError> {
        self.fake.states(ids).await
    }

    async fn registration_script(&self, request: RegistrationRequest<'_>) -> Result<Secret<String>, RuntimeError> {
        self.modes.lock().unwrap().push(request.route.isolation.mode);
        self.fake.registration_script(request).await
    }

    async fn teardown(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        self.may_panic(RuntimeOperation::Teardown);
        let running = self.teardowns.running.fetch_add(1, Ordering::SeqCst) + 1;
        self.teardowns.most.fetch_max(running, Ordering::SeqCst);
        if self.teardowns.are_held.load(Ordering::SeqCst) {
            self.teardowns.release.notified().await;
        }
        let result = self.fake.teardown(id).await;
        if result.is_ok() {
            self.present.lock().unwrap().remove(id);
        }
        self.teardowns.running.fetch_sub(1, Ordering::SeqCst);
        result
    }
}
