//! The image of the containers, for the engine and for `kinhin image`. `ImageBuildService.swift`, for Docker.

use std::collections::BTreeSet;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_config::{Config, Docker, ImageUpdateMode, LINUX_IMAGE};
use kinhin_core::credentials::CredentialError;
use kinhin_domain::{ForgeId, InstanceNaming, LinuxPlatform};
use kinhin_fleet::ImageSource;
use kinhin_images::{
    BakedImages, Candidate, DockerBake, DockerImages, ImageError, ImageUpdates, InstalledImage, Refusal, Registry,
    UpdateStatus, plan_deletion,
};
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::{SetupError, Tokens, Workshop};

/// The images of the Docker on this machine, and what the config says about them.
#[derive(Clone)]
pub struct Images {
    /// What the image of the containers is made of.
    pub bake: DockerBake,
    /// What to look for a newer version of. `None` without `docker:` in the config, and when it is fixed to one version.
    pub candidate: Option<Candidate>,
    /// What the engine does about a newer version.
    pub mode: ImageUpdateMode,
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
        let section = config.as_ref().and_then(|config| config.docker.as_ref());
        let candidate = section.and_then(Candidate::docker);
        let limit = config.as_ref().and_then(|config| config.guest.image_bake_timeout);
        Self {
            bake: DockerBake::new(docker, limit),
            candidate,
            mode: config
                .as_ref()
                .map_or(ImageUpdateMode::Off, |config| config.image_updates.mode),
            naming: workshop.naming.clone(),
            docker: docker.clone(),
            baked,
            workshop: workshop.clone(),
            config,
        }
    }

    /// Makes the image that `bake` describes, from the base that is on this machine if there is one.
    ///
    /// # Errors
    /// Any [`ImageError`] but those of a registry.
    pub async fn prepare(&self, bake: &DockerBake, cancel: &CancellationToken) -> Result<(), ImageError> {
        let forges = self.forges().await?;
        self.docker().prepare(bake, &forges, cancel).await
    }

    /// Every image that has a name.
    ///
    /// # Errors
    /// When Docker does not say which there are.
    pub async fn installed(&self, cancel: &CancellationToken) -> Result<Vec<InstalledImage>, ImageError> {
        let configured = [self.bake.target.as_str(), self.bake.base.reference.as_str()];
        self.docker().installed(&configured, cancel).await
    }

    /// The images to remove when the user names `names`.
    ///
    /// # Errors
    /// Why some of them cannot go. Then none goes.
    pub fn plan_deletion(&self, names: &[String], installed: &[InstalledImage]) -> Result<Vec<String>, Vec<Refusal>> {
        plan_deletion(names, installed, &self.naming)
    }

    /// Removes the images with these names.
    ///
    /// # Errors
    /// [`ImageError::Deletion`] with those that are still there, and any error of Docker itself.
    pub async fn remove(&self, names: &[String], cancel: &CancellationToken) -> Result<(), ImageError> {
        self.docker().remove(names, cancel).await
    }

    fn docker(&self) -> DockerImages {
        self.workshop.outside.images(&self.docker, self.baked.clone())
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

    async fn update(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        let forges = self.forges().await?;
        self.docker().update(self.bake.clone(), Registry, &forges, cancel).await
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
