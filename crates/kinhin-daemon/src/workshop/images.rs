//! The images of the containers and VMs, for the engine and for `kinhin image`. `ImageBuildService.swift`, for Docker and
//! Tart.

use std::collections::BTreeSet;
use std::iter::once;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_config::{Config, DEFAULT_IMAGE, Docker, Guest, Image, ImageUpdateMode, LINUX_IMAGE};
use kinhin_core::credentials::CredentialError;
use kinhin_domain::{ForgeId, InstanceNaming, LinuxPlatform, RuntimeError, RuntimeId};
use kinhin_fleet::ImageSource;
use kinhin_images::{
    BakedImages, Candidate, DockerBake, DockerImages, ImageError, ImageUpdates, InstalledImage, Refusal, Registry,
    TartBake, TartImages, UpdateStatus, plan_deletion,
};
use kinhin_runtimes::VmSource;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::{SetupError, Tokens, Workshop};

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

/// The images of the Docker and the Tart on this machine, and what the config says about them.
#[derive(Clone)]
pub struct Images {
    /// What the image of the containers is made of.
    pub bake: DockerBake,
    /// What the image of the VMs is made of.
    pub vm: TartBake,
    /// The same for each entry of `images:`.
    pub other_vms: Vec<TartBake>,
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
        let limit = config.as_ref().and_then(|config| config.guest.image_bake_timeout);
        let vms = |config: &Config| {
            let bake = |image| TartBake::new(image, &config.guest);
            (bake(&config.image), config.images.iter().map(bake).collect())
        };
        let (vm, other_vms) = config.as_ref().map_or_else(|| (usual_vm(), Vec::new()), vms);
        Self {
            bake: DockerBake::new(docker, limit),
            vm,
            other_vms,
            followed: config.as_ref().map(followed).unwrap_or_default(),
            naming: workshop.naming.clone(),
            docker: docker.clone(),
            baked,
            workshop: workshop.clone(),
            config,
        }
    }

    /// The runtimes on this machine that have images.
    #[must_use]
    pub fn runtimes(&self) -> Vec<RuntimeId> {
        let vms = self.tart().is_ok().then_some(RuntimeId::Tart);
        vms.into_iter().chain([RuntimeId::Docker]).collect()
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
        if runtime == RuntimeId::Tart {
            let configured: Vec<_> = self.vms().cloned().collect();
            return self.tart()?.installed(&configured, &self.naming, cancel).await;
        }
        let configured = [self.bake.target.as_str(), self.bake.base.reference.as_str()];
        self.docker().installed(&configured, cancel).await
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
        let (vms, others): (Vec<_>, Vec<_>) = images.iter().partition(|image| image.runtime == RuntimeId::Tart);
        let names = |images: Vec<&InstalledImage>| -> Vec<String> {
            images.into_iter().map(|image| image.name.clone()).collect()
        };
        let mut failures = Vec::new();
        if !vms.is_empty() {
            still_there(self.tart()?.remove(&names(vms), cancel).await, &mut failures)?;
        }
        if !others.is_empty() {
            still_there(self.docker().remove(&names(others), cancel).await, &mut failures)?;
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
        // An image of Tart has its bare name as its key.
        match self.vms().find(|bake| bake.target == image) {
            Some(bake) => self.tart()?.update(bake, Registry, &forges, cancel).await,
            None => self.docker().update(self.bake.clone(), Registry, &forges, cancel).await,
        }
    }

    async fn sweep(&self) {
        if let Ok(tart) = self.tart() {
            tart.sweep().await;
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
    vms.chain(docker).collect()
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
            let docker = config.as_ref().and_then(|config| config.docker.clone());
            let docker = docker.unwrap_or_else(|| {
                let platform = LinuxPlatform::native(workshop.outside.resources().arch);
                Docker::new(LINUX_IMAGE.to_owned(), platform)
            });
            Ok(Images::new(&workshop, config, &docker))
        });
        work.await?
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
             [fixed]}}]\ndocker: {{image: runner}}\nruntimes: {{default: tart}}\n"
        ));
        let followed = super::followed(&config).into_iter();
        let followed: Vec<_> = followed
            .map(|image| (image.name, image.image.image, image.mode))
            .collect();
        let expected = [
            ("vm", "vm", ImageUpdateMode::Approve),
            ("other", "other", ImageUpdateMode::Auto),
            ("runner", "docker:runner", ImageUpdateMode::Approve),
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
