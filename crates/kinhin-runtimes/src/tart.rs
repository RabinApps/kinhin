//! macOS and Linux VMs in Tart, on a Mac with Apple silicon. Ported from `TartRuntime.swift`, `Tart.swift` and their
//! siblings.
//!
//! An instance is a clone of an image. `tart run` carries it, in a process that outlives kinhin, so a job goes on while
//! kinhin restarts. Scripts run over SSH, after the VM got a host key of its own over Tart's guest agent, which no other
//! VM can reach.
//!
//! Several strict runners share a macOS VM only, where scripts of `kinhin-bootstrap` part them. In a Linux one those
//! scripts fail.
//!
//! The runner of some instances stays outside the VM; see [`OutsideRunning`](crate::OutsideRunning).
//!
//! [`TartRuntime::image_work`] has what `kinhin-images` makes an image with.

mod cache;
mod gate;
mod guest_key;
mod health;
mod image;
mod launch;
mod list;
mod network;
mod outside;
mod owner;
mod phases;
mod pins;
mod provision;
mod prune;
mod ssh;
mod start;
mod usage;

pub(crate) use cache::JOBS;
pub use gate::SwapGate;
pub use health::TART_INSTALL_COMMAND;
pub use image::{ImageWork, TartImage, VmSource};
pub use launch::{Launch, Launched, Launcher, Outcome, SystemLauncher};
pub use network::NetworkOverlap;
pub use owner::OwnerExecError;

use std::collections::{BTreeMap, BTreeSet};
use std::path::PathBuf;
use std::sync::{Arc, Mutex, PoisonError};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_bootstrap::toolchains::vm_cache_prefix;
use kinhin_bootstrap::vm::{LOGIN_PATH, remove_runner_script, shared_guest_script, strict_guest_script};
use kinhin_core::executable::find;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{
    CacheAccess, HostOs, InstanceId, InstanceNaming, InstanceSize, InstanceState, IsolationMode, OutputSink,
    RegistrationGuest, RegistrationRequest, RepoRoute, ResourceUsage, Runtime, RuntimeError, RuntimeHealth, RuntimeId,
    Secret, ShellResult,
};
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use crate::outside::{Outside, outside_registration};
use crate::tool::{Tool, says};
use crate::{Error, Host, Services};
use launch::Runs;
use list::{ListCache, Vm};
use pins::Pins;

/// The variable that moves Tart's folder.
const TART_HOME: &str = "TART_HOME";

/// What the VMs are, and where Tart is.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TartSettings {
    /// The `tart` command, when it is not to be looked for (`tart_path`).
    pub binary: Option<PathBuf>,
    /// Every VM reaches the internet only (`tart_softnet`). A strict one always does.
    pub softnet: bool,
    /// The CPUs of each VM.
    pub cpus: u32,
    /// The memory of each VM, in GB.
    pub memory_gb: u32,
    /// The least size of the disk of each VM, in GB. Without it, it is that of the image.
    pub disk_gb: Option<u32>,
    /// How long a VM may take until it answers over SSH.
    pub boot_timeout: Duration,
    /// Where kinhin keeps its state.
    pub state: PathBuf,
    /// Where Tart keeps its VMs, when that is not the usual place (`tart_home`).
    pub tart_home: Option<PathBuf>,
    /// Where the downloads of toolchains are kept, when that is not beside `state` (`toolchain_cache_path`).
    pub toolchain_cache: Option<PathBuf>,
}

impl TartSettings {
    /// The defaults: 4 CPUs, 8 GB, the disk of the image, on the network of the Mac.
    #[must_use]
    pub fn new(state: PathBuf) -> Self {
        Self {
            binary: None,
            softnet: false,
            cpus: 4,
            memory_gb: 8,
            disk_gb: None,
            boot_timeout: Duration::from_mins(5),
            toolchain_cache: None,
            state,
            tart_home: None,
        }
    }

    /// The folder with the downloads of toolchains. The copies that the VMs have of it are beside it.
    #[must_use]
    pub fn cache_root(&self) -> PathBuf {
        let own = self.toolchain_cache.clone();
        own.unwrap_or_else(|| self.state.with_file_name("toolchain-cache"))
    }
}

/// What the runtime needs from the rest of the process.
#[derive(Clone)]
pub struct TartServices {
    /// What every runtime needs.
    pub common: Services,
    /// Starts the VMs.
    pub launcher: Arc<dyn Launcher>,
}

