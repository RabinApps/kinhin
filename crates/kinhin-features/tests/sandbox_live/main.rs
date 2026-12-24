//! Hostile tasks in the real sandbox of a Linux host, through the real executor. `scripts/rust/sandbox-test.sh` runs them
//! as an ordinary user; without it they are left out.
//!
//! They only go for decoys that they made themselves. Each attack runs outside the sandbox first, where it has to work: one
//! that never could proves nothing. `SandboxLinuxHostileLiveTests.swift`.
#![cfg(test)]
#![cfg(target_os = "linux")]

mod attacks;
mod failures;
mod lifetime;
mod network;
mod world;
