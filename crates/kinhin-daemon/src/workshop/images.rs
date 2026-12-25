//! The images of the containers and VMs, for the engine and for `kinhin image`. `ImageBuildService.swift`.

mod add;
mod rollback;

use std::collections::BTreeSet;
use std::iter::once;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_config::{Config, Container, DEFAULT_IMAGE, Docker, Guest, Image, ImageUpdateMode, LINUX_IMAGE};
use kinhin_core::credentials::CredentialError;
use kinhin_domain::{ForgeId, InstanceNaming, LinuxPlatform, RuntimeError, RuntimeId, Timestamp};
use kinhin_fleet::ImageSource;
use kinhin_images::{
    AppleBake, AppleImages, BakedImages, Candidate, DockerBake, DockerImages, ImageCache, ImageError, ImageUpdates,
    InstalledImage, ProjectBake, ProjectImage, ProjectImageLimits, Refusal, Registry, TartBake, TartImages,
    UpdateStatus, container_image_key, plan_deletion,
};
use kinhin_runtimes::VmSource;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

pub use rollback::{NoRollback, Rollback};

use super::{SetupError, Tokens, Workshop, usual_container};

/// An image to look for a newer base of.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct FollowedImage {
    /// The image.
    pub image: Candidate,
    /// Its name, which another runtime can use too.
    pub name: String,
    /// What the engine does about a newer base.
    pub mode: ImageUpdateMode,
}

/// The images of the runtimes on this machine, and what the config says about them.
#[derive(Clone)]
pub struct Images {
    /// What the image of the containers is made of.
    pub bake: DockerBake,
    /// What the image of the VMs is made of.
    pub vm: TartBake,
    /// The same for each entry of `images:`.
    pub other_vms: Vec<TartBake>,
    /// What each image of the Apple containers is made of. Empty without `container:`.
    pub containers: Vec<AppleBake>,
    /// `container:`, whose pools have those images.
    pub container: Option<Container>,
    /// What to look for a newer version of: the images in the config that are not fixed to one version.
    pub followed: Vec<FollowedImage>,
    /// How instances are named.
    pub naming: InstanceNaming,
    docker: Docker,
    baked: BakedImages,
    /// For the tokens: the image gets the agents of the forges that have one.
    workshop: Workshop,
    config: Option<Config>,
}

impl Images {
    /// The images for `config`, whose section is `docker`.
    pub(super) fn new(workshop: &Workshop, config: Option<Config>, docker: &Docker) -> Self {
        let baked = BakedImages::new(
            &workshop.paths.state(),
            Arc::clone(&workshop.os),
            Arc::clone(&workshop.clock),
            workshop.log.clone(),
        );
        let limit = limit(config.as_ref());
        let vms = |config: &Config| {
            let bake = |image| TartBake::new(image, &config.guest);
            (bake(&config.image), config.images.iter().map(bake).collect())
        };
        let (vm, other_vms) = config.as_ref().map_or_else(|| (usual_vm(), Vec::new()), vms);
        Self {
            bake: DockerBake::new(docker, limit),
            vm,
            other_vms,
            containers: containers(config.as_ref()),
            container: config.as_ref().and_then(|config| config.container.clone()),
            followed: config.as_ref().map(followed).unwrap_or_default(),
            naming: workshop.naming.clone(),
            docker: docker.clone(),
            baked,
            workshop: workshop.clone(),
            config,
        }
    }

    /// The config that they are for.
    pub(crate) const fn config(&self) -> Option<&Config> {
        self.config.as_ref()
    }

    /// The images that were made for projects. Some may be gone.
    pub(crate) async fn for_projects(&self) -> Vec<ProjectImage> {
        self.baked.projects().all().await
    }

    /// The runtimes on this machine that have images. Apple's `container` is one when the config uses it or it is
    /// installed.
    #[must_use]
    pub fn runtimes(&self) -> Vec<RuntimeId> {
        let vms = self.tart().is_ok().then_some(RuntimeId::Tart);
        let apple = self.apple();
        let apple = apple.is_ok_and(|apple| self.container.is_some() || apple.is_installed());
        let apple = apple.then_some(RuntimeId::AppleContainer);
        vms.into_iter().chain([RuntimeId::Docker]).chain(apple).collect()
    }

    /// What `container:` says about the image `image`, or what is usual without that section.
    #[must_use]
    pub fn container_bake(&self, image: &str) -> AppleBake {
        let limit = limit(self.config.as_ref());
        match &self.container {
            Some(container) => AppleBake::new(container, image, limit),
            None => AppleBake::new(&usual_container(), image, limit),
        }
    }

