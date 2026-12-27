//! Runners that stay outside the guest, and what their steps run in: how `isolation: strict` serves Bitbucket, whose
//! runner credential is good for more than one job.
//!
//! One helper process for each instance starts Atlassian's runner in a sandbox and answers the `tart` and `sshpass` that
//! the runner calls. Each step gets a fresh guest. The credential never enters one.
//!
//! What is behind the runner is hostile: a step can write into the folders that the runner reads afterwards. So every
//! message has a limit and a deadline, every request is one of a short list, and every path is checked where it is used.
//!
//! The rules are plain code for every system. What runs them is in `unix`. What holds a runner in and gives it a disk is in
//! `linux`, whose steps run in Docker containers, and in `mac`, whose steps run in VMs of Tart or in Apple containers.
#![forbid(unsafe_code)]

pub mod address;
pub mod apple;
pub mod broker;
pub mod bubblewrap;
pub mod confinement;
pub mod credential;
pub mod disk;
pub mod docker;
pub mod elf;
mod error;
pub mod frame;
pub mod front_end;
pub mod guest;
pub mod layout;
#[cfg(target_os = "linux")]
pub mod linux;
#[cfg(unix)]
pub mod mac;
pub mod mount_table;
pub mod prerequisite;
pub mod process_table;
pub mod program;
pub mod relay;
pub mod request;
pub mod seatbelt;
pub mod shims;
pub mod spec;
pub mod step;
pub mod systemd;
pub mod tart;
pub mod text;
pub mod tunnel;
#[cfg(unix)]
pub mod unix;

pub use error::Error;
