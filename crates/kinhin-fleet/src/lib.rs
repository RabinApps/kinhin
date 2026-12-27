//! The engine: reconcile, lifecycle, adoption and healing.
//!
//! So far it serves every forge with Linux containers in Docker, on a Mac also with Apple containers and the VMs of Tart,
//! and GitHub, Gitea and Forgejo also with runners on the machine itself. Bitbucket with `isolation: strict` only in a trial, see `StepPairings`.
//! A config that asks for more is refused by [`Settings::new`], which names each setting. [`Engine`] is the handle.
#![forbid(unsafe_code)]

mod accounts;
mod adopt;
mod board;
mod connect;
mod engine;
mod error;
mod eta;
mod fleet;
pub mod healing;
mod hold;
mod image_updates;
mod isolation;
mod jobs;
mod lifecycle;
mod listening;
mod live_log;
mod lock;
mod now;
mod observe;
mod one_job;
mod pacer;
mod parts;
mod pins;
mod pipeline;
mod project_files;
mod project_images;
mod reconcile;
mod refusals;
mod run_stamp;
mod runners;
mod settings;
mod slots;
mod status;
mod store;
mod sweep;
mod teardown;
mod telemetry;
mod usage;
mod warm;

pub use connect::{HttpConnector, TokenSource};
pub use engine::Engine;
pub use error::{ActionError, ConnectError, EngineError, StartError};
pub use eta::{EtaError, EtaStatus, StoreError};
pub use hold::DrainHold;
pub use image_updates::ImageSource;
pub use parts::{ForgeConnector, Parts, Timings};
pub use project_images::ProjectBuild;
pub use refusals::{RefusalCode, RefusedAccount, StrictRefusals, is_one_job_unenforced};
pub use run_stamp::RunStamp;
pub use settings::labels::{of_container as container_labels, of_docker as docker_labels, of_tart as tart_labels};
pub use settings::{AccountSettings, PoolLabels, PoolWithoutRoom, RuntimePlace, Settings, Unsupported};
pub use status::{Alert, AttachedForge, FleetStatus, QueuedJob};
pub use usage::Usage;
