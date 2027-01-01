//! Making a VM: a clone of its image that gets its size and its network, and starts.

use std::env::{join_paths, split_paths};
use std::ffi::OsString;
use std::net::Ipv4Addr;
use std::path::Path;
use std::time::Duration;

use kinhin_core::storage::{StoragePlace, require_storage};
use kinhin_domain::{InstanceId, InstanceSize, IsolationMode, RepoRoute, RuntimeError};
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use super::cache::share_arguments;
use super::launch::Order;
use super::list::Vm;
use super::network::Network;
use super::{COMMAND, SHORT, TartRuntime};
use crate::Error;

/// How long a clone may take. One of an image in a registry gets it from there first.
pub(super) const CLONE: Duration = Duration::from_mins(5);
/// What a VM of Tart is connected to otherwise, also without a window: the clipboard of the Mac, its microphone and its
/// speakers. A job could read what the user copies, change it, or listen.
const NO_DEVICES: [&str; 2] = ["--no-clipboard", "--no-audio"];
pub(super) const POLL: Duration = Duration::from_millis(500);

impl TartRuntime {
    /// Makes and starts the VM of `id`. One that exists and is stopped gets its size again and starts (recovery).
    pub(super) async fn provision_vm(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        if route.outside_runner {
            return self.provision_outside(id, route, cancel).await;
        }
        if route.isolation.mode == IsolationMode::Strict {
            self.pins.require(id);
        }
        self.swaps.pass(&route.image, cancel).await?;
        // Before a clone is made for nothing.
        let (tart, network) = (self.tool()?, self.network(&route.isolation)?);
        let (vms, log) = (self.vms(cancel).await?, &self.services.log);
        if let Some(vm) = vms.iter().find(|vm| vm.name == id.as_str()) {
            log.info(id.as_str(), "VM already exists; reusing (recovery)");
            if vm.is_running() {
                return Ok(());
            }
        } else {
            self.clone_from(&route.image, id, &vms, cancel).await?;
        }
        let size = route.size_or(self.settings.cpus, self.settings.memory_gb);
        self.resize(id, size, cancel).await?;
        let share = self.cache_share(id, route, cancel).await;
        let shares: Vec<_> = share.iter().flat_map(|share| share_arguments(share)).collect();
        self.boot(tart.program(), id, &network, &shares, cancel).await
    }

    /// Makes the VM of `id` from `image`, and does not start it. `vms` are those there were a moment ago.
    pub(super) async fn clone_from(
        &self,
        image: &str,
        id: &InstanceId,
        vms: &[Vm],
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        // Tart would look for it in a registry, and its error then speaks of that.
        let is_local = !image.contains('/');
        let has_image = |vms: &[Vm]| vms.iter().any(|vm| vm.name == image);
        // The list can be from the moment in which the image was being replaced.
        if is_local && !has_image(vms) && !has_image(&self.vms_now(cancel).await?) {
            return Err(Error::NoTartImage(image.to_owned()).into());
        }
        self.require_home()?;
        self.services.log.info(id.as_str(), &format!("cloning from {image}"));
        self.change(["clone", image, id.as_str()], CLONE, cancel)
            .await
            .map(drop)
    }

    /// Tart makes its folder where there is none. On a disk that is away that would fill the start disk.
    pub(super) fn require_home(&self) -> Result<(), RuntimeError> {
        let Some(home) = &self.settings.tart_home else {
            return Ok(());
        };
        let checked = require_storage(&*self.host.files, StoragePlace::TartHome, home);
        Ok(checked.map_err(Error::Storage)?)
    }

    /// The configured size.
    pub(super) fn size(&self) -> InstanceSize {
        InstanceSize {
            cpus: self.settings.cpus,
            memory_gb: self.settings.memory_gb,
        }
    }

    /// Gives the VM of `id` the CPUs and memory of `size`, and the disk of the config.
    pub(super) async fn resize(
        &self,
        id: &InstanceId,
        size: InstanceSize,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let cpus = size.cpus.to_string();
        let memory = (u64::from(size.memory_gb) * 1024).to_string();
        let size = ["set", id.as_str(), "--cpu", &cpus, "--memory", &memory];
        self.change(size, COMMAND, cancel).await?;
        let Some(wanted) = self.settings.disk_gb else {
            return Ok(());
        };
        let vms = self.vms(cancel).await?;
        let current = vms.iter().find(|vm| vm.name == id.as_str()).and_then(Vm::disk);
        // Tart cannot make a disk smaller.
        if current.is_some_and(|current| current < i64::from(wanted)) {
            let size = ["set", id.as_str(), "--disk-size", &wanted.to_string()];
            self.change(size, COMMAND, cancel).await?;
        }
        Ok(())
    }