/// The Tart runtime.
pub struct TartRuntime {
    settings: TartSettings,
    naming: InstanceNaming,
    host: Host,
    services: Services,
    pins: Pins,
    list: ListCache,
    runs: Runs,
    swaps: SwapGate,
    /// The CPU time each VM had used when it was last measured, in seconds. Held only to compare and replace it.
    cpu: Mutex<BTreeMap<InstanceId, (f64, Instant)>>,
    /// The VMs with another size than the configured one.
    sizes: Mutex<BTreeMap<InstanceId, InstanceSize>>,
    /// The runners that stay outside the VMs, where there can be some.
    outside: Outside,
}

impl TartRuntime {
    /// A runtime whose instances `naming` tells from other VMs.
    #[must_use]
    pub fn new(settings: TartSettings, naming: InstanceNaming, host: Host, services: TartServices) -> Self {
        let TartServices { common, launcher } = services;
        Self {
            pins: Pins::new(Arc::clone(&host.files), settings.state.clone()),
            list: ListCache::default(),
            runs: Runs::new(launcher, settings.state.join("tart-runs")),
            swaps: SwapGate::default(),
            cpu: Mutex::new(BTreeMap::new()),
            sizes: Mutex::new(BTreeMap::new()),
            outside: Outside::none(),
            services: common,
            settings,
            naming,
            host,
        }
    }

    /// The same, which shares `swaps` with the runtimes that make images in this process.
    #[must_use]
    pub fn with_swaps(self, swaps: SwapGate) -> Self {
        Self { swaps, ..self }
    }

    /// Where the `tart` command is, if it is installed. Looked up at every use, so one installed later is found.
    #[must_use]
    pub fn binary(&self) -> Option<PathBuf> {
        self.find("tart", self.settings.binary.as_ref())
    }

    /// Where Softnet is, which keeps VMs off the network of the Mac, if it is installed.
    #[must_use]
    pub fn softnet(&self) -> Option<PathBuf> {
        self.find("softnet", None)
    }

