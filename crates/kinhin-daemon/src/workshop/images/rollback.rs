//! Making an image again from the version of its base that it had before. `ImageUpdateCommand.runRollback`, which Swift has
//! for Tart alone.

use kinhin_config::Config;
use kinhin_images::{
    AppleBake, BaseImage, DockerBake, ImageError, TartBake, TartBase, container_image_key, docker_image_key,
};
use tokio_util::sync::CancellationToken;

use super::Images;

/// An earlier version of the base of an image.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Rollback {
    /// The image, as `kinhin image update` names it.
    pub image: String,
    /// The base.
    pub source: String,
    /// The version to go back to: `sha256:…`.
    pub digest: String,
    bake: Bake,
}

/// What makes the image from that version.
#[derive(Clone, Debug, PartialEq, Eq)]
enum Bake {
    Docker(DockerBake),
    Vm(TartBake),
    Container(AppleBake),
}

/// Why there is nothing to go back to.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum NoRollback {
    /// The config does not say how to make it.
    #[error("'{0}' is not an image that the config names")]
    NotConfigured(String),
    /// Nobody wrote down what it was made from.
    #[error("no bake of '{0}' was recorded, so there is nothing to roll back to")]
    NotBaked(String),
    /// There is only the version that it has.
    #[error("'{image}' was only baked once from {source_name}, so there is no earlier digest to roll back to")]
    BakedOnce {
        /// The image.
        image: String,
        /// Its base.
        source_name: String,
    },
}

impl Images {
    /// What the image `name` was made from before. Without a name it is the image of the VMs, or the first one that the
    /// config has when it uses none.
    ///
    /// # Errors
    /// [`NoRollback`] when there is no such version.
    pub async fn earlier(&self, name: Option<&str>) -> Result<Rollback, NoRollback> {
        let mut bakes = self.bakes();
        // An image has the key of its runtime, or its bare name when that is clear enough.
        let is_meant =
            |(key, target, _): &(String, String, Bake)| name.is_none_or(|name| name == key || name == target);
        let found = bakes.find(is_meant);
        let (image, _, bake) = found.ok_or_else(|| NoRollback::NotConfigured(name.unwrap_or("image").to_owned()))?;
        let Some(record) = self.baked.of(&image).await else {
            return Err(NoRollback::NotBaked(image));
        };
        let source = record.source;
        let Some(digest) = record.digests.into_iter().nth(1) else {
            return Err(NoRollback::BakedOnce {
                image,
                source_name: source,
            });
        };
        let bake = bake.from(&source, &digest);
        Ok(Rollback {
            image,
            source,
            digest,
            bake,
        })
    }

    /// Makes the image from that version. The next look for a newer one finds the one it had.
    ///
    /// # Errors
    /// Any [`ImageError`].
    pub async fn roll_back(&self, rollback: &Rollback, cancel: &CancellationToken) -> Result<(), ImageError> {
        match &rollback.bake {
            Bake::Docker(bake) => self.prepare(bake, cancel).await,
            Bake::Vm(bake) => self.prepare_vm(bake, cancel).await,
            Bake::Container(bake) => self.prepare_container(bake, cancel).await,
        }
    }

    /// The images that the config wants, each with its key in the records and its name.
    fn bakes(&self) -> impl Iterator<Item = (String, String, Bake)> {
        let vms = self.vms().filter(|_| self.wants_vms());
        let vms = vms.map(|bake| (bake.target.clone(), bake.target.clone(), Bake::Vm(bake.clone())));
        let has_docker = |config: &Config| config.docker.is_some();
        let docker = self.config.as_ref().is_some_and(has_docker).then_some(&self.bake);
        let docker = docker.map(|bake| {
            let target = bake.target.clone();
            (docker_image_key(&target), target, Bake::Docker(bake.clone()))
        });
        let containers = self.containers.iter().map(|bake| {
            let target = bake.linux.target.clone();
            (container_image_key(&target), target, Bake::Container(bake.clone()))
        });
        vms.chain(docker).chain(containers)
    }
}

impl Bake {
    /// The same from the version `digest` of `source`.
    fn from(self, source: &str, digest: &str) -> Self {
        let digest = Some(digest.to_owned());
        let linux_base = BaseImage {
            reference: source.to_owned(),
            digest: digest.clone(),
        };
        match self {
            Self::Docker(bake) => Self::Docker(DockerBake {
                base: linux_base,
                ..bake
            }),
            Self::Vm(bake) => Self::Vm(TartBake {
                base: TartBase {
                    digest,
                    ..TartBase::new(source)
                },
                ..bake
            }),
            Self::Container(bake) => Self::Container(AppleBake {
                linux: DockerBake {
                    base: linux_base,
                    ..bake.linux
                },
                ..bake
            }),
        }
    }
}
