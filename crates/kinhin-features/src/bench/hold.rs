//! Keeps the fleet still while a benchmark measures. `BenchmarkFleetControl.swift`.

use std::sync::Arc;
use std::time::Duration;

use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::{Bench, BenchError, COMPONENT, SharedFleet};

/// How long the jobs that run may take to end.
const PATIENCE: Duration = Duration::from_mins(10);
const POLL: Duration = Duration::from_secs(2);

/// A fleet that the benchmark paused, or did not have to.
pub(super) struct Hold {
    paused: Option<Arc<dyn SharedFleet>>,
}

impl Hold {
    pub(super) const fn none() -> Self {
        Self { paused: None }
    }

    /// Pauses the fleet if it runs, so that it starts nothing new.
    pub(super) async fn pause(&mut self, bench: &Bench) -> Result<(), BenchError> {
        let Some(fleet) = &bench.fleet else { return Ok(()) };
        let before = fleet.load().await.map_err(BenchError::Fleet)?;
        if before.running && !before.paused {
            // Noted first: a pause whose answer got lost may still have happened.
            self.paused = Some(Arc::clone(fleet));
            fleet.set_paused(true).await.map_err(BenchError::Fleet)?;
            bench.log.info(COMPONENT, "fleet paused for the benchmark");
        }
        Ok(())
    }

    /// Lets it go on, if it was paused here.
    pub(super) async fn resume(self, bench: &Bench) {
        let Some(fleet) = self.paused else { return };
        match fleet.set_paused(false).await {
            Ok(()) => bench.log.info(COMPONENT, "fleet resumed"),
            Err(why) => {
                let text = format!("resuming the fleet failed: {why}. `kinhin resume` does it");
                bench.log.warn(COMPONENT, &text);
            }
        }
    }
}

impl Bench {
    /// Waits until no runner has a job. None of them is stopped for a benchmark.
    pub(super) async fn drained(&self, cancel: &CancellationToken) -> Result<(), BenchError> {
        let Some(fleet) = &self.fleet else { return Ok(()) };
        let start = self.clock.elapsed();
        loop {
            let busy = fleet.load().await.map_err(BenchError::Fleet)?.busy;
            if busy == 0 {
                return Ok(());
            }
            if self.clock.elapsed().saturating_sub(start) >= PATIENCE {
                return Err(BenchError::DrainTimeout(busy));
            }
            let waited = cancel.run_until_cancelled(sleep(POLL)).await;
            waited.ok_or(BenchError::Cancelled)?;
        }
    }
}