    /// Those of `images` that are not on this machine. One in a registry, with a `/` in its name, may be missing here too.
    ///
    /// # Errors
    /// When Tart does not say which there are.
    pub async fn missing_images<'a>(&self, images: &[&'a str]) -> Result<Vec<&'a str>, RuntimeError> {
        let missing_in = |vms: &[Vm]| -> Vec<&'a str> {
            let is_missing = |image: &&&str| !vms.iter().any(|vm| vm.name == **image);
            images.iter().filter(is_missing).copied().collect()
        };
        let cancel = CancellationToken::new();
        let missing = missing_in(&self.vms(&cancel).await?);
        if missing.is_empty() {
            return Ok(missing);
        }
        // The list can be from the moment in which one of them was being replaced.
        for image in missing {
            self.swaps.opened(image).await;
        }
        Ok(missing_in(&self.vms_now(&cancel).await?))
    }

    /// Whether the VM or image `name` runs macOS, of which a Mac runs two at most. One that cannot be read counts as one
    /// that does.
    pub async fn is_macos(&self, name: &str) -> bool {
        self.guest_os(name).await != Some(HostOs::Linux)
    }

    /// Where Tart keeps its VMs.
    fn home(&self) -> PathBuf {
        let home = self.settings.tart_home.clone();
        home.unwrap_or_else(|| self.host.home.join(".tart"))
    }

    fn find(&self, name: &str, configured: Option<&PathBuf>) -> Option<PathBuf> {
        let configured = configured.map(PathBuf::as_path);
        find(&*self.host.files, name, configured, self.host.path.as_deref(), &[])
    }

    fn tool(&self) -> Result<Tool, RuntimeError> {
        if self.host.os != HostOs::MacOs {
            return Err(Error::TartNeedsMac.into());
        }
        let missing = Error::NotInstalled {
            title: "Tart",
            binary: "tart",
        };
        let program = self.binary().ok_or(missing)?;
        let tool = Tool::new(program, self.services.clone());
        Ok(match &self.settings.tart_home {
            Some(home) => tool.with_variable(TART_HOME, home.to_string_lossy().into_owned()),
            None => tool,
        })
    }

    /// Runs `tart` with `arguments`, which has to succeed.
    async fn tart<const N: usize>(
        &self,
        arguments: [&str; N],
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let tool = self.tool()?;
        let result = tool.run(&tool.command(arguments, timeout), cancel).await?;
        // The rest of the arguments can be a script.
        let what: Vec<_> = arguments.iter().take(3).copied().collect();
        tool.require(result, format!("tart {}", what.join(" ")))
    }

    /// The same for what changes the VMs: an older listing is not used any more, also when it failed.
    async fn change<const N: usize>(
        &self,
        arguments: [&str; N],
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let result = self.tart(arguments, timeout, cancel).await;
        self.list.invalidate();
        result
    }

    /// Every VM and image of Tart, as it was a moment ago at most.
    async fn vms(&self, cancel: &CancellationToken) -> Result<Arc<[Vm]>, RuntimeError> {
        if self.runs.note_ended(&*self.host.files, &self.services) {
            self.list.invalidate();
        }
        self.list.get(|| self.read_list(cancel)).await
    }

    /// The same as it is now.
    async fn vms_now(&self, cancel: &CancellationToken) -> Result<Arc<[Vm]>, RuntimeError> {
        self.list.invalidate();
        self.vms(cancel).await
    }

    /// Stops the VM, which has as long as Tart gives it or as `patience` says, and removes it. One that is not there is
    /// fine.
    async fn remove(&self, id: &InstanceId, patience: &[&str]) -> Result<(), RuntimeError> {
        let tool = self.tool()?;
        let cancel = CancellationToken::new();
        let stop = ["stop", id.as_str()].into_iter().chain(patience.iter().copied());
        let stopped = tool.run(&tool.command(stop, COMMAND), &cancel).await;
        self.list.invalidate();
        match stopped {
            Ok(result) if result.succeeded() || says(&result, &["not running"]) => {}
            Ok(result) if says(&result, GONE) => return Ok(()),
            // Removing it mostly works all the same.
            Ok(result) => self.note_not_stopped(id, &tool.excerpt(&result)),
            Err(error) => self.note_not_stopped(id, &error.to_string()),
        }
        let deleted = tool.run(&tool.command(["delete", id.as_str()], COMMAND), &cancel).await;
        self.list.invalidate();
        let deleted = deleted?;
        if !says(&deleted, GONE) {
            tool.require(deleted, format!("tart delete {id}"))?;
        }
        Ok(())
    }

    /// [`remove`](Self::remove), and what is left of the VM on this Mac. The pin of its host key goes last: until the VM is
    /// gone, a log that is still followed must not connect without it.
    async fn remove_vm(&self, id: &InstanceId, patience: &[&str]) -> Result<(), RuntimeError> {
        self.remove(id, patience).await?;
        let copy = self.drop_cache_copy(id).await;
        let leftovers = [
            ("its copy of the toolchain cache", copy),
            ("the pinned SSH host key", self.pins.forget(id)),
            ("the log of its start", self.runs.forget(&*self.host.files, id)),
        ];
        for (what, removed) in leftovers {
            if let Err(error) = removed {
                let text = format!("removing {what} failed: {error}");
                self.services.log.warn(id.as_str(), &text);
            }
        }
        Ok(())
    }

    fn note_not_stopped(&self, id: &InstanceId, why: &str) {
        let text = format!("stopping VM failed: {why}");
        self.services.log.warn(id.as_str(), &text);
    }
}

/// The most bytes of the description of a VM. Its hardware model takes a few hundred.
const MAX_DESCRIPTION: u64 = 64 * 1024;
/// How Tart says that there is no such VM.
const GONE: &[&str] = &["does not exist", "not found", "no such"];
/// How long a command may take that changes something small.
const COMMAND: Duration = Duration::from_mins(2);
/// How long a command may take that only asks.
const SHORT: Duration = Duration::from_secs(30);

fn state_of(vms: &[Vm], id: &InstanceId) -> InstanceState {
    match vms.iter().find(|vm| vm.name == id.as_str()) {
        None => InstanceState::Gone,
        Some(vm) if vm.is_running() => InstanceState::Running,
        Some(_) => InstanceState::Stopped,
    }
}

#[async_trait]
impl Runtime for TartRuntime {
    fn id(&self) -> RuntimeId {
        RuntimeId::Tart
    }

    async fn health(&self) -> RuntimeHealth {
        self.check_health().await
    }

    async fn provision(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.provision_vm(id, route, cancel).await
    }

