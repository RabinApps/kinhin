//! Azure Pipelines agent pools, on Azure DevOps Services or a server of one's own. What a token needs, and what is known of
//! how Azure behaves, is in `docs/forges/azuredevops.md`.

mod advice;
mod client;
mod credentials;
mod demands;
mod forge;
mod history;
mod memory;
mod models;
mod single_job;

pub use advice::PoolAdvice;
pub use client::AzureDevOpsClient;
pub use credentials::AzureDevOpsCredentials;
pub use forge::{AzureDevOpsForge, AzureDevOpsSettings};
