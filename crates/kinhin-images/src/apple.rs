//! Making images in Apple's `container`. Ported from `ContainerImagePreparer.swift`.
//!
//! It cannot make an image from a container, so there is no scratch one, as Docker has it. Each step is a layer of
//! `container build`. What takes its place is the folder that the build reads the scripts from (see [`context`]).

mod add;
mod context;
mod inventory;

use std::collections::BTreeSet;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::{Duration, UNIX_EPOCH};

use kinhin_bootstrap::toolchains::ToolchainsInstall;
use kinhin_config::{Container, Pool};
use kinhin_core::command::TIMED_OUT;
use kinhin_domain::{ForgeId, LinuxPlatform, Runtime as _, RuntimeError, RuntimeHealth, ShellResult};
use kinhin_runtimes::{AppleContainerRuntime, Services, Tool, build_failure};
use tempfile::TempDir;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use crate::docker::{entries, step_timeout};
use crate::inventory::full_name;
use crate::linux::{LinuxScripts, Maker, PROVISION_FAILED, TOOLCHAINS_FAILED, toolchains_notice};
use crate::step::failure;
use crate::updates::container_image_key;
use crate::{BaseImage, DockerBake, ImageError, Registry, Workbench};
use context::{NOT_DEBIAN, PROVISION, TOOLCHAINS, Turn, names_script};

/// The component in the log.
const COMPONENT: &str = "container-image";
/// How long a command may take that only asks or changes something small.
const COMMAND_TIMEOUT: Duration = Duration::from_mins(2);
/// The kernel is a download.
const KERNEL_TIMEOUT: Duration = Duration::from_mins(15);
/// How many characters of the cause of a failed build are shown, and of its output in the log. Both end with what matters.
const CAUSE: usize = 300;
const LOGGED: usize = 4000;

/// What to make an image for Apple containers from, and what to put into it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AppleBake {
    /// What it has in common with one for Docker.
    pub linux: DockerBake,
    /// Whether it also gets Docker, for the jobs of a pool with `docker: true`.
    pub with_docker: bool,
}

impl AppleBake {
    /// What `container` says about the image `image`. The named pools that run it decide; one that none of them runs is
    /// made as the section says. `limit` is `image_bake_timeout`, in seconds.
    #[must_use]
    pub fn new(container: &Container, image: &str, limit: Option<i64>) -> Self {
        let name = full_name(image);
        let pools = container.named_pools.iter();
        let running: Vec<&Pool> = pools.filter(|pool| full_name(&pool.image) == name).collect();
        // They all say the same about it, or the config would not have loaded.
        let pool = running.first().copied().unwrap_or(&container.section);
        Self {
            linux: DockerBake {
                base: BaseImage::choose(&[pool.base_image.as_deref()]),
                target: image.to_owned(),
                platform: pool.platform.into(),
                toolchains: pool.toolchains.clone(),
                provision_script: pool.provision_script.clone(),
                step_timeout: step_timeout(limit),
            },
            // A pool without Docker can share the image. It then never starts it.
            with_docker: pool.docker.is_some() || running.iter().any(|pool| pool.docker.is_some()),
        }
    }

    /// The image of every pool, each once and in their order, also of those that take no jobs now.
    #[must_use]
    pub fn all(container: &Container, limit: Option<i64>) -> Vec<Self> {
        let mut seen = BTreeSet::new();
        let pools = container.pools().iter();
        let images = pools.filter(|pool| seen.insert(full_name(&pool.image)));
        images.map(|pool| Self::new(container, &pool.image, limit)).collect()
    }
}

/// The images of Apple's `container` on this Mac.
#[derive(Clone)]
pub struct AppleImages {
    container: Arc<AppleContainerRuntime>,
    services: Services,
    bench: Workbench,
    /// The `state` folder, where the scripts of a bake are while it runs.
    state: PathBuf,
}

impl AppleImages {
    /// Makes images with `container`, which has the same `services`. `state` is kinhin's `state` folder.
    #[must_use]
    pub const fn new(
        container: Arc<AppleContainerRuntime>,
        services: Services,
        bench: Workbench,
        state: PathBuf,
    ) -> Self {
        Self {
            container,
            services,
            bench,
            state,
        }
    }

    /// Whether there is a `container` command.
    #[must_use]
    pub fn is_installed(&self) -> bool {
        self.container.binary().is_some()
    }

