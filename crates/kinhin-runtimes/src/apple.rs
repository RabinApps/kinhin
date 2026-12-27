//! Linux runner containers in Apple's `container`: each is a small virtual machine with a kernel of its own, on Apple
//! silicon. Ported from `AppleContainerRuntime.swift` and `LinuxContainerCLI.swift`.
//!
//! Scripts run over `container exec`: there is no SSH and no address. One runtime serves every pool of the config. A route
//! names its pool, or means the default one.
//!
//! The runner of some instances stays outside the container; see [`OutsideRunning`](crate::OutsideRunning).
//!
//! Not here yet: the shared toolchain cache, the Docker Hub cache and the build cache of a Docker inside the container. An
//! instance that asks for the first is refused; the others are refused in the config.

mod exec;
mod outside;
mod provision;
mod refusal;
mod root;
pub(crate) mod stats;

pub use refusal::strict_refusal;
pub use root::ContainerStart;
use root::start_hint;
use stats::CpuMeter;

use std::collections::{BTreeMap, BTreeSet};
use std::path::PathBuf;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_bootstrap::container::{DOCKER_BUILDER, DOCKER_DAEMON};
use kinhin_core::executable::find;
use kinhin_domain::{
    CacheAccess, InstanceId, InstanceNaming, InstanceState, LinuxPlatform, OutputSink, RegistrationGuest,
    RegistrationRequest, RepoRoute, ResourceUsage, Runtime, RuntimeError, RuntimeHealth, RuntimeId, Secret,
    ShellResult, Timestamp,
};
use tokio_util::sync::CancellationToken;

use crate::firewall::{FirewallImages, init_image};
use crate::outside::{Outside, outside_registration};
use crate::tool::{Tool, says};
use crate::{ContainerNetworks, Error, Host, OrphanSweep, Services};

/// What the containers of one pool are.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ApplePool {
    /// The Linux image with the runner agents.
    pub image: String,
    /// The CPUs of each container.
    pub cpus: u32,
    /// The memory of each container, in GB.
    pub memory_gb: u32,
    /// The architecture of the containers. amd64 runs under Rosetta.
    pub platform: LinuxPlatform,
    /// Whether each container has a Docker of its own.
    pub docker: bool,
    /// More arguments of `container run`, as the user wrote them.
    pub flags: Vec<String>,
}

impl ApplePool {
    /// The defaults: 4 CPUs, 8 GB, no Docker.
    #[must_use]
    pub fn new(image: impl Into<String>, platform: LinuxPlatform) -> Self {
        Self {
            image: image.into(),
            cpus: 4,
            memory_gb: 8,
            platform,
            docker: false,
            flags: Vec::new(),
        }
    }
}

/// The `container:` settings this runtime uses.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AppleSettings {
    /// The pool of a route that names none. Without named pools it is the only one.
    pub default_pool: ApplePool,
    /// The named pools. The default one is among them when it has a name.
    pub named_pools: BTreeMap<String, ApplePool>,
    /// The `container` command, when it is not to be looked for.
    pub binary: Option<PathBuf>,
    /// Where the command keeps everything, when that is not the usual place (`container_app_root`).
    pub app_root: Option<PathBuf>,
}

impl AppleSettings {
    /// One pool without a name.
    #[must_use]
    pub const fn new(pool: ApplePool) -> Self {
        Self {
            default_pool: pool,
            named_pools: BTreeMap::new(),
            binary: None,
            app_root: None,
        }
    }
}

/// The Apple container runtime.
pub struct AppleContainerRuntime {
    settings: AppleSettings,
    naming: InstanceNaming,
    host: Host,
    services: Services,
    firewall: FirewallImages,
    cpu: CpuMeter,
    /// The runners that stay outside the containers, where there can be some.
    outside: Outside,
}

impl AppleContainerRuntime {
    /// A runtime whose instances `naming` tells from other containers.
    #[must_use]
    pub const fn new(settings: AppleSettings, naming: InstanceNaming, host: Host, services: Services) -> Self {
        Self {
            settings,
            naming,
            host,
            services,
            firewall: FirewallImages::new(),
            cpu: CpuMeter::new(),
            outside: Outside::none(),
        }
    }

    /// Where the `container` command is, if it is installed. Looked up at every use, so one installed later is found.
    #[must_use]
    pub fn binary(&self) -> Option<PathBuf> {
        let configured = self.settings.binary.as_deref();
        find(
            &*self.host.files,
            "container",
            configured,
            self.host.path.as_deref(),
            &[],
        )
    }

    /// The `container` command, for what is not about instances, such as images.
    ///
    /// # Errors
    /// When it is not installed.
    pub fn tool(&self) -> Result<Tool, RuntimeError> {
        let missing = Error::NotInstalled {
            title: "Apple container",
            binary: "container",
        };
        let program = self.binary().ok_or(missing)?;
        Ok(Tool::new(program, self.services.clone()))
    }

