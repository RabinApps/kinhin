//! The moment in which an image has no name. `ImageSwapGate.swift`.

use std::collections::BTreeSet;
use std::sync::Arc;

use kinhin_domain::RuntimeError;
use tokio::sync::watch;
use tokio_util::sync::CancellationToken;

/// Keeps VMs from being cloned from an image that is just being replaced: between two commands of Tart there is none of
/// that name. All runtimes of a process have to share one. A `kinhin image prepare` in another process is not held up by
/// it, so there a clone can fail, and the fleet tries again.
#[derive(Clone, Default)]
pub struct SwapGate {
    /// The images that are being replaced.
    images: Arc<watch::Sender<BTreeSet<String>>>,
}

impl SwapGate {
    /// Closes the gate of `image` until the answer is dropped.
    pub(super) fn close(&self, image: &str) -> Closed {
        self.images.send_modify(|images| {
            images.insert(image.to_owned());
        });
        Closed {
            gate: self.clone(),
            image: image.to_owned(),
        }
    }

    /// Waits until `image` is not being replaced.
    pub(super) async fn pass(&self, image: &str, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        let passed = cancel.run_until_cancelled(self.opened(image)).await;
        passed.ok_or(RuntimeError::Cancelled)
    }

    /// The same for a caller that never gives up.
    pub(super) async fn opened(&self, image: &str) {
        let mut images = self.images.subscribe();
        // It fails only when the gate is gone, which this one is not.
        let _ = images.wait_for(|images| !images.contains(image)).await;
    }
}

/// A gate that is closed.
pub(super) struct Closed {
    gate: SwapGate,
    image: String,
}

impl Drop for Closed {
    fn drop(&mut self) {
        self.gate.images.send_modify(|images| {
            images.remove(&self.image);
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // ImageSwapGateTests
    #[tokio::test]
    async fn a_clone_waits_for_its_own_image_only() {
        let (gate, cancel) = (SwapGate::default(), CancellationToken::new());
        gate.pass("a", &cancel).await.unwrap();
        let closed = gate.close("a");
        gate.pass("b", &cancel).await.unwrap();
        // Every runtime of the process has the same gate.
        let other = gate.clone();
        let (passed, ()) = tokio::join!(biased; other.pass("a", &cancel), async { drop(closed) });
        passed.unwrap();
    }

    #[tokio::test]
    async fn a_clone_that_nobody_wants_any_more_does_not_wait() {
        let (gate, cancel) = (SwapGate::default(), CancellationToken::new());
        let _closed = gate.close("a");
        cancel.cancel();
        let gave_up = gate.pass("a", &cancel).await.unwrap_err();
        assert_eq!(gave_up.to_string(), RuntimeError::Cancelled.to_string());
    }
}
