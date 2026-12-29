//! The RPC server, its client and the daemon lock, through the crate's public interface.
#![cfg(test)]

mod calls;
mod client;
mod containers;
mod doorway;
mod library;
mod limits;
mod lock;
mod relay;
mod running;
mod shutdown;
#[cfg(unix)]
mod socket;
mod support;
#[cfg(windows)]
mod windows;
mod wire;
