//! GitLab: gitlab.com and self-managed servers from release 16. What a token needs is in `docs/forges/gitlab.md`.

mod client;
mod credentials;
mod forge;
mod memory;
mod models;

pub use client::GitLabClient;
pub use credentials::GitLabCredentials;
pub use forge::{GitLabForge, GitLabSettings};
