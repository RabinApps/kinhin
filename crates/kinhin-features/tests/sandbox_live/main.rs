//! Hostile tasks in the real sandbox of this machine, through the real executor. `scripts/rust/sandbox-test.sh` runs them
//! on Linux as an ordinary user, and `scripts/rust/sandbox-mac-test.sh` on a Mac; without one they are left out.
//!
//! They only go for decoys that they made themselves. Each attack runs outside the sandbox first, where it has to work: one
//! that never could proves nothing. `SandboxLinuxHostileLiveTests.swift`.
#![cfg(test)]
#![cfg(any(target_os = "linux", target_os = "macos"))]

#[cfg(target_os = "linux")]
mod attacks;
#[cfg(target_os = "linux")]
mod failures;
#[cfg(target_os = "linux")]
mod lifetime;
#[cfg(target_os = "macos")]
mod mac;
#[cfg(target_os = "linux")]
mod network;
#[cfg_attr(target_os = "macos", allow(dead_code, reason = "the tests for Linux use more of it"))]
mod world;
