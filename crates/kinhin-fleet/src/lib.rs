//! The engine: reconcile, lifecycle and adoption.
//!
//! This is the first slice of the port: Docker containers that serve Gitea and Forgejo accounts on Linux. A config that
//! asks for more is refused by [`Settings::new`], which names each setting. [`Engine`] is the handle.
#![forbid(unsafe_code)]

mod accounts;
mod adopt;
mod board;
mod connect;
mod engine;
mod error;
mod fleet;
mod isolation;
mod lifecycle;
mod lock;
mod now;
mod observe;
mod one_job;
mod pacer;
mod parts;
mod reconcile;
mod runners;
mod settings;
mod status;
mod store;
mod sweep;
mod teardown;

pub use connect::{GiteaConnector, TokenSource};
pub use engine::Engine;
pub use error::{ConnectError, EngineError, StartError};
pub use parts::{ForgeConnector, Parts, Timings};
pub use settings::{AccountSettings, Settings, Unsupported};
pub use status::{Alert, AttachedForge, FleetStatus, QueuedJob};
