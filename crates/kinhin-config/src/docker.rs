//! `docker:`: Linux runners in Docker containers.

use kinhin_domain::{LinuxPlatform, ToolchainsConfig};

use crate::catalog::ToolchainPlatform;
use crate::containers::platform;
use crate::error::Result;
use crate::value::{Choice, at_least, find, script, unknown_name};
use crate::{oci, toolchains, written};

/// `docker:`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Docker {
    /// `docker.image`: what each container runs.
    pub image: String,
    /// `docker.base_image`: what `image` is made from, or `None` for the default one.
    pub base_image: Option<String>,
    /// `docker.cpus`: the CPUs of each container.
    pub cpus: i64,
    /// `docker.memory_gb`: the memory of each container in GB.
    pub memory_gb: i64,
    /// `docker.disk_gb`: the disk a container is expected to need, or `None` for the usual.
    pub disk_gb: Option<i64>,
    /// `docker.max_slots`: the most containers at once.
    pub max_slots: i64,
    /// `docker.min_idle`: idle runners to keep.
    pub min_idle: i64,
    /// `docker.platform`: the architecture of the containers.
    pub platform: LinuxPlatform,
    /// `docker.fleet_labels`: the runners also have the labels of the fleet, except `macos`.
    pub fleet_labels: bool,
    /// `docker.enabled`: it takes jobs.
    pub enabled: bool,
    /// `docker.provision_script`: a script to run in the image when it is prepared.
    pub provision_script: Option<String>,
    /// `docker.toolchains`: what is installed in the image.
    pub toolchains: Option<ToolchainsConfig>,
    /// `docker.runtime_sandbox`: the kernel strict containers run on, or `None` for the host's.
    pub runtime_sandbox: Option<ContainerSandbox>,
}

choice! {
    /// A kernel of their own for containers, between their jobs and that of the host.
    pub enum ContainerSandbox {
        /// gVisor.
        Gvisor = "gvisor",
    }
}

/// Reads `docker:`. `native` is the architecture of the host.
pub(crate) fn read(written: &written::Docker, native: LinuxPlatform) -> Result<Docker> {
    let image = written.image.as_deref().unwrap_or_default();
    if image.is_empty() {
        invalid!("docker.image must not be empty (a Linux OCI image baked with runner agents)");
    }
    let image = oci::runner_image(image, "docker.image")?;
    let cpus = at_least(written.cpus, 1, "docker.cpus", "")?.unwrap_or(2);
    let memory_gb = at_least(written.memory_gb, 1, "docker.memory_gb", "")?.unwrap_or(4);
    let max_slots = at_least(written.max_slots, 1, "docker.max_slots", "")?.unwrap_or(8);
    let min_idle = at_least(written.min_idle, 0, "docker.min_idle", "")?.unwrap_or(0);
    if min_idle > max_slots {
        invalid!("docker.min_idle ({min_idle}) must be <= docker.max_slots ({max_slots})");
    }
    let base_image = oci::base_image(written.base_image.as_deref(), "docker.base_image")?;
    let platform = platform(written.platform.as_deref(), "docker.platform")?.unwrap_or(native);
    let provision_script = script(written.provision_script.as_deref(), "docker.provision_script")?;
    let linux = ToolchainPlatform::Linux;
    let toolchains = toolchains::read_target(written.toolchains.as_ref(), "docker.toolchains", linux)?;
    Ok(Docker {
        image,
        base_image,
        cpus,
        memory_gb,
        max_slots,
        min_idle,
        platform,
        fleet_labels: written.fleet_labels.unwrap_or(true),
        enabled: written.enabled.unwrap_or(true),
        provision_script,
        toolchains,
        runtime_sandbox: sandbox(written.runtime_sandbox.as_deref())?,
        disk_gb: at_least(written.disk_gb, 1, "docker.disk_gb", "")?,
    })
}

fn sandbox(raw: Option<&str>) -> Result<Option<ContainerSandbox>> {
    let Some(raw) = raw else { return Ok(None) };
    let sandbox = find(&raw.to_lowercase());
    if sandbox.is_none() {
        let known = ContainerSandbox::CASES.iter().map(|(_, name)| *name);
        return Err(unknown_name(raw, "docker.runtime_sandbox", known));
    }
    Ok(sandbox)
}
