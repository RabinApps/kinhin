//! `kinhin video`: a narrated video of a project, from a file in its `.kinhin/videos/`. Ported from
//! `Sources/KinhinKit/Video`.
//!
//! The video image does the work (`video/` in this repository, a Node tool with Chromium and ffmpeg). Here is what goes
//! around it: which videos a project has, the container that builds one, the pipeline files that do so in CI, and music.

mod ci;
mod error;
mod fleet;
mod image;
pub mod music;
mod pipelines;
mod plan;
mod projects;
mod runner;
mod starter;
mod themes;
mod watcher;

pub use ci::CiSystem;
pub use error::VideoError;
pub use fleet::FleetBuild;
pub use image::{IMAGE_VARIABLE, video_image};
pub use pipelines::{PipelineFiles, WORKFLOW_PATH, manual_run_hint, write_pipeline};
pub use plan::{BuildOptions, VideoRuntime};
pub use projects::{FOLDER, Repository};
pub use runner::{FindTool, OnVideoEvent, Plan, VideoEvent, VideoRunner};
pub use starter::write_starter;
pub use themes::{BUILT_IN_THEMES, BuiltInTheme, own_themes, write_theme};
pub use watcher::{Changes, Snapshot, WatchPace, wait_for_change};
