//! When a watch asks the forge whether a runner that no list showed has finished a job. `FinishedLookupPace.swift`.

use std::time::Duration;

use tokio::time::Instant;

/// The first wait, in looks at the runners: a new runner needs some seconds to be listed.
const FIRST: u32 = 10;
/// The longest wait, in looks at the runners.
const LONGEST: u32 = 60;

/// Where asking costs requests, each wait is twice as long as the last. A runner that never registers would be searched
/// for on every look otherwise, for minutes. The watch also looks at no runner while it asks, so asking at once could
/// hide a short job.
pub(super) struct Lookups {
    is_costly: bool,
    longest: Duration,
    pause: Duration,
    next: Instant,
    had_last_chance: bool,
}

impl Lookups {
    /// `watch` is the time between two looks at the runners.
    pub(super) fn new(is_costly: bool, watch: Duration, now: Instant) -> Self {
        let pause = watch * FIRST;
        Self {
            is_costly,
            longest: watch * LONGEST,
            pause,
            next: now + pause,
            had_last_chance: false,
        }
    }

    /// Whether to ask now; the next wait then starts. `is_last_chance` says that the runner is about to be given up on.
    /// That is worth one more question: a short job since the last one still counts.
    pub(super) fn is_due(&mut self, now: Instant, is_last_chance: bool) -> bool {
        if !self.is_costly {
            return true;
        }
        if now < self.next && (!is_last_chance || self.had_last_chance) {
            return false;
        }
        self.had_last_chance |= is_last_chance;
        self.pause = self.longest.min(self.pause * 2);
        self.next = now + self.pause;
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The seconds, of the first `seconds`, at which a watch that looks every second asks.
    fn asked(is_costly: bool, seconds: u64, deadline: u64) -> Vec<u64> {
        let start = Instant::now();
        let mut lookups = Lookups::new(is_costly, Duration::from_secs(1), start);
        let is_due = |second: &u64| lookups.is_due(start + Duration::from_secs(*second), *second >= deadline);
        (0..seconds).filter(is_due).collect()
    }

    #[test]
    fn a_costly_question_waits_longer_each_time() {
        assert_eq!(asked(true, 300, 300), [10, 30, 70, 130, 190, 250]);
    }

    #[test]
    fn the_last_chance_is_used_once() {
        assert_eq!(asked(true, 25, 20), [10, 20]);
    }

    #[test]
    fn a_free_question_is_never_held_back() {
        assert_eq!(asked(false, 3, 3), [0, 1, 2]);
    }
}
