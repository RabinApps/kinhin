//! The end of a VM that is still starting. Swift waits for its address until `boot_timeout`.
//!
//! A VM that lives must not be given up. So the end of a `tart run` is only believed when Tart says too that the VM does not run:
//! one that an earlier kinhin started can carry it, and then a second one ends at once.

use std::future::Future;
use std::pin::pin;
use std::time::Duration;

use kinhin_domain::{InstanceId, InstanceState, RuntimeError};
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::provision::POLL;
use super::{TartRuntime, state_of};
use crate::Error;

/// How often Tart is asked about a VM whose `tart run` belongs to an earlier kinhin, or again when it did not answer. Asking
/// is not cheap; see the `list` module.
const LOOK: Duration = Duration::from_secs(10);

impl TartRuntime {
    /// Does `work` on a VM that starts, unless the VM ends first: then `stop`, which `work` follows, is cancelled.
    pub(super) async fn unless_it_ends<T>(
        &self,
        id: &InstanceId,
        stop: &CancellationToken,
        work: impl Future<Output = Result<T, RuntimeError>>,
    ) -> Result<T, RuntimeError> {
        let mut work = pin!(work);
        let why = tokio::select! {
            result = &mut work => return result,
            why = self.end_of(id) => why,
        };
        stop.cancel();
        // Lets the command that it runs end.
        let _ = work.await;
        Err(why)
    }

    /// Waits for the end of the VM, and says why it came.
    async fn end_of(&self, id: &InstanceId) -> RuntimeError {
        loop {
            if let Some(why) = self.runs.ended(&*self.host.files, id, &self.services) {
                self.list.invalidate();
                match self.is_running(id).await {
                    Some(false) => return why,
                    Some(true) => self.runs.disown(id),
                    None => sleep(LOOK).await,
                }
            } else if self.runs.has(id) {
                sleep(POLL).await;
            } else {
                sleep(LOOK).await;
                if self.is_running(id).await == Some(false) {
                    return Error::EndedAtStart(id.clone()).into();
                }
            }
        }
    }

    /// Whether the VM runs; `None` when Tart does not say.
    async fn is_running(&self, id: &InstanceId) -> Option<bool> {
        let vms = self.vms(&CancellationToken::new()).await.ok()?;
        Some(state_of(&vms, id) == InstanceState::Running)
    }
}
