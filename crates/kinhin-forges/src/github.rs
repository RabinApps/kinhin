//! GitHub: github.com, Enterprise Server and the hosts of Enterprise Cloud with data residency (`*.ghe.com`). What a
//! token needs is in `docs/forges/github.md`.

mod client;
mod credentials;
mod demand;
mod forge;
mod models;
mod scale_set;
mod verify;

pub use client::GitHubClient;
pub use credentials::GitHubCredentials;
pub use forge::{GitHubForge, GitHubSettings};
pub use scale_set::{ScaleSetError, ScaleSetForge, ScaleSetSettings, ScaleSetTarget};
