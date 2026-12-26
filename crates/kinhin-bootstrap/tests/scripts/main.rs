//! The whole scripts, compared with what Swift builds and run in a real shell.
//!
//! Nothing here writes `tests/golden/`. Those files are the text of the Swift engine: the ones for Azure
//! DevOps and Bitbucket in containers were written by running it, the others were worked out from the string literals in
//! `Sources/KinhinKit/Images/RunnerBootstrap/`. So a difference is a mistake here until Swift changes. The exceptions are
//! `tart-before-two-strict` and `tart-remove-runner`: they fail in more cases than Swift's, so they are Rust's own.
#![expect(clippy::expect_used, clippy::unwrap_used, reason = "helpers of these tests")]

mod golden;
mod host;
mod request;
#[cfg(unix)]
mod shell;
mod tart;
mod vm_image;
mod windows;
