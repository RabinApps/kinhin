//! Toolchains on top of an image that is there: a clone of it boots, gets them, and takes its place. `updateTartImage` of
//! `ToolchainAdd+Host.swift` and `ImagePreparer.addToolchains`.

use std::time::Duration;

use kinhin_domain::{InstanceId, RuntimeError, ShellResult, ToolchainsConfig};
use kinhin_runtimes::{Error, MAC_OS_VM_LIMIT, OwnerExecError, TartImage};
use tokio_util::sync::CancellationToken;

use super::bake::{Bake, Rest};
use super::{TartBake, TartImages};
use crate::ImageError;
use crate::docker::entries;

impl TartImages {
    /// Installs `toolchains` on top of the image that `order` makes, without making it again. Until it is finished, the name
    /// stands for the image from before, and it still does when anything fails or `cancel` is cancelled. No scratch VM stays,
    /// and nobody else makes images meanwhile.
    ///
    /// # Errors
    /// [`ImageError::NotBuilt`] and [`ImageError::NoFreeVm`], and when a step fails.
    pub async fn add(
        &self,
        order: &TartBake,
        toolchains: &ToolchainsConfig,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        order.check_name()?;
        let order = TartBake {
            toolchains: Some(toolchains.clone()),
            ..order.clone()
        };
        let work = self.tart.image_work()?;
        work.sweep().await?;
        self.check_room(&order.target, cancel).await?;
        let bake = Bake {
            images: self,
            work: &work,
            order: &order,
            source: &order.target,
            rest: Rest::Nothing,
            scratch: self.scratch()?,
        };
        bake.run(cancel).await?;
        let added = entries(toolchains);
        self.bench.baked.added(&order.target, &order.target, added).await;
        Ok(())
    }

    /// Finds out now that the scratch VM could not start, or not become the image.
    async fn check_room(&self, target: &str, cancel: &CancellationToken) -> Result<(), ImageError> {
        let vms = self.tart.images(cancel).await?;
        let image = vms.iter().find(|vm| vm.name == target);
        let image = image.ok_or_else(|| ImageError::NotBuilt(target.to_owned()))?;
        if image.is_running {
            return Err(RuntimeError::from(Error::ImageRuns(target.to_owned())).into());
        }
        if self.tart.is_macos(target).await && self.running_macs(&vms).await >= MAC_OS_VM_LIMIT {
            return Err(ImageError::NoFreeVm);
        }
        Ok(())
    }

    /// How many VMs with macOS run. Those with Linux do not count for Apple. Swift counts them too.
    async fn running_macs(&self, vms: &[TartImage]) -> usize {
        let mut count = 0;
        for vm in vms.iter().filter(|vm| vm.is_running) {
            count += usize::from(self.tart.is_macos(&vm.name).await);
        }
        count
    }

    /// Runs `script` in a VM with runners. See [`TartRuntime::exec_as_owner`](kinhin_runtimes::TartRuntime::exec_as_owner).
    ///
    /// # Errors
    /// When the script did not run.
    pub async fn exec_as_owner(
        &self,
        id: &InstanceId,
        ip: Option<&str>,
        is_shared: bool,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, OwnerExecError> {
        self.tart
            .exec_as_owner(id, ip, is_shared, script, timeout, cancel)
            .await
    }
}
