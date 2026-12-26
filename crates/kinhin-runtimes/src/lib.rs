//! Tart, Apple container, Docker and host runtimes.
//!
//! Every runtime implements [`kinhin_domain::Runtime`] on top of a command line tool, which it runs through a
//! [`CommandRunner`](kinhin_core::command::CommandRunner). The host has no such tool: there a process of kinhin's own
//! command looks after each runner agent.
#![forbid(unsafe_code)]

mod apple;
mod containers;
mod docker;
mod error;
mod firewall;
mod hardening;
mod host;
mod host_mode;
mod hyperv;
mod ledger;
mod networks;
mod outside;
mod powershell;
mod sandbox;
mod tart;
mod tool;
mod toolchain_cache;

pub use apple::{AppleContainerRuntime, ApplePool, AppleSettings, ContainerStart, strict_refusal};
pub use containers::{Container, ContainerTool, ContainersError, CpuMeter};
pub use docker::{DockerRuntime, DockerSettings, DockerVersions, WINDOWS_CONTAINERS_NOT_STRICT};
pub use error::Error;
pub use firewall::{build_failure, firewall_image, firewall_init_image};
pub use host::{Host, HostInterface, system_interfaces};
#[cfg(windows)]
pub use host_mode::end_all_with_this_process;
pub use host_mode::{
    ArchiveError, HOST_GUEST_JOBS, HOST_OUTPUT, HOST_OUTPUT_AGAIN, HOST_SUPERVISOR_ARGUMENT, HostAgent,
    HostAgentInstaller, HostAgentSource, HostRuntime, HostSettings, InstallError, Installed, agent_folder,
    supervise_host_runner,
};
pub use hyperv::{GuestAccount, GuestPassword, HYPERV_NOT_STRICT, HyperVMachines, HyperVSettings, NewDisk};
pub use ledger::{
    Blockage, FLEET_TICKET_PREFIX, InstanceLedger, Lease, LedgerError, MAC_OS_VM_LIMIT, Occupant, SlotLimits,
    TASK_INSTANCE_PREFIX, Ticket,
};
pub use networks::{ContainerNetworks, OrphanSweep};
pub use outside::{OutsidePlan, OutsideRunning, OutsideSteps, ends_step};
pub use powershell::powershell;
pub use sandbox::ContainerSandbox;
pub use tart::{
    ImageWork, Launch, Launched, Launcher, NetworkOverlap, Outcome, OwnerExecError, SwapGate, SystemLauncher,
    TART_INSTALL_COMMAND, TartImage, TartRuntime, TartServices, TartSettings, VmSource,
};
pub use tool::{Services, Tool};
pub use toolchain_cache::{CacheBounds, CachePrune, ToolchainCache};
