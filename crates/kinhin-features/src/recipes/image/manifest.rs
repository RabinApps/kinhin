//! What is read of the index, the manifest and the config of an OCI image. `OCIManifest.swift`.

use std::collections::BTreeMap;

use kinhin_domain::LinuxPlatform;
use serde::{Deserialize, Serialize};

use super::RecipeImageError;
use super::error::unusable;
use crate::recipes::document::is_digest;
use crate::recipes::visible;

pub(super) const MANIFEST: &str = "application/vnd.oci.image.manifest.v1+json";
const DOCKER_MANIFEST: &str = "application/vnd.docker.distribution.manifest.v2+json";
/// The layers that can be searched here and that every runtime can read.
const LAYERS: [&str; 4] = [
    "application/vnd.oci.image.layer.v1.tar",
    "application/vnd.oci.image.layer.v1.tar+gzip",
    "application/vnd.docker.image.rootfs.diff.tar",
    "application/vnd.docker.image.rootfs.diff.tar.gzip",
];
/// The most bytes that one of these documents may have.
pub(super) const MAX_BYTES: u64 = 4 << 20;

/// Points at a blob.
#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Descriptor {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(super) annotations: Option<BTreeMap<String, String>>,
    pub(super) digest: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(super) media_type: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(super) platform: Option<Platform>,
    pub(super) size: u64,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub(super) struct Platform {
    pub(super) architecture: Option<String>,
    pub(super) os: Option<String>,
    pub(super) variant: Option<String>,
}

/// An index has `manifests`, and a manifest has `config` and `layers`.
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Manifest {
    pub(super) media_type: Option<String>,
    pub(super) manifests: Option<Vec<Descriptor>>,
    pub(super) config: Option<Descriptor>,
    layers: Option<Vec<Descriptor>>,
}

/// What a manifest names.
#[derive(Clone, Debug)]
pub(super) struct Parts {
    pub(super) media_type: String,
    pub(super) config: Descriptor,
    /// In the order in which they apply. One can be there twice.
    pub(super) layers: Vec<Descriptor>,
}

impl Manifest {
    pub(super) fn read(bytes: &[u8]) -> Result<Self, RecipeImageError> {
        serde_json::from_slice(bytes).map_err(|_| unusable("its manifest can't be read"))
    }

    /// What it names, if it is the manifest of one Linux image.
    pub(super) fn parts(self) -> Result<Parts, RecipeImageError> {
        let media_type = self.media_type.unwrap_or_else(|| MANIFEST.to_owned());
        let layers = self.layers.filter(|layers| !layers.is_empty());
        let (Some(config), Some(layers), true) = (
            self.config,
            layers,
            [MANIFEST, DOCKER_MANIFEST].contains(&media_type.as_str()),
        ) else {
            return Err(unusable("its manifest isn't one of a container image"));
        };
        let is_whole = |part: &Descriptor| is_digest(&part.digest) && part.size > 0;
        if !is_whole(&config) || !layers.iter().all(is_whole) {
            return Err(unusable("its manifest names a part with a malformed digest"));
        }
        let mut kinds = layers.iter().map(|layer| layer.media_type.as_deref().unwrap_or("none"));
        if let Some(kind) = kinds.find(|kind| !LAYERS.contains(kind)) {
            let kind = visible(&kind.chars().take(100).collect::<String>());
            return Err(RecipeImageError::UnreadableLayer(format!(
                "a layer is stored in a form kinhin doesn't read ({kind}). Build the image again with gzip layers"
            )));
        }
        Ok(Parts {
            media_type,
            config,
            layers,
        })
    }
}

/// The config of an image: what it runs on, and the text that everybody who has the image can read.
#[derive(Debug, Default, Deserialize)]
#[serde(default)]
pub(super) struct ImageConfig {
    architecture: Option<String>,
    os: Option<String>,
    pub(super) config: Option<Settings>,
    pub(super) history: Option<Vec<Build>>,
}

#[derive(Debug, Default, Deserialize)]
#[serde(default, rename_all = "PascalCase")]
pub(super) struct Settings {
    pub(super) env: Option<Vec<String>>,
    pub(super) cmd: Option<Vec<String>>,
    pub(super) entrypoint: Option<Vec<String>>,
    pub(super) labels: Option<BTreeMap<String, String>>,
}

/// A step that built the image.
#[derive(Debug, Default, Deserialize)]
#[serde(default)]
pub(super) struct Build {
    pub(super) created_by: Option<String>,
    pub(super) comment: Option<String>,
}

impl ImageConfig {
    pub(super) fn read(bytes: &[u8], platform: LinuxPlatform) -> Result<Self, RecipeImageError> {
        let config: Self = serde_json::from_slice(bytes).map_err(|_| unusable("its config can't be read"))?;
        let part = |part: &Option<String>| part.clone().unwrap_or_else(|| "unknown".to_owned());
        let found = format!("{}/{}", part(&config.os), part(&config.architecture));
        if found == platform.as_str() {
            Ok(config)
        } else {
            let (found, wanted) = (visible(&found), platform.as_str());
            Err(unusable(format!(
                "it is made for {found}, and the recipe is for {wanted}"
            )))
        }
    }
}
