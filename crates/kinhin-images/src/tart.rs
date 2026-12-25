//! Making the images of Tart VMs. Ported from `ImagePreparer.swift`; what it takes from Tart itself is
//! [`ImageWork`](kinhin_runtimes::ImageWork).

mod add;
mod bake;
mod base;
mod inventory;
mod project;

use std::collections::BTreeSet;
use std::sync::Arc;
use std::time::{Duration, UNIX_EPOCH};

use kinhin_config::{Guest, Image};
use kinhin_domain::{ForgeId, InstanceId, InstanceNaming, RuntimeError, Timestamp, ToolchainsConfig};
use kinhin_runtimes::{Error, Services, TartRuntime, VmSource};
use tokio_util::sync::CancellationToken;

use crate::agents::has_agent;
use crate::docker::{entries, step_timeout};
use crate::{ImageError, Registry, Workbench};
use bake::{Bake, Rest, Scripts, UserScript};
pub use base::TartBase;

/// The component in the log.
const COMPONENT: &str = "image";

/// What to make an image from, and what to put into it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TartBake {
    /// What it is made from.
    pub base: TartBase,
    /// Its name.
    pub target: String,
    /// What else is installed.
    pub toolchains: Option<ToolchainsConfig>,
    /// The path of a script that runs last, whatever the system. It replaces the two others.
    pub provision_script: Option<String>,
    /// The one for macOS.
    pub macos_provision_script: Option<String>,
    /// The one for Linux.
    pub linux_provision_script: Option<String>,
    /// The key of the image whose toolchain cache the install uses. Without it, everything is downloaded.
    pub cache: Option<String>,
    /// How long each step may take.
    pub step_timeout: Duration,
}

impl TartBake {
    /// The image that `image` in the config asks for.
    #[must_use]
    pub fn new(image: &Image, guest: &Guest) -> Self {
        Self {
            base: TartBase::configured(image.base_image.as_deref()),
            target: image.name.clone(),
            toolchains: image.toolchains.clone(),
            provision_script: image.provision_script.clone(),
            macos_provision_script: guest.tart.macos_provision_script.clone(),
            linux_provision_script: guest.tart.linux_provision_script.clone(),
            cache: None,
            step_timeout: step_timeout(guest.image_bake_timeout),
        }
    }
}

impl TartBake {
    fn check_name(&self) -> Result<(), ImageError> {
        if !self.target.contains('/') {
            return Ok(());
        }
        Err(ImageError::VmProvisioning(format!(
            "'{}' is the name of an image in a registry. An image that is made here needs a name without a '/'",
            self.target
        )))
    }
}

/// The images of the Tart on this Mac.
#[derive(Clone)]
pub struct TartImages {
    tart: Arc<TartRuntime>,
    services: Services,
    bench: Workbench,
}

impl TartImages {
    /// Makes images with `tart`, which has the same `services`.
    #[must_use]
    pub const fn new(tart: Arc<TartRuntime>, services: Services, bench: Workbench) -> Self {
        Self { tart, services, bench }
    }

    /// Makes the image, with the runner agents of `forges`: those there is a token for. Until it is finished, the name
    /// stands for the image from before, and it still does when anything fails or `cancel` is cancelled.
    ///
    /// # Errors
    /// Any [`ImageError`] but those of a registry.
    pub async fn prepare(
        &self,
        order: &TartBake,
        registry: Registry,
        forges: &BTreeSet<ForgeId>,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        self.make(
            order,
            async || match self.newest(order, registry, cancel).await {
                Err(error) if !error.is_cancelled() => {
                    let base = &order.base.reference;
                    let text = format!(
                        "could not resolve a digest for {base} ({error}); baking from the tag and recording no version"
                    );
                    self.services.log.warn(COMPONENT, &text);
                    Ok(None)
                }
                digest => digest,
            },
            forges,
            cancel,
        )
        .await
    }

    /// The same, but fails when the registry does not say which version of the base it has now.
    ///
    /// # Errors
    /// Any [`ImageError`].
    pub async fn update(
        &self,
        order: &TartBake,
        registry: Registry,
        forges: &BTreeSet<ForgeId>,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        self.make(
            order,
            async || self.newest(order, registry, cancel).await,
            forges,
            cancel,
        )
        .await
    }

