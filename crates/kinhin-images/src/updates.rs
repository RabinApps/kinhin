//! Whether an image has a newer base than the one it was made from. Ported from `ImageUpdateChecker.swift`.

use kinhin_config::{Docker, ImageUpdateMode};

use crate::{BakedImages, BaseImage, ImageError, Registry};

/// The key of an image of Docker in the records. A name that two runtimes use stands for two images.
#[must_use]
pub fn docker_image_key(name: &str) -> String {
    format!("docker:{name}")
}

/// An image that can be followed.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Candidate {
    /// Its key.
    pub image: String,
    /// What it is made from.
    pub reference: String,
}

impl Candidate {
    /// The image of `docker:`, unless its base is fixed to one version: that means "stay here".
    #[must_use]
    pub fn docker(docker: &Docker) -> Option<Self> {
        let reference = BaseImage::choose(&[docker.base_image.as_deref()]).reference;
        (!reference.contains('@')).then(|| Self {
            image: docker_image_key(&docker.image),
            reference,
        })
    }

    /// The same for the engine, which does not look when `image_updates.mode` is `off`.
    #[must_use]
    pub fn followed(docker: &Docker, mode: ImageUpdateMode) -> Option<Self> {
        Self::docker(docker).filter(|_| mode != ImageUpdateMode::Off)
    }
}

/// What a check found.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum UpdateStatus {
    /// The registry has the version that the image was made from.
    UpToDate {
        /// That version.
        digest: String,
    },
    /// Nobody knew what the image was made from, so the version that the registry has now counts as that.
    BaselineRecorded {
        /// That version.
        digest: String,
    },
    /// The registry has another version.
    UpdateAvailable {
        /// The one in the image.
        baked: String,
        /// The one in the registry.
        latest: String,
    },
    /// The base is not public on a registry, so there is nothing to follow. No failure.
    NotTracked(String),
    /// The registry could not be asked. The next check tries again.
    CheckFailed(String),
}

/// Compares images with their registries.
#[derive(Clone)]
pub struct ImageUpdates {
    baked: BakedImages,
    registry: Registry,
}

impl ImageUpdates {
    /// Compares what `baked` says with what `registry` says.
    #[must_use]
    pub const fn new(baked: BakedImages, registry: Registry) -> Self {
        Self { baked, registry }
    }

    /// Asks for one image. Changes nothing but the record of one that has no version yet.
    pub async fn check(&self, candidate: &Candidate) -> UpdateStatus {
        let Candidate { image, reference } = candidate;
        let latest = match self.registry.digest(reference).await {
            Ok(latest) => latest,
            Err(error @ ImageError::NotOnRegistry { .. }) => return UpdateStatus::NotTracked(error.to_string()),
            Err(error) => return UpdateStatus::CheckFailed(error.to_string()),
        };
        let record = self.baked.of(image).await;
        let record = record.filter(|record| record.source == *reference);
        match record.and_then(|record| record.digests.into_iter().next()) {
            None => {
                self.baked.baseline(image, reference, latest.clone()).await;
                UpdateStatus::BaselineRecorded { digest: latest }
            }
            Some(baked) if baked == latest => UpdateStatus::UpToDate { digest: latest },
            Some(baked) => UpdateStatus::UpdateAvailable { baked, latest },
        }
    }
}