    /// Makes the image, with the runner agents of `forges`: those there is a token for. Until it is finished, the name
    /// stands for the image from before, and it still does when anything fails or `cancel` is cancelled.
    ///
    /// # Errors
    /// Any [`ImageError`] but those of a registry.
    pub async fn prepare(
        &self,
        order: &AppleBake,
        forges: &BTreeSet<ForgeId>,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        let made = self.make(order, forges, cancel).await;
        if made.as_ref().is_err_and(ImageError::is_cancelled) {
            let text = "bake cancelled — the previous image was not modified";
            self.services.log.info(COMPONENT, text);
        }
        made
    }

    /// The same, from the base as the registry has it now. [`AppleImages::prepare`] takes the one that is on this Mac.
    ///
    /// # Errors
    /// Any [`ImageError`].
    pub async fn update(
        &self,
        mut order: AppleBake,
        registry: Registry,
        forges: &BTreeSet<ForgeId>,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        let base = &mut order.linux.base;
        let digest = cancel.run_until_cancelled(registry.digest(&base.reference)).await;
        base.digest = Some(digest.ok_or(RuntimeError::Cancelled)??);
        self.prepare(&order, forges, cancel).await
    }

    /// Cleans up after a kinhin that was killed while it made an image. While another one makes images there is nothing to do:
    /// it has done so.
    pub async fn sweep(&self) {
        // The turn sweeps when it begins. An error means that somebody has it, or that there is nothing to sweep.
        let _ = self.turn().await;
    }

    /// Removes the virtual machine that builds the images, with its cache. The next bake starts a new one.
    ///
    /// # Errors
    /// When `container` does not remove it.
    pub async fn remove_builder(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        let tool = self.container.tool()?;
        // It may not run, and then only the second one matters.
        tool.run(&tool.command(["builder", "stop"], COMMAND_TIMEOUT), cancel)
            .await?;
        let delete = tool.command(["builder", "delete"], COMMAND_TIMEOUT);
        let result = tool.run(&delete, cancel).await?;
        if !result.stderr.to_lowercase().contains("not found") {
            tool.require(result, "container: deleting the builder")?;
        }
        Ok(())
    }

    async fn make(
        &self,
        order: &AppleBake,
        forges: &BTreeSet<ForgeId>,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        let AppleBake { linux, with_docker } = order;
        // The names become a line of a Dockerfile and an argument.
        if let Some(problem) = linux.problem() {
            return Err(ImageError::Provisioning(problem));
        }
        let tool = self.container.tool()?;
        if let RuntimeHealth::Broken(why) = self.container.health().await {
            return Err(ImageError::Provisioning(why));
        }
        let log = &self.services.log;
        let maker = Maker {
            component: COMPONENT,
            with_docker: *with_docker,
            log,
        };
        let scripts = LinuxScripts::gather(linux, maker, forges, &self.bench).await?;
        self.announce(linux, &scripts);
        let turn = self.turn().await?;
        let files = context::files(&linux.base.argument(), &scripts, &self.unique());
        // Until the build is over: another one would sweep the folder away.
        let (_turn, folder) = blocking(move || {
            let folder = turn.write(&files)?;
            Ok((turn, folder))
        })
        .await?;
        let steps = [scripts.toolchains.is_some(), scripts.provision.is_some()];
        let steps = steps.into_iter().map(u32::from).sum::<u32>().saturating_add(1);
        let limit = linux.step_timeout.saturating_mul(steps);
        let built = self.build(&tool, linux, folder.path(), limit, cancel).await;
        self.close(folder);
        built?;
        let toolchains = linux.toolchains.as_ref().map(entries);
        let (key, source) = (container_image_key(&linux.target), &linux.base.reference);
        let digest = linux.base.digest.clone();
        self.bench.baked.baked(&key, source, digest, toolchains).await;
        log.info(
            COMPONENT,
            &format!("prepared container image '{}' is ready", linux.target),
        );
        Ok(())
    }

    /// Says what the build does, because nothing is heard of it until it is over.
    fn announce(&self, order: &DockerBake, scripts: &LinuxScripts) {
        let log = &self.services.log;
        if order.platform != LinuxPlatform::Arm64.into() {
            log.warn(COMPONENT, LinuxPlatform::CONTAINER_EMULATION_NOTICE);
        }
        let text = format!("building {} as layers on {}", order.target, order.base.argument());
        log.info(COMPONENT, &text);
        if let Some(toolchains) = &scripts.toolchains {
            log.info(COMPONENT, &toolchains_notice(toolchains));
        }
        if let Some(script) = &scripts.provision {
            let text = format!("running user provision script: {}", script.path.display());
            log.info(COMPONENT, &text);
        }
    }

