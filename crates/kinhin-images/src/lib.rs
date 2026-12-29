//! Making the images that runners start from, and following newer versions of what they are made from. Ported from
//! `Sources/KinhinKit/Images`, for Docker, Tart and Apple's `container`.
//!
//! [`DockerImages`] and [`TartImages`] make an image: they start a scratch container or VM from the base, install the
//! runner agents, the toolchains and the user's own script, and give it the name the runners use. [`AppleImages`] has
//! `container` build the same from a Dockerfile. [`BakedImages`] remembers what each was made from, and [`ImageUpdates`]
//! asks the registry whether that is still the newest. [`ProjectImages`] has the images that single projects need. Both engines read the same file of records.
#![forbid(unsafe_code)]

mod agents;
mod apple;
mod bake;
mod base;
mod docker;
mod error;
mod inventory;
mod linux;
mod project;
mod records;
mod registry;
mod script;
mod step;
mod store;
mod tart;
mod updates;
mod web;
mod windows;
mod workbench;

pub use agents::RunnerFeeds;
pub use apple::{AppleBake, AppleImages};
pub use base::{BaseImage, DEFAULT_BASE_IMAGE, DEFAULT_WINDOWS_BASE_IMAGE, base_image_problem};
pub use docker::{DEFAULT_STEP_TIMEOUT, DockerBake, DockerImages, entries as toolchain_entries};
pub use error::ImageError;
pub use inventory::{InstalledImage, Refusal, plan_deletion, plan_prune};
pub use kinhin_bootstrap::toolchains::{
    Installation, RunningGuest, installation, running_install_script, toolchain_helper, toolchain_summary,
};
pub use project::{
    CacheOwner, ImageCache, ProjectBake, ProjectImage, ProjectImageLimits, ProjectImages, StoredToolchains,
    is_project_key, plan_project_prune, project_image_base,
};
pub use registry::Registry;
pub use script::{find_script, read_script};
pub use store::{BakedImage, BakedImages};
pub use tart::{TartBake, TartBase, TartImages};
pub use updates::{Candidate, ImageUpdates, UpdateStatus, container_image_key, docker_image_key};
pub use workbench::Workbench;
