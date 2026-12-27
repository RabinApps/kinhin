//! What only a Linux host can do: hold the runner in with bubblewrap and Landlock, give it a
//! disk with `fuse2fs`, and tell all processes from `/proc`. Everything that decides
//! is in the modules above this one.

pub mod cage;
pub mod confine;
pub(crate) mod empty;
pub mod machine;
pub mod processes;
pub mod volume;
