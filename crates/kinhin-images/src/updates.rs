//! Whether an image has a newer base than the one it was made from. Ported from `ImageUpdateChecker.swift`.

use kinhin_config::{Docker, Image};

use crate::{AppleBake, BakedImages, BaseImage, ImageError, Registry, TartBase};

/// The key of an image of Docker in the records. A name that two runtimes use stands for two images.
#[must_use]
pub fn docker_image_key(name: &str) -> String {
    format!("docker:{name}")
}

/// The same for an image of Apple's `container`.
#[must_use]
pub fn container_image_key(name: &str) -> String {
    format!("{CONTAINER_PREFIX}{name}")
}

/// What the key of an image of Apple's `container` begins with.
pub(crate) const CONTAINER_PREFIX: &str = "container:";

/// An image that can be followed.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Candidate {
    /// Its key.
    pub image: String,
    /// What it is made from.
    pub reference: String,
}

impl Candidate {
    /// The image of `docker:`, unless its base is fixed to one version: that means "stay here". kinhin does not make those
    /// for Windows, so it does not follow them either.
    #[must_use]
    pub fn docker(docker: &Docker) -> Option<Self> {
        let reference = BaseImage::choose(&[docker.base_image.as_deref()]).reference;
        (!reference.contains('@') && !docker.platform.is_windows()).then(|| Self {
            image: docker_image_key(&docker.image),
            reference,
        })
    }

    /// The same for an image of Apple's `container`.
    #[must_use]
    pub fn container(order: &AppleBake) -> Option<Self> {
        let reference = &order.linux.base.reference;
        (!reference.contains('@')).then(|| Self {
            image: container_image_key(&order.linux.target),
            reference: reference.clone(),
        })
    }

    /// The same for an image of Tart, unless it is made from another VM on this Mac.
    #[must_use]
    pub fn tart(image: &Image) -> Option<Self> {
        let base = TartBase::configured(image.base_image.as_deref());
        (base.digest.is_none() && !base.is_local()).then(|| Self {
            image: image.name.clone(),
            reference: base.reference,
        })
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