    /// Whether the command has a Linux kernel to start containers with. Its service also runs without one. `false` when
    /// nobody can tell.
    #[must_use]
    pub fn has_kernel(&self) -> bool {
        let kernels = self.root().join("kernels");
        let found = self.host.files.read_dir(&kernels).unwrap_or_default();
        found.iter().any(|entry| !entry.to_string_lossy().starts_with('.'))
    }

    /// Those of `images` that are not on this machine.
    ///
    /// # Errors
    /// When the command does not say which there are.
    pub async fn missing_images<'a>(&self, images: &[&'a str]) -> Result<Vec<&'a str>, RuntimeError> {
        let cancel = CancellationToken::new();
        let found = self
            .lines(["image", "list", "--quiet"], "container: listing images", &cancel)
            .await?;
        let mut missing = images.to_vec();
        missing.retain(|image| !found.iter().any(|name| is_image(name, image)));
        Ok(missing)
    }

    /// The init image that the installed command starts every virtual machine with. Without it nothing runs, so it is not
    /// to be removed; [`firewall_init_image`](crate::firewall_init_image) names the one that kinhin makes of it.
    ///
    /// # Errors
    /// When the command does not say which it is.
    pub async fn init_image(&self, cancel: &CancellationToken) -> Result<String, RuntimeError> {
        init_image(&self.tool()?, cancel).await
    }

    fn pool(&self, route: &RepoRoute) -> Result<&ApplePool, Error> {
        let Some(name) = &route.container_pool else {
            return Ok(&self.settings.default_pool);
        };
        let pool = self.settings.named_pools.get(name);
        pool.ok_or_else(|| Error::NoSuchPool(name.clone()))
    }

    async fn check_health(&self) -> RuntimeHealth {
        let Ok(tool) = self.tool() else {
            return RuntimeHealth::Missing {
                tool: "apple container".to_owned(),
                fix: "brew install container && container system start --enable-kernel-install".to_owned(),
            };
        };
        // Before the hint to start the service, which would then write to the wrong disk.
        if let Err(problem) = self.require_root() {
            return RuntimeHealth::Broken(problem.to_string());
        }
        // Every other command fails without the service, and says little about why.
        let status = tool.command(["system", "status"], COMMAND_TIMEOUT);
        match tool.run(&status, &CancellationToken::new()).await {
            Ok(result) if result.succeeded() => {
                let problem = self.wrong_root(&tool, &CancellationToken::new()).await;
                return problem.map_or(RuntimeHealth::Ready, |problem| {
                    RuntimeHealth::Broken(problem.to_string())
                });
            }
            Ok(_) => {}
            Err(error) => {
                let text = format!("system status probe failed: {error}");
                self.services.log.warn("container", &text);
            }
        }
        let start = start_hint(self.settings.app_root.as_deref());
        RuntimeHealth::Broken(format!(
            "the container system service is not running — start it with: {start}"
        ))
    }

    /// The names of the containers, also of those that are not kinhin's: the running ones, or `all`.
    async fn container_names(&self, all: bool, cancel: &CancellationToken) -> Result<Vec<String>, RuntimeError> {
        let all = all.then_some("--all");
        let arguments = ["list"].into_iter().chain(all).chain(["--quiet"]);
        self.lines(arguments, "container: listing containers", cancel).await
    }

    async fn lines(
        &self,
        arguments: impl IntoIterator<Item = &str>,
        what: &str,
        cancel: &CancellationToken,
    ) -> Result<Vec<String>, RuntimeError> {
        let tool = self.tool()?;
        let result = tool.run(&tool.command(arguments, COMMAND_TIMEOUT), cancel).await?;
        let result = tool.require(result, what)?;
        Ok(result.output_lines().map(str::to_owned).collect())
    }

    async fn has_container(
        &self,
        id: &InstanceId,
        all: bool,
        cancel: &CancellationToken,
    ) -> Result<bool, RuntimeError> {
        let names = self.container_names(all, cancel).await?;
        Ok(names.iter().any(|name| name == id.as_str()))
    }

    /// `--rm` usually got there first, so a container that is not there is fine. Its network goes last, as a container
    /// holds it.
    async fn remove_container(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        let tool = self.tool()?;
        let cancel = CancellationToken::new();
        let command = tool.command(["delete", "--force", id.as_str()], COMMAND_TIMEOUT);
        let result = tool.run(&command, &cancel).await?;
        if !says(&result, &["no such container", "not found"]) {
            tool.require(result, format!("container: removing container {id}"))?;
        }
        ContainerNetworks::new(tool).remove(id, &cancel).await
    }
}

/// Whether an image that `container` lists as `name` is the one that a container of `wanted` starts from.
fn is_image(name: &str, wanted: &str) -> bool {
    // A `:` before the last `/` is the port of a registry.
    let last = wanted.rsplit('/').next().unwrap_or(wanted);
    let has_tag = wanted.contains('@') || last.contains(':');
    name == wanted || (!has_tag && name.strip_suffix(":latest") == Some(wanted))
}

/// How long a command may take that only asks or changes something small.
const COMMAND_TIMEOUT: Duration = Duration::from_mins(2);