    /// The right to make images, for as long as the caller keeps it. Only one kinhin on this Mac has it.
    async fn turn(&self) -> Result<Turn, ImageError> {
        let (files, state) = (Arc::clone(&self.bench.files), self.state.clone());
        let log = self.services.log.clone();
        blocking(move || Turn::take(files, &state, &log)).await
    }

    /// Removes the folder of a bake that is over.
    fn close(&self, folder: TempDir) {
        if let Err(error) = folder.close() {
            let text = format!("removing the build context failed: {error}");
            self.services.log.warn(COMPONENT, &text);
        }
    }

    /// What no other bake has.
    fn unique(&self) -> String {
        let now = self.bench.clock.wall().duration_since(UNIX_EPOCH);
        now.unwrap_or_default().as_nanos().to_string()
    }

    /// Builds the image. Only a build that succeeds takes the name from the image before.
    async fn build(
        &self,
        tool: &Tool,
        order: &DockerBake,
        context: &Path,
        limit: Duration,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        let platform =
            (order.platform != LinuxPlatform::Arm64.into()).then_some(["--platform", order.platform.as_str()]);
        let context = context.display().to_string();
        let arguments = ["build", "--tag", &order.target].into_iter();
        let arguments = arguments
            .chain(platform.into_iter().flatten())
            .chain([context.as_str()]);
        let command = tool.command(arguments, limit);
        let mut result = tool.run(&command, cancel).await?;
        // Its service also runs without a kernel, which a new installation does not have.
        if !result.succeeded() && says(&result, "kernel not configured") && self.install_kernel(tool, cancel).await? {
            result = tool.run(&command, cancel).await?;
        }
        if result.succeeded() {
            return Ok(());
        }
        Err(self.failure(order, &result, limit))
    }

    /// Whether there is a kernel now.
    async fn install_kernel(&self, tool: &Tool, cancel: &CancellationToken) -> Result<bool, ImageError> {
        let log = &self.services.log;
        log.info(
            COMPONENT,
            "container has no Linux kernel yet — installing the recommended one",
        );
        let command = tool.command(["system", "kernel", "set", "--recommended"], KERNEL_TIMEOUT);
        let result = tool.run(&command, cancel).await?;
        if !result.succeeded() {
            let text = format!("kernel install failed: {}", tool.excerpt(&result));
            log.warn(COMPONENT, &text);
        }
        Ok(result.succeeded())
    }

    /// Which step failed, and why. The rest of the output is in the log.
    fn failure(&self, order: &DockerBake, result: &ShellResult, limit: Duration) -> ImageError {
        if says(result, NOT_DEBIAN) {
            return ImageError::Provisioning(order.not_debian());
        }
        let Services { log, redactor, .. } = &self.services;
        let output = format!("{}\n{}", result.stdout.trim(), result.stderr.trim());
        let text = format!(
            "building {} failed:\n{}",
            order.target,
            redactor.tail(output.trim(), LOGGED)
        );
        log.error(COMPONENT, &text);
        let what = if says(result, &names_script(PROVISION)) {
            PROVISION_FAILED
        } else if says(result, &names_script(TOOLCHAINS)) {
            TOOLCHAINS_FAILED
        } else {
            "container build failed: "
        };
        let cause = build_failure(result).filter(|_| result.exit_code != TIMED_OUT);
        let why = cause.map_or_else(
            || failure(&self.services, result, limit),
            |cause| redactor.tail(cause, CAUSE),
        );
        ImageError::Provisioning(format!("{what}{why}"))
    }
}

/// The script that installs toolchains. The builder keeps the layer of a script that it has seen, so one that installs what
/// is newest has to be another one each time.
fn toolchains_script(install: &ToolchainsInstall, unique: &str) -> String {
    let script = &install.script;
    if install.is_unpinned {
        format!("{script}\n# kinhin: unpinned versions resolve per bake {unique}\n")
    } else {
        script.clone()
    }
}

/// Whether the command said `text`. Not every release writes its output to the same place.
fn says(result: &ShellResult, text: &str) -> bool {
    result.stderr.contains(text) || result.stdout.contains(text)
}

/// Does `work`, which waits for the disk, where it holds up nothing else.
async fn blocking<T: Send + 'static>(
    work: impl FnOnce() -> Result<T, ImageError> + Send + 'static,
) -> Result<T, ImageError> {
    // It fails only when the process ends.
    spawn_blocking(work)
        .await
        .unwrap_or(Err(ImageError::Runtime(RuntimeError::Cancelled)))
}