    async fn await_ready(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError> {
        // Its VM comes with its first step.
        if self.outside.of(id).is_some() {
            return Ok(None);
        }
        let address = self.await_pinned(id, timeout, cancel).await?;
        Ok(Some(address.to_string()))
    }

    fn require_verified_connections(&self, id: &InstanceId) {
        self.pins.require(id);
    }

    async fn exec_registration(
        &self,
        id: &InstanceId,
        ip: Option<&str>,
        script: Secret<String>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        match self.outside.of(id) {
            Some(outside) => outside.exec(&script, cancel).await,
            None => self.exec(id, ip, script.expose(), timeout, cancel).await,
        }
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
        if self.outside.of(id).is_some() {
            return Err(RuntimeError::StreamUnsupported);
        }
        self.stream(id, ip, script, timeout, cancel, out).await
    }

    fn keeps_runner_outside(&self, id: &InstanceId) -> bool {
        self.outside.of(id).is_some()
    }

    async fn remove_runner(
        &self,
        id: &InstanceId,
        ip: Option<&str>,
        number: usize,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        self.exec(id, ip, &remove_runner_script(number), timeout, cancel).await
    }

    async fn existing_instance_ids(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        let vms = self.vms(&CancellationToken::new()).await?;
        let ours = vms
            .iter()
            .filter_map(|vm| self.naming.existing_instance_id(&vm.name).ok());
        self.outside.and(ours.collect()).await
    }

    async fn state(&self, id: &InstanceId) -> Result<InstanceState, RuntimeError> {
        if let Some(outside) = self.outside.of(id) {
            return Ok(outside.state().await);
        }
        let vms = self.vms(&CancellationToken::new()).await?;
        Ok(state_of(&vms, id))
    }

    async fn states(&self, ids: &[InstanceId]) -> Result<BTreeMap<InstanceId, InstanceState>, RuntimeError> {
        let vms = self.vms(&CancellationToken::new()).await?;
        let mut states = BTreeMap::new();
        for id in ids {
            let state = match self.outside.of(id) {
                Some(outside) => outside.state().await,
                None => state_of(&vms, id),
            };
            states.insert(id.clone(), state);
        }
        Ok(states)
    }

    fn know_sizes(&self, sizes: BTreeMap<InstanceId, InstanceSize>) {
        *self.sizes.lock().unwrap_or_else(PoisonError::into_inner) = sizes;
    }

    async fn usage(&self, cancel: &CancellationToken) -> Result<BTreeMap<InstanceId, ResourceUsage>, RuntimeError> {
        self.measure(cancel).await
    }

    async fn registration_script(&self, request: RegistrationRequest<'_>) -> Result<Secret<String>, RuntimeError> {
        let (id, route) = (request.instance, request.route);
        if route.outside_runner {
            return outside_registration(&request);
        }
        let is_shared = request.runner_count > 1;
        let is_parted = is_shared && route.isolation.mode == IsolationMode::Strict;
        if is_parted && route.runner_user_sudo {
            return Err(Error::SharedVm(id.clone()).into());
        }
        let script = kinhin_bootstrap::registration_script(&request, RegistrationGuest::TartVm)?;
        let mut guard = String::new();
        if is_shared {
            guard += &shared_guest_script();
        }
        // Before any runner starts: it ends the script unless the runners are apart.
        if is_parted {
            guard += &strict_guest_script(request.runner_count);
        }
        // The guest looks for the share itself, as a VM can start without one.
        let cache = route
            .toolchains
            .as_ref()
            .filter(|_| route.cache_access() != CacheAccess::Off);
        let cache = cache.map(vm_cache_prefix).unwrap_or_default();
        Ok(Secret::new(format!("{LOGIN_PATH}{guard}{cache}{}", script.expose())))
    }

    async fn guest_os(&self, image: &str) -> Option<HostOs> {
        let cancel = CancellationToken::new();
        let answer = self.tart(["get", image, "--format", "json"], SHORT, &cancel).await;
        match list::system(&answer.ok()?.stdout)?.as_str() {
            "linux" => Some(HostOs::Linux),
            "darwin" => Some(HostOs::MacOs),
            _ => None,
        }
    }

    /// Tart gets one from a registry by itself.
    async fn vm_images_missing(&self, images: &[String]) -> Result<BTreeSet<String>, RuntimeError> {
        let local = images.iter().map(String::as_str).filter(|image| !image.contains('/'));
        let local: Vec<_> = local.collect();
        if local.is_empty() {
            return Ok(BTreeSet::new());
        }
        let missing = self.missing_images(&local).await?;
        Ok(missing.into_iter().map(str::to_owned).collect())
    }

    /// The description of the VM. Tart gives each clone a hardware address of its own while the one it came from has it, and
    /// a new image is a clone that is made beside the old one.
    async fn vm_image_version(&self, image: &str) -> Option<String> {
        let file = self.home().join("vms").join(image).join("config.json");
        let text = read_bounded(&*self.host.files, &file, MAX_DESCRIPTION).ok()?;
        String::from_utf8(text).ok()
    }

    async fn teardown(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        match self.outside.of(id) {
            Some(outside) => outside.teardown(self.remove_vm(id, &[])).await,
            None => self.remove_vm(id, &[]).await,
        }
    }
}
