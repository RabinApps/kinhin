//! The whole scripts, compared with what Swift builds and run in a real shell.
//!
//! Nothing here writes `tests/golden/`. Those files were worked out from the string literals in
//! `Sources/KinhinKit/Images/RunnerBootstrap/`, not from this crate, so a difference is a mistake here until Swift
//! changes.
#![expect(clippy::expect_used, clippy::unwrap_used, reason = "helpers of these tests")]

mod golden;
mod host;
mod request;
#[cfg(unix)]
mod shell;
