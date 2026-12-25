//! Making images in Docker. Ported from `DockerImagePreparer`, `LinuxImageBaker` and `ImageBuildService`.

use std::collections::BTreeSet;
use std::sync::Arc;
use std::time::Duration;

use kinhin_config::Docker;
use kinhin_domain::{ForgeId, LinuxPlatform, RuntimeError, ToolchainsConfig};
use kinhin_runtimes::{DockerRuntime, Tool};
use tokio_util::sync::CancellationToken;

use crate::agents::{Guest, has_agent, install_scripts};
use crate::bake::Bake;
use crate::updates::docker_image_key;
use crate::{BaseImage, ImageError, Registry, Workbench};

/// The limit of each step of a bake, when the config has none. A slow machine needs a while for `apt-get` alone.
pub const DEFAULT_STEP_TIMEOUT: Duration = Duration::from_mins(30);

/// What to make an image from, and what to put into it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DockerBake {
    /// What it is made from.
    pub base: BaseImage,
    /// Its name.
    pub target: String,
    /// The architecture of what runs in it.
    pub platform: LinuxPlatform,
    /// What else is installed.
    pub toolchains: Option<ToolchainsConfig>,
    /// The path of a script that runs last.
    pub provision_script: Option<String>,
    /// How long each step may take.
    pub step_timeout: Duration,
}

impl DockerBake {
    /// The image that `docker:` in the config asks for. `limit` is `image_bake_timeout`, in seconds.
    #[must_use]
    pub fn new(docker: &Docker, limit: Option<i64>) -> Self {
        Self {
            base: BaseImage::choose(&[docker.base_image.as_deref()]),
            target: docker.image.clone(),
            platform: docker.platform,
            toolchains: docker.toolchains.clone(),
            provision_script: docker.provision_script.clone(),
            step_timeout: step_timeout(limit),
        }
    }
}

/// `image_bake_timeout` in seconds, or what is usual.
pub(crate) fn step_timeout(limit: Option<i64>) -> Duration {
    let seconds = limit.and_then(|seconds| u64::try_from(seconds).ok());
    seconds.map_or(DEFAULT_STEP_TIMEOUT, Duration::from_secs)
}

/// The images of the Docker on this machine.
#[derive(Clone)]
pub struct DockerImages {
    pub(crate) docker: Arc<DockerRuntime>,
    pub(crate) bench: Workbench,
}

impl DockerImages {
    /// Makes images with `docker`.
    #[must_use]
    pub const fn new(docker: Arc<DockerRuntime>, bench: Workbench) -> Self {
        Self { docker, bench }
    }

    /// Makes the image, with the runner agents of `forges`: those there is a token for. Until it is finished, the name
    /// stands for the image from before, and it still does when anything fails or `cancel` is cancelled.
    ///
    /// # Errors
    /// Any [`ImageError`] but those of a registry.
    pub async fn prepare(
        &self,
        bake: &DockerBake,
        forges: &BTreeSet<ForgeId>,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        if !has_agent(forges) {
            return Err(ImageError::NoCredentials);
        }
        let tool = self.docker.tool()?;
        // First, so that a wrong path does not come up after half an hour.
        let provision = self.bench.script(bake.provision_script.clone()).await?;
        let log = &tool.services().log;
        let agents = install_scripts(forges, Guest::Container(bake.platform), &self.bench.feeds, log).await;
        let now = self.bench.clock.wall().duration_since(std::time::UNIX_EPOCH);
        let run = Bake {
            tool: &tool,
            order: bake,
            agents: &agents,
            provision: provision.as_ref(),
            // Two at once must not remove each other's container.
            scratch: format!("kinhin-prepare-tmp-{}", now.unwrap_or_default().as_nanos()),
        };
        let digest = run.run(cancel).await?;
        let toolchains = bake.toolchains.as_ref().map(entries);
        let (key, source) = (docker_image_key(&bake.target), &bake.base.reference);
        self.bench.baked.baked(&key, source, digest, toolchains).await;
        Ok(())
    }

    /// The same, from the base as the registry has it now. This is how an image gets a newer base:
    /// [`DockerImages::prepare`] takes the one that is on this machine.
    ///
    /// # Errors
    /// Any [`ImageError`].
    pub async fn update(
        &self,
        mut bake: DockerBake,
        registry: Registry,
        forges: &BTreeSet<ForgeId>,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        let digest = cancel.run_until_cancelled(registry.digest(&bake.base.reference)).await;
        bake.base.digest = Some(digest.ok_or(RuntimeError::Cancelled)??);
        self.prepare(&bake, forges, cancel).await
    }

    pub(crate) fn tool(&self) -> Result<Tool, ImageError> {
        Ok(self.docker.tool()?)
    }
}

/// Every toolchain, as the config names it.
pub(crate) fn entries(toolchains: &ToolchainsConfig) -> Vec<String> {
    let named = |list: &Option<Vec<String>>, prefix: &str| {
        let names = list.iter().flatten();
        names.map(|name| format!("{prefix}{name}")).collect::<Vec<_>>()
    };
    let ToolchainsConfig {
        specs, brew, stacks, ..
    } = toolchains;
    [named(specs, ""), named(brew, "brew:"), named(stacks, "")].concat()
}
