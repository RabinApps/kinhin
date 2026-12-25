//! Toolchains on top of an image that is there. `layerImage` of `ToolchainAdd+Host.swift`.

use std::time::Duration;

use kinhin_bootstrap::toolchains::ToolchainsInstall;
use kinhin_domain::{InstanceId, Runtime as _, RuntimeError, Secret, ShellResult, ToolchainsConfig};
use tokio_util::sync::CancellationToken;

use super::{AppleImages, COMPONENT, blocking, context};
use crate::docker::entries;
use crate::linux::toolchains_notice;
use crate::updates::container_image_key;
use crate::{DockerBake, ImageError};

impl AppleImages {
    /// Installs `toolchains` on top of the image that `order` makes, as one more layer. The image keeps its name, and the one
    /// from before is it when anything fails or `cancel` is cancelled. Nobody else makes images meanwhile.
    ///
    /// # Errors
    /// [`ImageError::NotBuilt`], and when the build fails.
    pub async fn add(
        &self,
        order: &DockerBake,
        toolchains: &ToolchainsConfig,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        // The names become a line of a Dockerfile and an argument.
        if let Some(problem) = order.problem() {
            return Err(ImageError::Provisioning(problem));
        }
        let tool = self.container.tool()?;
        let turn = self.turn().await?;
        // A build would look for a missing one in a registry.
        if !self.has(&tool, &order.target, cancel).await? {
            return Err(ImageError::NotBuilt(order.target.clone()));
        }
        let install = ToolchainsInstall::new(toolchains);
        let log = &self.services.log;
        log.info(COMPONENT, &toolchains_notice(&install));
        let files = context::layer(&order.target, &install, &self.unique());
        let (_turn, folder) = blocking(move || {
            let folder = turn.write(&files)?;
            Ok((turn, folder))
        })
        .await?;
        let built = self
            .build(&tool, order, folder.path(), order.step_timeout, cancel)
            .await;
        self.close(folder);
        built?;
        let key = container_image_key(&order.target);
        self.bench.baked.added(&key, &order.target, entries(toolchains)).await;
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
        self.container
            .exec_registration(id, None, script, timeout, cancel)
            .await
    }
}
