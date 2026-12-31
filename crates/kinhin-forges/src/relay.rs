//! Kinhin Relay: this machine as one of Relay's machines. Relay sends it GitHub Actions jobs over a WebSocket that kinhin
//! keeps open. Ported from `Forges/Relay/` of pull request 200, which speaks version 2 of the machine protocol
//! (`Tests/RelayContract`).
//!
//! [`DeviceSignIn`] enrols the machine and gets its token. [`RelayListener`] holds the connection, queues the runs that
//! come and reports how they end. [`RelayForge`] is what the fleet sees of both. [`RelayMachine`] reads and changes what the
//! server knows about the machine.

mod client;
mod error;
mod forge;
mod frames;
mod listener;
mod machine;
mod pools;
mod runs;
mod server;
mod sign_in;
mod socket;
mod usage;
mod version;

pub use error::RelayError;
pub use forge::{RelayForge, RelayForgeSettings};
pub use frames::{FinishedRun, Run, RunJob, Waiting, WaitingJob};
pub use listener::{RelayListener, RelaySettings, RelaySnapshot, SaveToken};
pub use machine::{
    JobsQuery, MachineSettings, MachineWorkspaces, RelayMachine, SettingsChange, Sharing, Workspace, WorkspacesMachine,
};
pub use pools::{Disk, FleetFacts, PoolFacts, runner_version};
pub use server::{RelayCredentials, RelayServer};
pub use sign_in::{DeviceSignIn, PendingSignIn, SignedIn};
