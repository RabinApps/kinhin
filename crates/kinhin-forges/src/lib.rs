//! CI provider adapters.
//!
//! [`ForgeHttp`] holds what all of them share: one HTTP client with its timeouts and redirect rules, the retry policy, and
//! the redactor every error text goes through. [`gitea`] serves Gitea and Forgejo.
#![forbid(unsafe_code)]

mod error;
pub mod gitea;
mod http;
mod json;
mod repository;

pub use error::Error;
pub use http::{ForgeHttp, Pacer, Services, SystemPacer};
pub use json::JsonError;
pub use repository::RepoRef;
