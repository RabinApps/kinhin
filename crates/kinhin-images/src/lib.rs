//! Making the images that runners start from, and following newer versions of what they are made from. Ported from
//! `Sources/KinhinKit/Images`, for Docker; the images of Tart and Apple container are not here yet.
//!
//! [`DockerImages`] makes an image: it starts a scratch container from the base, installs the runner agents, the
//! toolchains and the user's own script, and commits it under the name the runners use. [`BakedImages`] remembers what
//! each was made from, and [`ImageUpdates`] asks the registry whether that is still the newest. Both engines read the
//! same file of records.
#![forbid(unsafe_code)]

mod agents;
mod bake;
mod base;
mod docker;
mod error;
mod inventory;
mod registry;
mod script;
mod store;
mod updates;
mod web;

pub use agents::RunnerFeeds;
pub use base::{BaseImage, DEFAULT_BASE_IMAGE, base_image_problem};
pub use docker::{DEFAULT_STEP_TIMEOUT, DockerBake, DockerImages};
pub use error::ImageError;
pub use inventory::{InstalledImage, Refusal, is_installed, plan_deletion, plan_prune};
pub use registry::Registry;
pub use store::{BakedImage, BakedImages};
pub use updates::{Candidate, ImageUpdates, UpdateStatus, docker_image_key};
