//! Tart, Apple container, Docker and host runtimes. Docker is ported; the others are not yet.
//!
//! Every runtime implements [`kinhin_domain::Runtime`] on top of a command line tool, which it runs through a
//! [`CommandRunner`](kinhin_core::command::CommandRunner).
#![forbid(unsafe_code)]

mod docker;
mod error;
mod firewall;
mod hardening;
mod host;
mod ledger;
mod networks;
mod sandbox;
mod tool;

pub use docker::{DockerRuntime, DockerSettings, DockerVersions};
pub use error::Error;
pub use host::{Host, HostInterface, system_interfaces};
pub use ledger::{
    Blockage, FLEET_TICKET_PREFIX, InstanceLedger, Lease, LedgerError, MAC_OS_VM_LIMIT, Occupant, SlotLimits,
    TASK_INSTANCE_PREFIX, Ticket,
};
pub use networks::{ContainerNetworks, OrphanSweep};
pub use sandbox::ContainerSandbox;
pub use tool::{Services, Tool};
