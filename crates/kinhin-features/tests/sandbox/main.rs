//! The sandbox of tasks, with programs that only pretend. `tests/sandbox_live` attacks the real one.
#![cfg(test)]

mod executor;
mod policy;
mod programs;
mod rig;
mod status;
