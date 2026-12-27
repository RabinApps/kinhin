//! The start of a VM in its steps, for a benchmark that times each of them. `BootBenchmark.bootTart` calls `tart` itself for
//! that; here the steps are those of a runner's VM.

use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{InstanceId, RepoRoute, RuntimeError, VmPhases};
use tokio_util::sync::CancellationToken;

use super::{COMMAND, TartRuntime};

#[async_trait]
impl VmPhases for TartRuntime {
    async fn clone_image(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.swaps.pass(&route.image, cancel).await?;
        let vms = self.vms(cancel).await?;
        self.clone_from(&route.image, id, &vms, cancel).await
    }

    async fn address(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<String, RuntimeError> {
        let stop = cancel.child_token();
        let address = self.await_address(id, timeout, &stop);
        let address = self.unless_it_ends(id, &stop, address).await;
        address.map(|address| address.to_string())
    }

    async fn stop(&self, id: &InstanceId, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        self.change(["stop", id.as_str()], COMMAND, cancel).await.map(drop)
    }
}
