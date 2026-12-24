//! CI provider adapters.
//!
//! [`ForgeHttp`] holds what all of them share: one HTTP client with its timeouts and redirect rules, the retry policy, and
//! the redactor every error text goes through. [`gitea`] serves Gitea and Forgejo, [`github`] GitHub,
//! [`gitlab`] GitLab and [`buildkite`] Buildkite.
#![forbid(unsafe_code)]

pub mod buildkite;
mod cache;
mod error;
pub mod gitea;
pub mod github;
pub mod gitlab;
mod http;
mod json;
mod log_text;
mod repository;

pub use error::Error;
pub use http::{ForgeHttp, Pacer, Services, SystemPacer};
pub use json::JsonError;
pub use log_text::clean_log;
pub use repository::RepoRef;
