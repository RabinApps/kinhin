//! What making an image takes from Tart: `ImagePreparer+ScratchVM.swift`, `TartController+GuestSetup.swift` and
//! `TartLinuxVMCreator.swift`. What goes into the image is decided in `kinhin-images`.
//!
//! An image is a VM that never runs. A new one is made in a scratch VM, which then takes its name. Tart cannot replace a VM
//! in one step. So the old image is renamed first, and gets its name back when the new one cannot take it. Swift deletes the
//! old one first, and has none when the clone after that fails.

use std::path::Path;
use std::time::{Duration, UNIX_EPOCH};

use kinhin_bootstrap::vm_image::HARDEN_SSH;
use kinhin_core::clock::Clock;
use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_domain::{InstanceId, InstanceNaming, IsolationPolicy, Runtime as _, RuntimeError};
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use super::cache::share_arguments;
use super::provision::{CLONE, pause};
use super::prune::LAST_PULL;
use super::{COMMAND, TartRuntime};
use crate::Error;
use crate::tool::{Tool, says};

/// What the name of an image ends with while the new one takes its place. It must not look like the name of an instance,
/// which others remove.
const PREVIOUS: &str = "-kinhin-previous";
const LOCK: &str = "tart-image.lock";
/// How long the image of a registry may take, which can have a hundred GB.
const PULL: Duration = Duration::from_hours(4);
/// How long a new scratch VM may take until it has an address.
const ADDRESS: Duration = Duration::from_mins(5);
/// How often the guest agent is asked to take the key, a second apart. It starts after the VM has its address.
const KEY_ATTEMPTS: u32 = 60;
const KEY_PAUSE: Duration = Duration::from_secs(1);
/// Someone installs a system by hand.
const INSTALLATION: Duration = Duration::from_hours(24);
/// A VM that ended sooner than this after its start has nothing on it yet.
const EMPTY: Duration = Duration::from_secs(30);

/// A VM or an image that Tart has.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TartImage {
    /// Its name. One that was pulled has that of its registry, with a `/`.
    pub name: String,
    /// Whether it runs, as only a VM does.
    pub is_running: bool,
    /// What it takes of the disk, in GB. Images that share their blocks each count in full.
    pub size_gb: Option<i64>,
}

/// What a new Linux VM is made from.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum VmSource<'a> {
    /// Another image, also one in a registry.
    Image(&'a str),
    /// The disk with the installer of a system, which someone installs in the window of the VM.
    Installer(&'a Path),
}

impl TartRuntime {
    /// Every image and VM, as it is now.
    ///
    /// # Errors
    /// When Tart does not say which there are.
    pub async fn images(&self, cancel: &CancellationToken) -> Result<Vec<TartImage>, RuntimeError> {
        let vms = self.vms_now(cancel).await?;
        let image = |vm: &super::Vm| TartImage {
            name: vm.name.clone(),
            is_running: vm.is_running(),
            size_gb: vm.size_gb,
        };
        Ok(vms.iter().map(image).collect())
    }

    /// Lets the caller make or remove images, for as long as it keeps the answer. Only one can, on the whole Mac.
    ///
    /// # Errors
    /// [`Error::ImageWorkHeld`], and when there is no Tart here.
    pub fn image_work(&self) -> Result<ImageWork<'_>, RuntimeError> {
        let tool = self.tool()?;
        self.require_home()?;
        let (files, state) = (&*self.host.files, &self.settings.state);
        create_private_directory(files, state).map_err(Error::ImageWorkLock)?;
        match FileLock::acquire(files, &state.join(LOCK), IfHeld::Fail) {
            Ok(lock) => Ok(ImageWork {
                tart: self,
                tool,
                _lock: lock,
            }),
            Err(error) if error.kind() == std::io::ErrorKind::WouldBlock => Err(Error::ImageWorkHeld.into()),
            Err(error) => Err(Error::ImageWorkLock(error.into()).into()),
        }
    }

    /// Makes the Linux VM `name`, from which an image can be made. With an installer this waits until its window is closed
    /// or the VM is shut down.
    ///
    /// # Errors
    /// [`Error::VmExists`], and when Tart fails. Then there is no such VM, but for one that ran for a while: there may be a
    /// system on it.
    pub async fn create_linux_vm(
        &self,
        name: &str,
        source: VmSource<'_>,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.require_home()?;
        let tool = self.tool()?;
        if self.vms_now(cancel).await?.iter().any(|vm| vm.name == name) {
            return Err(Error::VmExists(name.to_owned()).into());
        }
        let installer = match source {
            VmSource::Image(image) => return self.change(["clone", image, name], PULL, cancel).await.map(drop),
            VmSource::Installer(installer) => installer.display().to_string(),
        };
        // Whoever installs the system has to give it this key.
        self.guest_public_key(cancel).await?;
        self.change(["create", "--linux", name], COMMAND, cancel).await?;
        let begin = Instant::now();
        let result = self.install(&tool, name, &installer, cancel).await;
        if result.is_err() && begin.elapsed() < EMPTY {
            let deleted = self.change(["delete", name], COMMAND, &CancellationToken::new()).await;
            self.note("deleting the VM that did not start", deleted.map(drop));
        }
        result
    }

    /// Runs the VM with a window until it ends.
    async fn install(
        &self,
        tool: &Tool,
        name: &str,
        installer: &str,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let refusals = self.device_refusals(&super::network::Network::Shared, cancel).await?;
        let refusals: Vec<_> = refusals.collect();
        // Read only: the disk is a file of the user.
        let disk = format!("{installer}:ro");
        let arguments = ["run"].into_iter().chain(refusals).chain(["--disk", &disk, name]);
        let ended = tool.run(&tool.command(arguments, INSTALLATION), cancel).await;
        self.list.invalidate();
        tool.require(ended?, format!("tart run {name}")).map(drop)
    }

    /// Logs what failed and is not worth more than that.
    fn note(&self, what: &str, result: Result<(), RuntimeError>) {
        if let Err(error) = result {
            self.services.log.warn("image", &format!("{what} failed: {error}"));
        }
    }
}

