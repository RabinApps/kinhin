//! The sandbox of tasks, with programs that only pretend. `tests/sandbox_live` attacks the real one.
#![cfg(test)]

mod executor;
#[cfg(unix)]
mod fake_mac;
mod mac;
mod policy;
mod programs;
mod rig;
mod status;
#[cfg(unix)]
mod user_runs;
#[cfg(unix)]
mod users;
