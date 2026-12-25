//! Keeps what Tart pulled within `tart_cache:` and the downloads of toolchains within `toolchain_cache:`, once a day while
//! the fleet runs. `runCacheSweep` in `FleetEngine+Control.swift`.
//!
//! Swift does both at once. Here each has a day of its own. Swift also waits a day when something is being pulled; here it
//! is tried again an hour later.

use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::clock::Clock;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::write_private_file;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{RuntimeError, Timestamp};
use kinhin_runtimes::Error;
use tokio::task::spawn_blocking;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use crate::dispatch::date;

/// Between two looks at whether it is time: a fleet can start and get another config at any moment.
const LOOK: Duration = Duration::from_mins(1);
/// The next try when something is being pulled.
const AGAIN: Duration = Duration::from_hours(1);
/// Between two sweeps, in seconds.
const DAY: f64 = 86_400.0;
/// More than a number takes.
const MARKER_BYTES: u64 = 256;

/// Something on the disk that can be had again, with the bounds of a config.
#[async_trait]
pub trait BoundedCache: Send + Sync {
    /// Removes what is beyond the bounds, and says what it did. `None` when it did nothing.
    async fn prune(&self, now: Timestamp, cancel: &CancellationToken) -> Result<Option<String>, RuntimeError>;
}

/// Whether a prune did nothing because this is not the time.
pub(crate) fn is_deferred(error: &RuntimeError) -> bool {
    match error {
        RuntimeError::Provider(error) => matches!(error.downcast_ref(), Some(Error::PruneDeferred(_))),
        _ => false,
    }
}

/// The daily sweep.
pub(crate) struct Sweep<L> {
    /// What it is about, for the log.
    pub(crate) what: &'static str,
    /// What to sweep now. `None` while no fleet runs that wants it.
    pub(crate) look: L,
    pub(crate) os: Arc<dyn Os>,
    pub(crate) clock: Arc<dyn Clock>,
    pub(crate) log: Log,
    /// Has the time of the last sweep, in seconds since 1970, so that a restart does not sweep again.
    pub(crate) marker: PathBuf,
}

impl<L: Fn() -> Option<Arc<dyn BoundedCache>> + Send + Sync> Sweep<L> {
    /// Sweeps until `stop` is cancelled.
    pub(crate) async fn run(self, stop: CancellationToken) {
        let mut last = self.read_marker().await;
        loop {
            let wait = self.turn(&mut last, &stop).await;
            if stop.run_until_cancelled(sleep(wait)).await.is_none() {
                return;
            }
        }
    }

    /// Sweeps if it is time, and says when to look again.
    async fn turn(&self, last: &mut Option<Timestamp>, stop: &CancellationToken) -> Duration {
        let Some((images, now)) = (self.look)().zip(date(self.clock.wall()).ok()) else {
            return LOOK;
        };
        // One that is far ahead comes from a clock that was wrong.
        if last.is_some_and(|last| now.seconds_since(last).abs() < DAY) {
            return LOOK;
        }
        match images.prune(now, stop).await {
            Ok(done) => done.iter().for_each(|done| self.log.info("engine", done)),
            Err(RuntimeError::Cancelled) => return LOOK,
            Err(error) if is_deferred(&error) => {
                self.log.info("engine", &format!("{} prune {error}", self.what));
                return AGAIN;
            }
            Err(error) => {
                let text = format!("could not prune {}: {error}", self.what);
                self.log.warn("engine", &text);
            }
        }
        *last = Some(now);
        self.write_marker(now).await;
        LOOK
    }

    /// What cannot be read only means that it is time.
    async fn read_marker(&self) -> Option<Timestamp> {
        let (os, marker) = (Arc::clone(&self.os), self.marker.clone());
        let read = spawn_blocking(move || read_bounded(&*os, &marker, MARKER_BYTES).ok());
        let text = String::from_utf8(read.await.ok().flatten()?).ok()?;
        Timestamp::from_unix_seconds(text.trim().parse().ok()?).ok()
    }

    async fn write_marker(&self, now: Timestamp) {
        let (os, marker, log) = (Arc::clone(&self.os), self.marker.clone(), self.log.clone());
        let what = self.what;
        let write = move || {
            let text = now.unix_seconds().to_string();
            if let Err(error) = write_private_file(&*os, text.as_bytes(), &marker) {
                log.warn("engine", &format!("noting the prune of {what} failed: {error}"));
            }
        };
        // It fails only when the process ends.
        let _ = spawn_blocking(write).await;
    }
}

#[cfg(test)]
mod tests;