    /// Starts the VM, with the arguments `shares` for the folders of this Mac that it gets.
    pub(super) async fn boot(
        &self,
        program: &Path,
        id: &InstanceId,
        network: &Network,
        shares: &[String],
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let mut arguments = vec!["run".to_owned(), "--no-graphics".to_owned()];
        arguments.extend(self.device_refusals(network, cancel).await?.map(str::to_owned));
        arguments.extend(network.arguments());
        arguments.extend_from_slice(shares);
        arguments.push(id.as_str().to_owned());
        let order = Order {
            program: program.to_path_buf(),
            arguments,
            path: self.run_path(),
            home: self.settings.tart_home.clone(),
            has_softnet: network.has_softnet(),
        };
        let started = self.runs.start(&*self.host.files, id, &order, &self.services, cancel);
        let started = started.await;
        self.list.invalidate();
        started
    }

    /// The options that keep a VM off the clipboard and the sound of the Mac. A Tart from before May 2024 does not start
    /// a VM with them, so there it starts without. Never a sealed one: that needs a newer Tart anyway.
    pub(super) async fn device_refusals(
        &self,
        network: &Network,
        cancel: &CancellationToken,
    ) -> Result<impl Iterator<Item = &'static str>, RuntimeError> {
        let help = if network.is_sealed() {
            None
        } else {
            match self.tart(["run", "--help"], SHORT, cancel).await {
                Ok(help) => Some(help.stdout),
                Err(RuntimeError::Cancelled) => return Err(RuntimeError::Cancelled),
                Err(error) => {
                    let text = format!("could not ask tart for its options: {error}");
                    self.services.log.warn("tart", &text);
                    None
                }
            }
        };
        let is_known = move |option: &&str| help.as_ref().is_none_or(|help| help.contains(*option));
        if !NO_DEVICES.iter().all(&is_known) {
            let text = "this tart is too old to keep VMs off this Mac's clipboard and microphone: upgrade it (brew \
                        upgrade openai/tools/tart)";
            self.services.log.warn("tart", text);
        }
        Ok(NO_DEVICES.into_iter().filter(is_known))
    }

    /// The `PATH` of `tart run`, where Tart looks for Softnet. The one that was found here comes first: an app has a short
    /// `PATH`, and a folder early on a long one can be open to jobs.
    fn run_path(&self) -> OsString {
        let path = self.host.path.clone().unwrap_or_default();
        let softnet = self.softnet();
        let first = softnet.as_deref().and_then(Path::parent).map(Path::to_path_buf);
        let all = first.into_iter().chain(split_paths(&path));
        // It fails for a folder with a `:` in its name, which cannot be on a `PATH`.
        join_paths(all).unwrap_or(path)
    }

    /// Waits until the VM has an address and a host key of its own that is pinned, unless it ends first.
    pub(super) async fn await_pinned(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<Ipv4Addr, RuntimeError> {
        let stop = cancel.child_token();
        let ready = async {
            let address = self.await_address(id, timeout, &stop).await?;
            // Before any SSH: the registration, which holds a credential, only goes to the VM that was started here.
            self.pin_host_key(id, timeout, &stop).await?;
            Ok(address)
        };
        self.unless_it_ends(id, &stop, ready).await
    }

    /// Waits until the VM has an address.
    pub(super) async fn await_address(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<Ipv4Addr, RuntimeError> {
        let tool = self.tool()?;
        let until = Instant::now() + timeout;
        while Instant::now() < until {
            // It waits for up to five seconds itself.
            let ask = tool.command(["ip", "--wait", "5", id.as_str()], SHORT);
            let answer = tool.run(&ask, cancel).await?;
            let address = answer.stdout.trim().parse().ok().filter(|_| answer.succeeded());
            if let Some(address) = address {
                return Ok(address);
            }
            pause(POLL, cancel).await?;
        }
        Err(Error::NoAddress(id.clone()).into())
    }
}

/// Waits for `time`, or until `cancel` is cancelled.
pub(super) async fn pause(time: Duration, cancel: &CancellationToken) -> Result<(), RuntimeError> {
    tokio::select! {
        () = cancel.cancelled() => Err(RuntimeError::Cancelled),
        () = sleep(time) => Ok(()),
    }
}