#[async_trait]
impl Runtime for AppleContainerRuntime {
    fn id(&self) -> RuntimeId {
        RuntimeId::AppleContainer
    }

    async fn health(&self) -> RuntimeHealth {
        self.check_health().await
    }

    async fn provision(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.provision_container(id, route, cancel).await
    }

    async fn await_ready(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError> {
        // Its container comes with its first step.
        if self.outside.of(id).is_none() {
            self.await_running(id, timeout, cancel).await?;
        }
        Ok(None)
    }

    async fn exec_registration(
        &self,
        id: &InstanceId,
        _ip: Option<&str>,
        script: Secret<String>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        match self.outside.of(id) {
            Some(outside) => outside.exec(&script, cancel).await,
            None => self.exec(id, script.expose(), timeout, cancel).await,
        }
    }

    async fn stream_exec(
        &self,
        id: &InstanceId,
        _ip: Option<&str>,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
        out: &dyn OutputSink,
    ) -> Result<(), RuntimeError> {
        if self.outside.of(id).is_some() {
            return Err(RuntimeError::StreamUnsupported);
        }
        self.stream(id, script, timeout, cancel, out).await
    }

    fn keeps_runner_outside(&self, id: &InstanceId) -> bool {
        self.outside.of(id).is_some()
    }

    async fn existing_instance_ids(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        let names = self.container_names(true, &CancellationToken::new()).await?;
        let ours = names
            .iter()
            .filter_map(|name| self.naming.existing_instance_id(name).ok());
        self.outside.and(ours.collect()).await
    }

    async fn usage(&self, cancel: &CancellationToken) -> Result<BTreeMap<InstanceId, ResourceUsage>, RuntimeError> {
        self.stats(cancel).await
    }

    /// Asks twice, because `container` names the running containers and all of them, not the state of each. A `--rm`
    /// container that exited is removed, so it is gone.
    async fn state(&self, id: &InstanceId) -> Result<InstanceState, RuntimeError> {
        if let Some(outside) = self.outside.of(id) {
            return Ok(outside.state().await);
        }
        let cancel = CancellationToken::new();
        if self.has_container(id, false, &cancel).await? {
            return Ok(InstanceState::Running);
        }
        let exists = self.has_container(id, true, &cancel).await?;
        Ok(if exists {
            InstanceState::Stopped
        } else {
            InstanceState::Gone
        })
    }

    async fn registration_script(&self, request: RegistrationRequest<'_>) -> Result<Secret<String>, RuntimeError> {
        let (id, route) = (request.instance, request.route);
        if route.outside_runner {
            return outside_registration(&request);
        }
        if route.cache_access() != CacheAccess::Off {
            return Err(Error::CacheUnsupported(id.clone()).into());
        }
        let pool = self.pool(route)?;
        let script = kinhin_bootstrap::registration_script(&request, RegistrationGuest::LinuxContainer)?;
        // A runner must not take a job before the daemon answers.
        let daemon = pool.docker.then_some(DOCKER_DAEMON);
        let builder = daemon.and((pool.platform == LinuxPlatform::Amd64).then_some(DOCKER_BUILDER));
        let parts = daemon.into_iter().chain(builder).chain([script.expose().as_str()]);
        Ok(Secret::new(parts.collect::<Vec<_>>().join("\n\n")))
    }

    async fn pools_without_image(&self) -> Result<BTreeSet<String>, RuntimeError> {
        let pools = &self.settings.named_pools;
        // Without named pools a missing image is an error of each start, which says how to make it.
        if pools.is_empty() {
            return Ok(BTreeSet::new());
        }
        let images: Vec<_> = pools.values().map(|pool| pool.image.as_str()).collect();
        let missing = self.missing_images(&images).await?;
        let missing = pools.iter().filter(|(_, pool)| missing.contains(&pool.image.as_str()));
        Ok(missing.map(|(name, _)| name.clone()).collect())
    }

    /// The networks of strict containers that are gone.
    async fn sweep_leftovers(&self, grace: Duration, now: Timestamp) -> Result<(), RuntimeError> {
        let naming = &self.naming;
        let sweep = OrphanSweep { naming, grace, now };
        let networks = ContainerNetworks::new(self.tool()?);
        let cancel = CancellationToken::new();
        networks.sweep(sweep, self.existing_instance_ids(), &cancel).await
    }

    async fn teardown(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        match self.outside.of(id) {
            Some(outside) => outside.teardown(self.remove_container(id)).await,
            None => self.remove_container(id).await,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // ImageInventory.ociUses
    #[test]
    fn an_image_without_a_tag_is_the_latest() {
        for (name, wanted, expected) in [
            ("ci", "ci", true),
            ("ci:latest", "ci", true),
            ("ci:1", "ci", false),
            ("ci:1", "ci:1", true),
            ("ci:1:latest", "ci:1", false),
            ("localhost:5000/ci:latest", "localhost:5000/ci", true),
            ("ci@sha256:0:latest", "ci@sha256:0", false),
        ] {
            assert_eq!(is_image(name, wanted), expected, "{name} for {wanted}");
        }
    }
}
