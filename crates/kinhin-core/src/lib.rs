//! Paths, state files, locks, processes, logging and credentials.
#![forbid(unsafe_code)]

pub mod clock;
pub mod command;
mod error;
pub mod executable;
pub mod file_lock;
pub mod os;
pub mod paths;
pub mod private_file;
pub mod redact;
pub mod state_file;
mod timestamp;

pub use error::{Error, Warning};
