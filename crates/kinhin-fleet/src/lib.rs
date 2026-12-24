//! The engine: reconcile, lifecycle, adoption and healing.
//!
//! So far it serves GitHub, Gitea and Forgejo accounts with Linux containers in Docker, and the last two also with
//! runners on the machine itself.
//! A config that asks for more is refused by [`Settings::new`], which names each setting. [`Engine`] is the handle.
#![forbid(unsafe_code)]

mod accounts;
mod adopt;
mod board;
mod connect;
mod engine;
mod error;
mod fleet;
pub mod healing;
mod hold;
mod isolation;
mod lifecycle;
mod live_log;
mod lock;
mod now;
mod observe;
mod one_job;
mod pacer;
mod parts;
mod pins;
mod pipeline;
mod reconcile;
mod run_stamp;
mod runners;
mod settings;
mod status;
mod store;
mod sweep;
mod teardown;

pub use connect::{HttpConnector, TokenSource};
pub use engine::Engine;
pub use error::{ActionError, ConnectError, EngineError, StartError};
pub use parts::{ForgeConnector, Parts, Timings};
pub use run_stamp::RunStamp;
pub use settings::{AccountSettings, Settings, Unsupported};
pub use status::{Alert, AttachedForge, FleetStatus, QueuedJob};