    /// Whether the config runs jobs in VMs. Without one, they are what kinhin was made for.
    #[must_use]
    pub fn wants_vms(&self) -> bool {
        self.config.as_ref().is_none_or(Config::uses_tart)
    }

    /// Makes the image that `bake` describes, from the base that is on this machine if there is one.
    ///
    /// # Errors
    /// Any [`ImageError`] but those of a registry.
    pub async fn prepare(&self, bake: &DockerBake, cancel: &CancellationToken) -> Result<(), ImageError> {
        let forges = self.forges().await?;
        self.docker().prepare(bake, &forges, cancel).await
    }

    /// The same for an image of VMs, from its base as the registry has it now.
    ///
    /// # Errors
    /// Any [`ImageError`], also when this is no Mac.
    pub async fn prepare_vm(&self, bake: &TartBake, cancel: &CancellationToken) -> Result<(), ImageError> {
        let (tart, forges) = (self.tart()?, self.forges().await?);
        tart.prepare(bake, Registry, &forges, cancel).await
    }

    /// The same for an image of Apple containers, from the base that is on this Mac if there is one.
    ///
    /// # Errors
    /// Any [`ImageError`] but those of a registry, also when this is no Mac.
    pub async fn prepare_container(&self, bake: &AppleBake, cancel: &CancellationToken) -> Result<(), ImageError> {
        let (apple, forges) = (self.apple()?, self.forges().await?);
        apple.prepare(bake, &forges, cancel).await
    }

    /// Removes the virtual machine in which Apple's `container` builds images, with its cache.
    ///
    /// # Errors
    /// When it is still there, also when this is no Mac.
    pub async fn remove_container_builder(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        self.apple()?.remove_builder(cancel).await
    }

    /// Makes the Linux VM `name`, from which an image can be made.
    ///
    /// # Errors
    /// Any [`ImageError`], also when this is no Mac.
    pub async fn create_linux_vm(
        &self,
        name: &str,
        source: VmSource<'_>,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        self.tart()?.create_linux_vm(name, source, cancel).await
    }

    /// Every image of `runtime`, one of [`Images::runtimes`], that has a name.
    ///
    /// # Errors
    /// When it does not say which there are.
    pub async fn installed(
        &self,
        runtime: RuntimeId,
        cancel: &CancellationToken,
    ) -> Result<Vec<InstalledImage>, ImageError> {
        match runtime {
            RuntimeId::Tart => {
                let configured: Vec<_> = self.vms().cloned().collect();
                self.tart()?.installed(&configured, &self.naming, cancel).await
            }
            RuntimeId::AppleContainer => self.apple()?.installed(&self.containers, cancel).await,
            _ => {
                let configured = [self.bake.target.as_str(), self.bake.base.reference.as_str()];
                self.docker().installed(&configured, cancel).await
            }
        }
    }

    /// The images to remove when the user names `names`.
    ///
    /// # Errors
    /// Why some of them cannot go. Then none goes.
    pub fn plan_deletion(
        &self,
        names: &[String],
        installed: &[InstalledImage],
    ) -> Result<Vec<InstalledImage>, Vec<Refusal>> {
        plan_deletion(names, installed, &self.naming)
    }

    /// Removes `images`. One that stays does not keep the others.
    ///
    /// # Errors
    /// [`ImageError::Deletion`] with those that are still there, and any error of a runtime itself.
    pub async fn remove(&self, images: &[InstalledImage], cancel: &CancellationToken) -> Result<(), ImageError> {
        let names = |runtime: RuntimeId| -> Vec<String> {
            let images = images.iter().filter(|image| image.runtime == runtime);
            images.map(|image| image.name.clone()).collect()
        };
        let mut failures = Vec::new();
        let vms = names(RuntimeId::Tart);
        if !vms.is_empty() {
            still_there(self.tart()?.remove(&vms, cancel).await, &mut failures)?;
        }
        let docker = names(RuntimeId::Docker);
        if !docker.is_empty() {
            still_there(self.docker().remove(&docker, cancel).await, &mut failures)?;
        }
        let containers = names(RuntimeId::AppleContainer);
        if !containers.is_empty() {
            still_there(self.apple()?.remove(&containers, cancel).await, &mut failures)?;
        }
        if failures.is_empty() {
            Ok(())
        } else {
            Err(ImageError::Deletion(failures))
        }
    }