    /// Makes the Linux VM `name`, from which an image can be made. See [`TartRuntime::create_linux_vm`].
    ///
    /// # Errors
    /// When Tart fails, or has such a VM.
    pub async fn create_linux_vm(
        &self,
        name: &str,
        source: VmSource<'_>,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        Ok(self.tart.create_linux_vm(name, source, cancel).await?)
    }

    /// Cleans up after a kinhin that was killed while it made an image. While another one makes images there is nothing to do:
    /// it has done so.
    pub async fn sweep(&self) {
        // No Tart, or somebody has the turn.
        let Ok(work) = self.tart.image_work() else { return };
        if let Err(error) = work.sweep().await {
            let text = format!("could not list VMs for the scratch sweep: {error}");
            self.services.log.warn(COMPONENT, &text);
        }
    }

    /// The version of the base to take: the one it is fixed to, or the newest. `None` for a VM on this Mac.
    async fn newest(
        &self,
        order: &TartBake,
        registry: Registry,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, ImageError> {
        let base = &order.base;
        if base.digest.is_some() || base.is_local() {
            return Ok(base.digest.clone());
        }
        let digest = cancel.run_until_cancelled(registry.digest(&base.reference)).await;
        let digest = digest.ok_or(RuntimeError::Cancelled)??;
        let text = format!("baking {} from {} at {digest}", order.target, base.reference);
        self.services.log.info(COMPONENT, &text);
        Ok(Some(digest))
    }

    /// What `prepare` and `update` have in common. `version` says which version of the base to take. It is only asked once
    /// nothing else stands in the way.
    async fn make(
        &self,
        order: &TartBake,
        version: impl AsyncFnOnce() -> Result<Option<String>, ImageError>,
        forges: &BTreeSet<ForgeId>,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        if !has_agent(forges) {
            return Err(ImageError::NoCredentials);
        }
        // First, so that a wrong path does not come up after half an hour.
        let scripts = self.scripts(order).await?;
        order.check_name()?;
        let work = self.tart.image_work()?;
        work.sweep().await?;
        self.check_vms(order, cancel).await?;
        let digest = version().await?;
        let bake = Bake {
            images: self,
            work: &work,
            order,
            source: &order.base.argument(digest.as_deref()),
            rest: Rest::All {
                scripts: &scripts,
                forges,
            },
            scratch: self.scratch()?,
        };
        bake.run(cancel).await?;
        let toolchains = order.toolchains.as_ref().map(entries);
        let source = &order.base.reference;
        self.bench.baked.baked(&order.target, source, digest, toolchains).await;
        Ok(())
    }

    /// The name of a new scratch VM. Nobody else makes one now, so it need not be a secret or a surprise.
    fn scratch(&self) -> Result<InstanceId, ImageError> {
        let now = self.bench.clock.wall().duration_since(UNIX_EPOCH).unwrap_or_default();
        let time = Timestamp::from_unix_seconds(now.as_secs_f64())?;
        Ok(InstanceNaming::bakes().mint(time, now.subsec_nanos()))
    }

    /// Finds out now, not after a long download, that the image runs as a VM or that its base is not here.
    async fn check_vms(&self, order: &TartBake, cancel: &CancellationToken) -> Result<(), ImageError> {
        let vms = self.tart.images(cancel).await?;
        let base = &order.base;
        if vms.iter().any(|vm| vm.name == order.target && vm.is_running) {
            return Err(RuntimeError::from(Error::ImageRuns(order.target.clone())).into());
        }
        if base.is_local() && !vms.iter().any(|vm| vm.name == base.reference) {
            return Err(ImageError::VmProvisioning(format!(
                "there is no VM '{}' on this Mac to make the image from. `base_image` is the name of a local VM, or an image \
                 in a registry with its server, such as ghcr.io/cirruslabs/macos-tahoe-base:latest",
                base.reference
            )));
        }
        Ok(())
    }

    async fn scripts(&self, order: &TartBake) -> Result<Scripts, ImageError> {
        let read = async |own: &Option<String>| -> Result<Option<UserScript>, ImageError> {
            let path = order.provision_script.as_ref().or(own.as_ref());
            let script = self.bench.script(path.cloned()).await?;
            script.map(UserScript::try_from).transpose()
        };
        Ok(Scripts {
            macos: read(&order.macos_provision_script).await?,
            linux: read(&order.linux_provision_script).await?,
        })
    }
}
