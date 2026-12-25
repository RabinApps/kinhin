//! The start of an instance in its steps.

use std::time::Duration;

use async_trait::async_trait;
use tokio_util::sync::CancellationToken;

use crate::{InstanceId, RepoRoute, Runtime, RuntimeError};

/// A runtime whose instances start in steps that can be done one by one.
#[async_trait]
pub trait VmPhases: Runtime {
    /// Makes the VM of `id` and does not start it. [`Runtime::provision`] does, as it finds the VM there.
    async fn clone_image(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError>;

    /// Waits until a VM that was started has an address, which is long before it answers there.
    async fn address(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<String, RuntimeError>;

    /// Stops the VM and keeps it.
    async fn stop(&self, id: &InstanceId, cancel: &CancellationToken) -> Result<(), RuntimeError>;
}
