//! What a server turned out to lack.

use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::Duration;

/// How long it is believed before the server is asked again: an upgrade, or another role of the token, can change it.
const RECHECK_AFTER: Duration = Duration::from_mins(10);

/// An endpoint the server may lack. A 404 is remembered, so that it is not asked for on every poll.
#[derive(Default)]
pub(crate) struct Absence {
    since: Mutex<Option<Duration>>,
}

impl Absence {
    /// Whether the endpoint is known to be missing at `now`.
    pub(crate) fn is_known(&self, now: Duration) -> bool {
        let mut since = self.lock();
        *since = since.filter(|since| now.saturating_sub(*since) < RECHECK_AFTER);
        since.is_some()
    }

    pub(crate) fn record(&self, now: Duration) {
        *self.lock() = Some(now);
    }

    /// The value is whole after every change, so that a panic elsewhere does not matter.
    fn lock(&self) -> MutexGuard<'_, Option<Duration>> {
        self.since.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const fn secs(seconds: u64) -> Duration {
        Duration::from_secs(seconds)
    }

    // UnlistedRunnerWatchTests, the memory of the 404
    #[test]
    fn a_missing_endpoint_is_asked_for_again_after_ten_minutes() {
        let absence = Absence::default();
        assert!(!absence.is_known(secs(5)));
        absence.record(secs(5));
        assert!(absence.is_known(secs(604)));
        assert!(!absence.is_known(secs(605)));
        assert!(!absence.is_known(secs(5)), "the answer is forgotten, not only old");
    }
}
