//! CI provider adapters.
//!
//! [`ForgeHttp`] holds what all of them share: one HTTP client with its timeouts and redirect rules, the retry policy, and
//! the redactor every error text goes through. [`gitea`] serves Gitea and Forgejo, [`github`] GitHub,
//! [`gitlab`] GitLab, [`buildkite`] Buildkite, [`azure_devops`] Azure DevOps and [`bitbucket`] Bitbucket. [`relay`] is the
//! connection to Kinhin Relay, which no account can use yet.
#![forbid(unsafe_code)]

pub mod azure_devops;
pub mod bitbucket;
pub mod buildkite;
mod cache;
mod error;
pub mod gitea;
pub mod github;
pub mod gitlab;
mod history;
mod http;
mod json;
mod log_text;
pub mod relay;
mod repository;

pub use error::Error;
pub use http::{ForgeHttp, Pacer, Services, SystemPacer};
pub use json::JsonError;
pub use log_text::clean_log;
pub use repository::RepoRef;
