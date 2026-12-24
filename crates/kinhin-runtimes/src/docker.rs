//! Linux runner containers in Docker. Ported from `DockerRuntime.swift` and `LinuxContainerCLI.swift`.
//!
//! kinhin runs one container per job slot in whatever Docker the user has (Docker Desktop, `OrbStack`, colima, or Docker
//! Engine on Linux) and never starts, stops or configures it. Scripts run over `docker exec`: there is no SSH and no
//! address. On every host the containers are Linux ones, so paths inside them are Unix paths and paths of the host never
//! get in.
//!
//! Not here yet: the shared toolchain cache and runners that stay outside the container. An instance that asks for one of
//! them is refused.

mod exec;
mod health;
mod provision;
mod stats;
mod step;
mod versions;

pub use versions::DockerVersions;

use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::executable::{find, installer_directories};
use kinhin_domain::{
    CacheAccess, InstanceId, InstanceNaming, InstanceState, LinuxPlatform, OutputSink, RegistrationGuest,
    RegistrationRequest, RepoRoute, ResourceUsage, Runtime, RuntimeError, RuntimeHealth, RuntimeId, Secret,
    ShellResult,
};
use tokio_util::sync::CancellationToken;

use crate::firewall::HelperImage;
use crate::tool::{Tool, says};
use crate::{ContainerSandbox, Error, Host, Services};

/// The `docker:` settings this runtime uses.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DockerSettings {
    /// The Linux image with the runner agents. A route's image names a VM image and plays no part here.
    pub image: String,
    /// The CPUs of each container.
    pub cpus: u32,
    /// The memory of each container, in GB.
    pub memory_gb: u32,
    /// The architecture of the containers.
    pub platform: LinuxPlatform,
    /// `docker.runtime_sandbox`: the kernel strict containers run on; `None` for the host's.
    pub sandbox: Option<ContainerSandbox>,
    /// The `docker` command, when it is not to be looked for.
    pub binary: Option<PathBuf>,
    /// Gives a strict container the hardening and the firewall, but no refusal, on a host where all containers share one
    /// VM. Only for a `shared` task, whose user accepted the shared kernel.
    pub accepts_shared_kernel: bool,
}

impl DockerSettings {
    /// The defaults: 2 CPUs, 4 GB, the host's kernel.
    #[must_use]
    pub fn new(image: impl Into<String>, platform: LinuxPlatform) -> Self {
        Self {
            image: image.into(),
            cpus: 2,
            memory_gb: 4,
            platform,
            sandbox: None,
            binary: None,
            accepts_shared_kernel: false,
        }
    }
}

/// The Docker runtime.
pub struct DockerRuntime {
    settings: DockerSettings,
    naming: InstanceNaming,
    host: Host,
    services: Services,
    firewall: HelperImage,
    /// Whether the `docker` at this path is Podman's stand-in, once it said so. A daemon that stays down then costs one
    /// question, not one for every health check. Held only to copy the answer in or out.
    podman: Mutex<Option<(PathBuf, bool)>>,
}

impl DockerRuntime {
    /// A runtime whose instances `naming` tells from other containers.
    #[must_use]
    pub const fn new(settings: DockerSettings, naming: InstanceNaming, host: Host, services: Services) -> Self {
        Self {
            settings,
            naming,
            host,
            services,
            firewall: HelperImage::new(),
            podman: Mutex::new(None),
        }
    }

    /// Where the `docker` command is, if it is installed. Looked up at every use, so a Docker installed later is found.
    #[must_use]
    pub fn binary(&self) -> Option<PathBuf> {
        let extra = installer_directories("docker", &self.host.home);
        self.find("docker", self.settings.binary.as_deref(), &extra)
    }

    /// The versions of what runs the containers, and the known escapes they have. `None` when the daemon does not name
    /// them in a form kinhin knows.
    ///
    /// # Errors
    /// When the daemon cannot be asked.
    pub async fn versions(&self) -> Result<Option<DockerVersions>, RuntimeError> {
        DockerVersions::ask(&self.tool()?).await
    }

    fn find(&self, name: &str, configured: Option<&Path>, extra: &[PathBuf]) -> Option<PathBuf> {
        find(&*self.host.files, name, configured, self.host.path.as_deref(), extra)
    }

    /// The `docker` command, for what is not about instances, such as images.
    ///
    /// # Errors
    /// When Docker is not installed.
    pub fn tool(&self) -> Result<Tool, RuntimeError> {
        let missing = Error::NotInstalled {
            title: "Docker",
            binary: "docker",
        };
        let program = self.binary().ok_or(missing)?;
        Ok(Tool::new(program, self.services.clone()))
    }

    /// The names of the containers, also of those that are not kinhin's: the running ones, or `all`.
    async fn container_names(&self, all: bool, cancel: &CancellationToken) -> Result<Vec<String>, RuntimeError> {
        let tool = self.tool()?;
        let all = all.then_some("--all");
        let arguments = ["ps"].into_iter().chain(all).chain(["--format", "{{.Names}}"]);
        let result = tool.run(&tool.command(arguments, COMMAND_TIMEOUT), cancel).await?;
        let result = tool.require(result, "docker: listing containers")?;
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
}

fn outside_runner(id: &InstanceId, reason: &'static str) -> RuntimeError {
    let instance = id.clone();
    Error::OutsideRunner { instance, reason }.into()
}

/// How long a command may take that only asks or changes something small.
const COMMAND_TIMEOUT: Duration = Duration::from_mins(2);

#[async_trait]
impl Runtime for DockerRuntime {
    fn id(&self) -> RuntimeId {
        RuntimeId::Docker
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
        self.await_running(id, timeout, cancel).await?;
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
        self.exec(id, script.expose(), timeout, cancel).await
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
        self.stream(id, script, timeout, cancel, out).await
    }

    async fn existing_instance_ids(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        let names = self.container_names(true, &CancellationToken::new()).await?;
        let ours = names
            .iter()
            .filter_map(|name| self.naming.existing_instance_id(name).ok());
        Ok(ours.collect())
    }

    async fn usage(&self, cancel: &CancellationToken) -> Result<BTreeMap<InstanceId, ResourceUsage>, RuntimeError> {
        self.stats(cancel).await
    }

    /// Asks twice, because Docker names the running containers and all of them, not the state of each. A `--rm` container
    /// that exited is removed, so it is gone.
    async fn state(&self, id: &InstanceId) -> Result<InstanceState, RuntimeError> {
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
            return Err(outside_runner(id, "no script registers it"));
        }
        if route.cache_access() != CacheAccess::Off {
            return Err(Error::CacheUnsupported(id.clone()).into());
        }
        Ok(kinhin_bootstrap::registration_script(
            &request,
            RegistrationGuest::LinuxContainer,
        )?)
    }

    /// `--rm` usually got there first, so a container that is not there is fine.
    async fn teardown(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        let tool = self.tool()?;
        let command = tool.command(["rm", "--force", id.as_str()], COMMAND_TIMEOUT);
        let result = tool.run(&command, &CancellationToken::new()).await?;
        if says(&result, &["no such container", "not found"]) {
            return Ok(());
        }
        tool.require(result, format!("docker: removing container {id}"))?;
        Ok(())
    }
}
