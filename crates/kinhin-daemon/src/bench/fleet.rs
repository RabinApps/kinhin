//! The fleet of a daemon, for a benchmark in it.

use async_trait::async_trait;
use kinhin_features::bench::{FleetLoad, SharedFleet};
use kinhin_schema::rpc::{FleetStatus, RpcMethod, VmPhase};
use tokio_util::sync::CancellationToken;

use crate::Client;

/// Asks as any other client does, so that it is always the fleet that runs then: a reload replaces the engine.
pub(crate) struct FleetOfDaemon {
    pub(crate) daemon: Client,
    /// Is cancelled when the daemon ends. Its fleet ends with it, and the next one is not paused.
    pub(crate) stop: CancellationToken,
}

/// What a fleet with this `status` does.
#[must_use]
pub fn fleet_load(status: &FleetStatus) -> FleetLoad {
    let count = |is_wanted: fn(&VmPhase) -> bool| {
        let records = status.records.iter();
        records.filter(|record| is_wanted(&record.phase)).count()
    };
    FleetLoad {
        // `VMPhase.isActive`
        active: count(|phase| !matches!(phase, VmPhase::Deleting | VmPhase::Failed)),
        busy: count(|phase| *phase == VmPhase::Busy),
        running: status.running,
        paused: status.paused,
    }
}

#[async_trait]
impl SharedFleet for FleetOfDaemon {
    async fn load(&self) -> Result<FleetLoad, String> {
        let status = self.daemon.status(false).await;
        status
            .map(|status| fleet_load(&status))
            .map_err(|error| error.to_string())
    }

    async fn set_paused(&self, paused: bool) -> Result<(), String> {
        let method = if paused { RpcMethod::Pause } else { RpcMethod::Resume };
        match self.daemon.command(method, None).await {
            Err(error) if !self.stop.is_cancelled() => Err(error.to_string()),
            _ => Ok(()),
        }
    }
}