    /// What every image of VMs is made of.
    fn vms(&self) -> impl Iterator<Item = &TartBake> {
        once(&self.vm).chain(&self.other_vms)
    }

    fn docker(&self) -> DockerImages {
        self.workshop.outside.images(&self.docker, self.baked.clone())
    }

    fn tart(&self) -> Result<TartImages, ImageError> {
        let tart = self
            .workshop
            .outside
            .tart_images(self.config.as_ref(), self.baked.clone());
        tart.ok_or_else(|| RuntimeError::from(kinhin_runtimes::Error::TartNeedsMac).into())
    }

    fn apple(&self) -> Result<AppleImages, ImageError> {
        let outside = &self.workshop.outside;
        let apple = outside.apple_images(self.config.as_ref(), self.baked.clone());
        apple.ok_or_else(|| RuntimeError::from(kinhin_runtimes::Error::ContainerNeedsMac).into())
    }

    /// The forges of the accounts that have a token. One that cannot be read is an error: without it, the image would
    /// lack the agent of a forge that the fleet serves.
    async fn forges(&self) -> Result<BTreeSet<ForgeId>, ImageError> {
        let (workshop, config) = (self.workshop.clone(), self.config.clone());
        let work = spawn_blocking(move || {
            let tokens = config.map(|config| workshop.tokens(&config)).transpose()?;
            tokens.map_or_else(|| Ok(BTreeSet::new()), |tokens| tokens.forges())
        });
        // It fails only when the process ends.
        Ok(work.await.unwrap_or(Ok(BTreeSet::new()))?)
    }
}

#[async_trait]
impl ImageSource for Images {
    async fn check(&self, image: &Candidate) -> UpdateStatus {
        ImageUpdates::new(self.baked.clone(), Registry).check(image).await
    }

    async fn baked(&self, image: &Candidate) -> Option<String> {
        let record = self.baked.of(&image.image).await;
        let record = record.filter(|record| record.source == image.reference);
        record.and_then(|record| record.digests.into_iter().next())
    }

    async fn update(&self, image: &str, cancel: &CancellationToken) -> Result<(), ImageError> {
        let forges = self.forges().await?;
        let mut containers = self.containers.iter();
        if let Some(bake) = containers.find(|bake| container_image_key(&bake.linux.target) == image) {
            let apple = self.apple()?;
            return apple.update(bake.clone(), Registry, &forges, cancel).await;
        }
        // An image of Tart has its bare name as its key.
        match self.vms().find(|bake| bake.target == image) {
            Some(bake) => self.tart()?.update(bake, Registry, &forges, cancel).await,
            None => self.docker().update(self.bake.clone(), Registry, &forges, cancel).await,
        }
    }

    async fn project_images(&self, cancel: &CancellationToken) -> Result<BTreeSet<String>, ImageError> {
        let images = self.tart()?.project_images(cancel).await?;
        Ok(images.into_iter().map(|image| image.name).collect())
    }

    async fn bake_project(&self, bake: &ProjectBake, cancel: &CancellationToken) -> Result<(), ImageError> {
        let (tart, forges) = (self.tart()?, self.forges().await?);
        // `image_bake_timeout` is for every image.
        tart.prepare_project(bake, self.vm.step_timeout, &forges, cancel).await
    }

    async fn project_cache(&self, name: &str) -> Option<ImageCache> {
        self.baked.projects().cache_of(name).await
    }

    async fn used_projects(&self, names: BTreeSet<String>, now: Timestamp) {
        self.baked.projects().used(names, now).await;
    }

    async fn prune_projects(
        &self,
        limits: ProjectImageLimits,
        in_use: &BTreeSet<String>,
        now: Timestamp,
        cancel: &CancellationToken,
    ) -> Result<Vec<String>, ImageError> {
        self.tart()?.prune_projects(limits, in_use, now, cancel).await
    }

    async fn sweep(&self) {
        if let Ok(tart) = self.tart() {
            tart.sweep().await;
        }
        if let Ok(apple) = self.apple() {
            apple.sweep().await;
        }
    }
}

/// The image of the VMs without a config.
fn usual_vm() -> TartBake {
    let image = Image {
        name: DEFAULT_IMAGE.to_owned(),
        ..Image::default()
    };
    TartBake::new(&image, &Guest::default())
}

/// `image_bake_timeout`, in seconds.
fn limit(config: Option<&Config>) -> Option<i64> {
    config.and_then(|config| config.guest.image_bake_timeout)
}

