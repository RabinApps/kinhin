//! Real jobs: the real binary, a real server and a real Docker. `scripts/rust/live-test.sh` makes the server and the
//! runner image, runs this and removes everything. Without it nothing here runs.
//!
//! Each scenario has a host, a repository and names for its containers of its own, so two can run at once. The one that
//! stops the server runs alone.
#![cfg(test)]
#![cfg(unix)]

mod disk;
mod docker;
mod host;
mod long;
mod machine;
mod scenarios;
mod server;
mod telemetry;
