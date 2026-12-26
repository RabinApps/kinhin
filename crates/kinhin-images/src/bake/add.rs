//! Toolchains on top of an image that is there: one more layer, and everything else as it was. `layerImage` of
//! `ToolchainAdd+Host.swift`, which has `docker build` do it. That looks for the image in a registry when the builder is not
//! the usual one, and takes the name from an image that was made meanwhile.

use std::time::Duration;

use kinhin_domain::{InstanceId, Runtime as _, RuntimeError, Secret, ShellResult, ToolchainsConfig};
use serde::Deserialize;
use serde_json::json;
use tokio_util::sync::CancellationToken;

use super::{Bake, COMMAND_TIMEOUT, provisioning};
use crate::docker::entries;
use crate::linux::LinuxScripts;
use crate::registry::is_digest;
use crate::updates::docker_image_key;
use crate::{BaseImage, DockerBake, DockerImages, ImageError};

/// What `docker image inspect` is asked for.
const FORMAT: &str = r#"{"id":{{json .Id}},"config":{{json .Config}}}"#;

/// An image as it is before.
#[derive(Deserialize)]
struct Original {
    id: String,
    config: Settings,
}

/// What the scratch container has in another way. The rest it takes from the image.
#[derive(Default, Deserialize)]
#[serde(rename_all = "PascalCase", default)]
struct Settings {
    user: Option<String>,
    entrypoint: Option<Vec<String>>,
    cmd: Option<Vec<String>>,
}

impl Original {
    /// The instructions that give it back what the scratch container has changed.
    fn changes(&self) -> Vec<String> {
        let Settings { user, entrypoint, cmd } = &self.config;
        // `docker commit` cannot say that there is none, but the container has none anyway.
        let entrypoint = entrypoint.as_ref().filter(|words| !words.is_empty());
        let entrypoint = entrypoint.map(|entrypoint| format!("ENTRYPOINT {}", json!(entrypoint)));
        let user = user.as_ref().filter(|user| !user.is_empty());
        let user = user.map(|user| format!("USER {user}"));
        let changes = [
            entrypoint,
            Some(format!("CMD {}", json!(cmd.as_deref().unwrap_or_default()))),
            user,
        ];
        changes.into_iter().flatten().collect()
    }
}

impl DockerImages {
    /// Installs `toolchains` on top of the image that `order` makes, without making it again. The image keeps its name, and
    /// the one from before is it when anything fails or `cancel` is cancelled. Nothing is downloaded but the tools.
    ///
    /// # Errors
    /// [`ImageError::NotBuilt`] and [`ImageError::Replaced`], and when a step fails.
    pub async fn add(
        &self,
        order: &DockerBake,
        toolchains: &ToolchainsConfig,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        order.require_linux()?;
        let tool = self.docker.tool()?;
        let scripts = LinuxScripts::only(toolchains);
        let bake = Bake {
            tool: &tool,
            order,
            scripts,
            scratch: self.scratch(),
        };
        bake.add(cancel).await?;
        let (key, source) = (docker_image_key(&order.target), &order.target);
        self.bench.baked.added(&key, source, entries(toolchains)).await;
        Ok(())
    }

    /// Runs `script` in the container `id`, whose user is root. How it ended is for the caller to look at.
    ///
    /// # Errors
    /// When the script did not run.
    pub async fn exec_as_owner(
        &self,
        id: &InstanceId,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let script = Secret::new(script.to_owned());
        self.docker.exec_registration(id, None, script, timeout, cancel).await
    }
}

impl Bake<'_> {
    /// Installs the toolchains on the image. Its scratch container is gone afterwards.
    async fn add(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        let original = self.original(cancel).await?;
        // By its number, which no registry is ever asked for.
        let start = BaseImage {
            reference: original.id.clone(),
            digest: None,
        };
        let added = self.layer(&start, &original, cancel).await;
        self.remove_scratch().await;
        added
    }

    async fn layer(
        &self,
        start: &BaseImage,
        original: &Original,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        self.start(start, cancel).await?;
        self.await_ready(cancel).await?;
        self.install_toolchains(cancel).await?;
        // An update can have made the image again. Its newer one must not get lost.
        if self.image_id(&self.order.target, cancel).await?.as_ref() != Some(&original.id) {
            return Err(ImageError::Replaced(self.order.target.clone()));
        }
        self.commit(&original.changes(), cancel).await
    }

    async fn original(&self, cancel: &CancellationToken) -> Result<Original, ImageError> {
        let target = self.order.target.as_str();
        // It is an argument.
        if let Some(problem) = self.order.problem() {
            return Err(provisioning(problem));
        }
        let arguments = ["image", "inspect", "--format", FORMAT, target];
        let result = self.docker(arguments, COMMAND_TIMEOUT, cancel).await?;
        if !result.succeeded() {
            let is_missing = result.stderr.to_lowercase().contains("no such");
            return Err(if is_missing {
                ImageError::NotBuilt(target.to_owned())
            } else {
                provisioning(self.tool.excerpt(&result))
            });
        }
        let original: Option<Original> = serde_json::from_str(&result.stdout).ok();
        let original = original.filter(|original| is_digest(&original.id));
        original.ok_or_else(|| provisioning(format!("docker says nothing of use about the image {target}")))
    }
}
