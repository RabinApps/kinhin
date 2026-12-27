//! Paths, state files, locks, processes, logging and credentials.
#![forbid(unsafe_code)]

pub mod clock;
pub mod command;
pub mod credentials;
mod error;
pub mod executable;
pub mod file_lock;
pub mod host;
pub mod log;
pub mod macos_helper;
pub mod os;
pub mod paths;
pub mod private_file;
pub mod redact;
pub mod runtime_guard;
pub mod state_file;
pub mod storage;
pub mod telemetry;
pub mod terminal;
mod timestamp;
#[cfg(unix)]
pub mod tree;
pub mod update;

pub use error::{Error, Warning};
