//! The scaling decision, as the fleet sees it. Each file ports the Swift tests that its first line names.
#![cfg(test)]

mod borrow;
mod container_pools;
mod density;
mod fleets;
mod macos_vms;
mod members;
mod min_idle;
mod on_demand;
mod pins;
mod properties;
mod queue;
mod retiring;
mod room;
mod support;
mod warm_pool;
