//! `vm:`, and the other keys about how a runner VM starts and what its users may do.

use crate::error::Result;
use crate::value::{at_least, script, within};
use crate::written;

/// `vm:`: the size of each runner VM.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Vm {
    /// `vm.cpu`: virtual CPUs.
    pub cpu: i64,
    /// `vm.memory_gb`: memory in GB.
    pub memory_gb: i64,
    /// `vm.ephemeral`: the VM is deleted after its job.
    pub ephemeral: bool,
    /// `vm.disk_gb`: the size its disk grows to, or `None` for the size of the image's.
    pub disk_gb: Option<i64>,
}

impl Default for Vm {
    fn default() -> Self {
        Self {
            cpu: 4,
            memory_gb: 8,
            ephemeral: true,
            disk_gb: None,
        }
    }
}

pub(crate) fn read(written: Option<&written::Vm>) -> Result<Vm> {
    let default = Vm::default();
    let Some(written) = written else { return Ok(default) };
    let cpu = at_least(written.cpu, 1, "vm.cpu", "")?;
    let memory_gb = at_least(written.memory_gb, 2, "vm.memory_gb", "")?;
    Ok(Vm {
        cpu: cpu.unwrap_or(default.cpu),
        memory_gb: memory_gb.unwrap_or(default.memory_gb),
        ephemeral: written.ephemeral.unwrap_or(default.ephemeral),
        disk_gb: at_least(written.disk_gb, 1, "vm.disk_gb", "")?,
    })
}

/// How an instance starts, and what the users of its runners may do.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Guest {
    /// `vm_boot_timeout`: seconds a VM may take to boot and register.
    pub boot_timeout: i64,
    /// `disk_gb`: the disk an instance is expected to need, which is `vm.disk_gb` when left out. It resizes nothing.
    pub disk_gb: Option<i64>,
    /// `tart_path`: where the `tart` command is, when it is not on the path.
    pub tart_path: Option<String>,
    /// `tart_softnet`: a VM reaches the internet only. Always on with `isolation: strict`.
    pub softnet: bool,
    /// `runner_user_sudo`: the runners that share a VM may use `sudo`.
    pub runner_user_sudo: bool,
    /// `runner_sandbox`: each runner of a Linux guest that is not strict gets a sandbox.
    pub runner_sandbox: bool,
    /// `provision_script`: a script to run in the image when it is prepared.
    pub provision_script: Option<String>,
}

impl Default for Guest {
    fn default() -> Self {
        Self {
            boot_timeout: 300,
            disk_gb: None,
            tart_path: None,
            softnet: false,
            runner_user_sudo: false,
            runner_sandbox: false,
            provision_script: None,
        }
    }
}

/// Reads the [`Guest`] keys. `is_strict`: the fleet has `isolation: strict`.
pub(crate) fn read_guest(written: &written::Config, vm: &Vm, is_strict: bool) -> Result<Guest> {
    let boot_timeout = within(written.vm_boot_timeout, &(30..=3600), "vm_boot_timeout", " seconds")?;
    Ok(Guest {
        boot_timeout: boot_timeout.unwrap_or(Guest::default().boot_timeout),
        disk_gb: at_least(written.disk_gb, 0, "disk_gb", "")?.or(vm.disk_gb),
        tart_path: written.tart_path.clone(),
        softnet: is_strict || written.tart_softnet.unwrap_or(false),
        runner_user_sudo: written.runner_user_sudo.unwrap_or(false),
        runner_sandbox: written.runner_sandbox.unwrap_or(false),
        provision_script: script(written.provision_script.as_deref(), "provision_script")?,
    })
}

/// `reserve:`: what the host keeps for itself.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Reserve {
    /// `reserve.cpu`: CPU cores.
    pub cpu: i64,
    /// `reserve.memory_gb`: memory in GB.
    pub memory_gb: i64,
    /// `reserve.disk_gb`: free disk in GB.
    pub disk_gb: i64,
}

impl Default for Reserve {
    fn default() -> Self {
        Self {
            cpu: 2,
            memory_gb: 4,
            disk_gb: 10,
        }
    }
}

pub(crate) fn read_reserve(written: Option<&written::Reserve>) -> Result<Reserve> {
    let default = Reserve::default();
    let Some(written) = written else { return Ok(default) };
    Ok(Reserve {
        cpu: at_least(written.cpu, 0, "reserve.cpu", "")?.unwrap_or(default.cpu),
        memory_gb: at_least(written.memory_gb, 0, "reserve.memory_gb", "")?.unwrap_or(default.memory_gb),
        disk_gb: at_least(written.disk_gb, 0, "reserve.disk_gb", "")?.unwrap_or(default.disk_gb),
    })
}