/// The images of the Apple containers in `config`.
fn containers(config: Option<&Config>) -> Vec<AppleBake> {
    let container = config.and_then(|config| config.container.as_ref());
    let all = container.map(|container| AppleBake::all(container, limit(config)));
    all.unwrap_or_default()
}

/// The images in `config` that are not fixed to one version.
fn followed(config: &Config) -> Vec<FollowedImage> {
    let usual = config.image_updates.mode;
    let vms = once(&config.image).chain(&config.images).filter(|_| config.uses_tart());
    let vms = vms.filter_map(|image| {
        Some(FollowedImage {
            image: Candidate::tart(image)?,
            name: image.name.clone(),
            mode: image.update.unwrap_or(usual),
        })
    });
    let docker = config.docker.as_ref().and_then(|docker| {
        Some(FollowedImage {
            image: Candidate::docker(docker)?,
            name: docker.image.clone(),
            mode: usual,
        })
    });
    let containers = containers(Some(config)).into_iter().filter_map(|bake| {
        Some(FollowedImage {
            image: Candidate::container(&bake)?,
            name: bake.linux.target,
            mode: usual,
        })
    });
    vms.chain(docker).chain(containers).collect()
}

/// Adds the images that a runtime did not remove to `failures`. Any other error ends the whole.
fn still_there(removed: Result<(), ImageError>, failures: &mut Vec<String>) -> Result<(), ImageError> {
    match removed {
        Err(ImageError::Deletion(more)) => {
            failures.extend(more);
            Ok(())
        }
        other => other,
    }
}

impl Workshop {
    /// The images, as the config file wants them. Without one, or without `docker:` in it, as they usually are.
    ///
    /// # Errors
    /// [`SetupError`] when there is a config file and it is wrong.
    pub async fn images(&self) -> Result<Images, SetupError> {
        let workshop = self.clone();
        let work = spawn_blocking(move || {
            let config = match workshop.config() {
                Err(SetupError::NoConfig(_)) => None,
                config => Some(config?),
            };
            Ok(workshop.images_for(config))
        });
        work.await?
    }

    /// The images as `config` wants them.
    pub(crate) fn images_for(&self, config: Option<Config>) -> Images {
        let docker = config.as_ref().and_then(|config| config.docker.clone());
        let docker = docker.unwrap_or_else(|| {
            let platform = LinuxPlatform::native(self.outside.resources().arch);
            Docker::new(LINUX_IMAGE.to_owned(), platform)
        });
        Images::new(self, config, &docker)
    }
}

impl Tokens {
    /// The forges of the accounts that have a token.
    pub(super) fn forges(&self) -> Result<BTreeSet<ForgeId>, CredentialError> {
        let mut forges = BTreeSet::new();
        for account in &self.accounts {
            if self.of(account)?.is_some() {
                forges.insert(account.forge);
            }
        }
        Ok(forges)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::doctor::tests::apple_config;

    /// Each image has its own answer to a newer base, and one that is fixed to a version has none.
    #[test]
    fn each_image_is_followed_as_the_config_says() {
        let digest = "a".repeat(64);
        let config = apple_config(&format!(
            "image: vm\nbase_image: ubuntu\nimage_updates: {{mode: approve}}\nimages: [{{name: other, base_image: debian, \
             labels: [other], update: auto}}, {{name: fixed, base_image: 'ghcr.io/me/a@sha256:{digest}', labels: \
             [fixed]}}]\ndocker: {{image: runner}}\ncontainer: {{image: runner, pools: {{a: {{}}, b: {{image: b, labels: [b], base_image: \
             'ubuntu@sha256:{digest}'}}}}}}\nruntimes: {{default: tart}}\n"
        ));
        let followed = super::followed(&config).into_iter();
        let followed: Vec<_> = followed
            .map(|image| (image.name, image.image.image, image.mode))
            .collect();
        let expected = [
            ("vm", "vm", ImageUpdateMode::Approve),
            ("other", "other", ImageUpdateMode::Auto),
            ("runner", "docker:runner", ImageUpdateMode::Approve),
            ("runner", "container:runner", ImageUpdateMode::Approve),
        ];
        assert_eq!(
            followed,
            expected.map(|(name, key, mode)| (name.to_owned(), key.to_owned(), mode))
        );
        let fixed = apple_config(
            "docker: {image: runner, base_image: 'debian@sha256:aa'}\nruntimes: {default: docker, tart: {enabled: false}}\n",
        );
        assert!(super::followed(&fixed).is_empty());
    }
}
