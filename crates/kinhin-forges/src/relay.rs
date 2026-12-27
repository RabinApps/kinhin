//! Kinhin Relay: this machine as one of Relay's machines. Relay sends it GitHub Actions jobs over a WebSocket that kinhin
//! keeps open. Ported from `Forges/Relay/` of pull request 200, which speaks version 2 of the machine protocol
//! (`Tests/RelayContract`).
//!
//! [`DeviceSignIn`] enrols the machine and gets its token. [`RelayListener`] holds the connection, queues the runs that
//! come and reports how they end. No forge uses either yet: the account type, the engine's part and the commands follow.

mod client;
mod error;
mod frames;
mod listener;
mod pools;
mod runs;
mod server;
mod sign_in;
mod socket;
mod usage;
mod version;

pub use error::RelayError;
pub use frames::{FinishedRun, Run, RunJob, Waiting, WaitingJob};
pub use listener::{RelayListener, RelaySettings, RelaySnapshot, SaveToken};
pub use pools::{Disk, FleetFacts, PoolFacts};
pub use server::{RelayCredentials, RelayServer};
pub use sign_in::{DeviceSignIn, PendingSignIn, SignedIn};