/// The turn to make images, which ends when this is dropped.
pub struct ImageWork<'a> {
    tart: &'a TartRuntime,
    tool: Tool,
    _lock: FileLock,
}

impl ImageWork<'_> {
    /// Cleans up after a kinhin that was killed: an image that lost its name gets it back, and scratch VMs go. Nobody else has
    /// one now, because of the turn. What fails is logged.
    ///
    /// # Errors
    /// When Tart does not say which VMs there are.
    pub async fn sweep(&self) -> Result<(), RuntimeError> {
        let vms = self.tart.vms_now(&CancellationToken::new()).await?;
        let log = &self.tart.services.log;
        for previous in vms.iter().map(|vm| vm.name.as_str()) {
            let Some(image) = previous.strip_suffix(PREVIOUS) else {
                continue;
            };
            if vms.iter().any(|vm| vm.name == image) {
                self.tart.note("removing a replaced image", self.delete(previous).await);
            } else {
                log.warn(
                    "image",
                    &format!("replacing {image} was interrupted; restoring the one from before"),
                );
                self.tart.note("restoring an image", self.rename(previous, image).await);
            }
        }
        let scratch = InstanceNaming::bakes();
        for id in vms.iter().filter_map(|vm| scratch.instance_id(&vm.name).ok()) {
            log.info(
                "image",
                &format!("removing leftover scratch VM {id} (from a crashed or killed bake)"),
            );
            self.tart
                .note("removing a leftover scratch VM", self.tart.teardown(&id).await);
        }
        Ok(())
    }

    /// Gets `image` from its registry. One that is here and the same is not downloaded again.
    ///
    /// # Errors
    /// When Tart fails.
    pub async fn pull(&self, image: &str, clock: &dyn Clock, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        let pulled = self.tart.change(["pull", image], PULL, cancel).await;
        // Also after a failure: what came so far must not be pruned before the next try.
        let now = clock.wall().duration_since(UNIX_EPOCH).unwrap_or_default().as_secs();
        let marker = self.tart.settings.state.join(LAST_PULL);
        if let Err(error) = write_private_file(&*self.tart.host.files, now.to_string().as_bytes(), &marker) {
            let text = format!("noting the time of the pull failed: {error}");
            self.tart.services.log.warn("image", &text);
        }
        pulled.map(drop)
    }

    /// Makes and starts the scratch VM `id` from `source`, with the size and the network of the fleet's VMs. It writes
    /// into the toolchain cache of the image with the key `cache`, if there is one; without it, everything is downloaded.
    /// [`Runtime::teardown`](kinhin_domain::Runtime::teardown) removes it, also when this fails.
    ///
    /// # Errors
    /// When Tart fails.
    pub async fn start(
        &self,
        source: &str,
        id: &InstanceId,
        cache: Option<&str>,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let tart = self.tart;
        let network = tart.network(&IsolationPolicy::default())?;
        tart.change(["clone", source, id.as_str()], CLONE, cancel).await?;
        tart.resize(id, tart.size(), cancel).await?;
        let share = cache.map(|key| tart.cache_folder(key)).transpose();
        let share = share.unwrap_or_else(|error| {
            tart.note("sharing the toolchain cache", Err(error));
            None
        });
        let shares: Vec<_> = share.iter().flat_map(|share| share_arguments(share)).collect();
        tart.boot(self.tool.program(), id, &network, &shares, cancel).await
    }

    /// Waits for the scratch VM, lets the key of kinhin in and passwords out, and pins its host key. Returns its address, and
    /// why the key could not be installed: an image without Tart's guest agent may trust it already.
    ///
    /// # Errors
    /// When the VM ends or has no address, and when there is no key.
    pub async fn connect(
        &self,
        id: &InstanceId,
        cancel: &CancellationToken,
    ) -> Result<(String, Option<String>), RuntimeError> {
        let key = self.tart.guest_public_key(cancel).await?;
        let address = self.address(id, cancel).await?;
        let problem = self.install_key(id, &key, cancel).await?;
        // Nobody answers for the agent when it did not take the key in a minute.
        let window = if problem.is_none() { ADDRESS } else { Duration::ZERO };
        if problem.is_none() {
            self.harden(id, cancel).await?;
        }
        self.tart.pin_host_key(id, window, cancel).await?;
        Ok((address, problem))
    }

    /// Its address, unless `tart run` ends first, as when two VMs with macOS run already.
    async fn address(&self, id: &InstanceId, cancel: &CancellationToken) -> Result<String, RuntimeError> {
        let stop = cancel.child_token();
        let address = self.tart.await_address(id, ADDRESS, &stop);
        let address = self.tart.unless_it_ends(id, &stop, address).await;
        address.map(|address| address.to_string())
    }

    async fn install_key(
        &self,
        id: &InstanceId,
        key: &str,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError> {
        let log = &self.tart.services.log;
        let mut problem = None;
        for attempt in 1..=KEY_ATTEMPTS {
            match self.tart.trust_key(id, key, cancel).await {
                Ok(()) => return Ok(None),
                Err(RuntimeError::Cancelled) => return Err(RuntimeError::Cancelled),
                Err(error) => problem = Some(error.to_string()),
            }
            if attempt == 1 {
                log.info("image", "waiting for the guest agent, which installs the SSH key");
            }
            pause(KEY_PAUSE, cancel).await?;
        }
        let why = problem.as_deref().unwrap_or_default();
        log.warn("image", &format!("could not install the guest SSH key: {why}"));
        Ok(problem)
    }

    /// Before anything slow, since other VMs can reach this one and know its password. The first script of the image does it
    /// again over SSH and fails when it does not hold.
    async fn harden(&self, id: &InstanceId, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        let command = ["exec", id.as_str(), "bash", "-c", HARDEN_SSH];
        match self.tart.tart(command, COMMAND, cancel).await {
            Ok(_) => Ok(()),
            Err(RuntimeError::Cancelled) => Err(RuntimeError::Cancelled),
            Err(error) => {
                let text = format!(
                    "could not turn off SSH password login through the guest agent ({error}); trying again over SSH"
                );
                self.tart.services.log.warn("image", &text);
                Ok(())
            }
        }
    }

    /// Stops the scratch VM and makes it the image `name`. Once it has begun it goes on to its end, whoever gives up: the
    /// image is without a name in between. When it fails, the image from before is the one of that name.
    ///
    /// # Errors
    /// [`Error::ImageRuns`], and when Tart fails.
    pub async fn keep_as(&self, scratch: &InstanceId, name: &str) -> Result<(), RuntimeError> {
        self.stop(scratch).await?;
        let _closed = self.tart.swaps.close(name);
        let vms = self.tart.vms_now(&CancellationToken::new()).await?;
        let Some(before) = vms.iter().find(|vm| vm.name == name) else {
            return self.rename(scratch.as_str(), name).await;
        };
        if before.is_running() {
            return Err(Error::ImageRuns(name.to_owned()).into());
        }
        let previous = format!("{name}{PREVIOUS}");
        self.rename(name, &previous).await?;
        if let Err(error) = self.rename(scratch.as_str(), name).await {
            self.tart
                .note("restoring the image from before", self.rename(&previous, name).await);
            return Err(error);
        }
        self.tart
            .note("removing the image from before", self.delete(&previous).await);
        Ok(())
    }

    /// Removes the image `name`. One that is not there is fine.
    ///
    /// # Errors
    /// [`Error::ImageRuns`], and when Tart fails.
    pub async fn remove(&self, name: &str) -> Result<(), RuntimeError> {
        let vms = self.tart.vms_now(&CancellationToken::new()).await?;
        match vms.iter().find(|vm| vm.name == name) {
            None => Ok(()),
            Some(vm) if vm.is_running() => Err(Error::ImageRuns(name.to_owned()).into()),
            Some(_) => self.delete(name).await,
        }
    }

    async fn stop(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        let command = self.tool.command(["stop", id.as_str()], COMMAND);
        let stopped = self.tool.run(&command, &CancellationToken::new()).await?;
        if says(&stopped, &["not running"]) {
            return Ok(());
        }
        self.tool.require(stopped, format!("tart stop {id}")).map(drop)
    }

    async fn rename(&self, from: &str, to: &str) -> Result<(), RuntimeError> {
        let cancel = CancellationToken::new();
        self.tart.change(["rename", from, to], COMMAND, &cancel).await.map(drop)
    }

    async fn delete(&self, name: &str) -> Result<(), RuntimeError> {
        let cancel = CancellationToken::new();
        self.tart.change(["delete", name], COMMAND, &cancel).await.map(drop)
    }
}
