//! Gitea and Forgejo. Forgejo serves the same API, apart from its queue of waiting jobs; the account says which of the two
//! the server is, never its host name. What each release offers is in `docs/forges/gitea.md`.

mod busy;
mod client;
mod credentials;
mod forge;
mod models;
mod server_support;

pub use client::GiteaClient;
pub use credentials::{GiteaCredentials, GiteaServer};
pub use forge::{GiteaForge, GiteaSettings};
