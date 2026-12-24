//! GitHub runner scale sets: GitHub hands out the jobs itself, over a connection that kinhin keeps open, instead of being
//! asked which jobs wait. Ported from `GitHubScaleSet*.swift` and checked against GitHub's own client
//! (`github.com/actions/scaleset`).
//!
//! [`ScaleSetForge`] is the forge of such an account. A listener for each scale set holds a session, asks for messages and
//! acquires the jobs they offer, but never more than the fleet has runners for.

mod endpoint;
mod error;
mod failures;
mod forge;
mod jobs;
mod listener;
mod models;
mod service;
mod store;

pub use error::ScaleSetError;
pub use forge::{ScaleSetForge, ScaleSetSettings, ScaleSetTarget};
