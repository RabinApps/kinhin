//! Bitbucket Cloud Pipelines, which is hosted only. What a token needs is in `docs/forges/bitbucket.md`.
//!
//! Bitbucket lets a token send about 1000 requests an hour, and says nowhere which steps wait for a runner or which runner
//! has one. So one read of the pipelines, one request for each repository and one more for each that is under way, answers
//! every question for a while.

mod client;
mod credentials;
mod forge;
mod guest_log;
mod history;
mod labels;
mod models;
mod pipelines_file;

pub use client::BitbucketClient;
pub use credentials::BitbucketCredentials;
pub use forge::{BitbucketForge, BitbucketSettings};
pub use kinhin_bootstrap::bitbucket_guest_platform;
