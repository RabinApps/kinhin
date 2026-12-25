//! Waiting before another start on a runtime where starts keep failing. Ported from `SpawnBackoff.swift`.
//!
//! A bad image or a rejected registration fails again at the next attempt. Without a wait the engine would delete the
//! failed instance and start the next one for ever.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{RedactedText, RuntimeId, Timestamp};

/// The seconds to wait after the second failure in a row, the third, and so on. The last one stays.
const DELAYS: [u32; 6] = [30, 60, 120, 240, 480, 600];
/// How much of the reason the status shows.
const REASON_CHARACTERS: usize = 200;

/// The failures in a row on one runtime.
#[derive(Clone, Debug, PartialEq, Eq)]
struct Streak {
    failures: usize,
    failed_at: Timestamp,
    reason: RedactedText,
}

impl Streak {
    fn delay(&self) -> u32 {
        // The first failure can be a coincidence.
        let step = self.failures.saturating_sub(2).min(DELAYS.len() - 1);
        let delay = DELAYS.iter().skip(step).copied().next().unwrap_or_default();
        if self.failures > 1 { delay } else { 0 }
    }

    /// The seconds left to wait; `None` when a start may be tried. Also when the clock was put back since the failure: with
    /// its old time the runtime would wait for as long as the clock was ahead.
    fn left(&self, now: Timestamp) -> Option<f64> {
        let delay = f64::from(self.delay());
        let left = delay - now.seconds_since(self.failed_at);
        (left > 0.0 && left <= delay).then_some(left)
    }
}

/// Which runtimes wait, and why.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct SpawnBackoff {
    streaks: BTreeMap<RuntimeId, Streak>,
}

impl SpawnBackoff {
    /// Records that a start on `runtime` failed at `now`. Returns the seconds to wait before the next; 0 after a first
    /// failure.
    pub fn record_failure(&mut self, runtime: RuntimeId, reason: RedactedText, now: Timestamp) -> u32 {
        let earlier = self.streaks.get(&runtime).map_or(0, |streak| streak.failures);
        let streak = Streak {
            failures: earlier.saturating_add(1),
            failed_at: now,
            reason,
        };
        let delay = streak.delay();
        self.streaks.insert(runtime, streak);
        delay
    }

    /// Records that a runner registered: `runtime` works again.
    pub fn record_success(&mut self, runtime: RuntimeId) {
        self.streaks.remove(&runtime);
    }

    /// The seconds until a start on `runtime` may be tried again; `None` when it may now.
    #[must_use]
    pub fn seconds_left(&self, runtime: RuntimeId, now: Timestamp) -> Option<f64> {
        self.streaks.get(&runtime).and_then(|streak| streak.left(now))
    }

    /// The runtimes that wait.
    #[must_use]
    pub fn held(&self, now: Timestamp) -> BTreeSet<RuntimeId> {
        self.waiting(now).map(|(runtime, ..)| runtime).collect()
    }

    /// One line for the status about the first runtime by name that waits; `None` when none does.
    #[must_use]
    pub fn summary(&self, now: Timestamp) -> Option<String> {
        let first = self.waiting(now).min_by_key(|(runtime, ..)| runtime.as_str());
        first.map(|(runtime, streak, left)| {
            let reason = streak.reason.as_str().trim();
            let separator = if reason.is_empty() { "" } else { ": " };
            let reason: String = reason.chars().take(REASON_CHARACTERS).collect();
            format!(
                "runner starts failing on {} ({} in a row) — retrying in {}s{separator}{reason}",
                runtime.as_str(),
                streak.failures,
                left.ceil(),
            )
        })
    }

    /// The runtimes where the last starts all failed, at least two of them, with how many and why the last one did. Also
    /// those that do not wait any more: only a start that works ends a streak.
    pub fn failing(&self) -> impl Iterator<Item = (RuntimeId, usize, &RedactedText)> {
        let streaks = self.streaks.iter().filter(|(_, streak)| streak.failures > 1);
        streaks.map(|(runtime, streak)| (*runtime, streak.failures, &streak.reason))
    }

    fn waiting(&self, now: Timestamp) -> impl Iterator<Item = (RuntimeId, &Streak, f64)> {
        self.streaks
            .iter()
            .filter_map(move |(runtime, streak)| streak.left(now).map(|left| (*runtime, streak, left)))
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::Redactor;

    use super::*;
    use RuntimeId::{AppleContainer, Docker, Tart};

    struct Unchanged;

    impl Redactor for Unchanged {
        fn redact(&self, text: &str) -> String {
            text.to_owned()
        }
    }

    fn at(seconds: f64) -> Timestamp {
        Timestamp::from_unix_seconds(1_000_000.0 + seconds).unwrap()
    }

    fn fail(backoff: &mut SpawnBackoff, runtime: RuntimeId, reason: &str, seconds: f64) -> u32 {
        backoff.record_failure(runtime, RedactedText::new(reason, &Unchanged), at(seconds))
    }

    // SpawnBackoffTests
    #[test]
    fn the_wait_doubles_from_the_second_failure_to_ten_minutes() {
        let mut backoff = SpawnBackoff::default();
        let delays: Vec<u32> = (0..9).map(|_| fail(&mut backoff, Tart, "x", 0.0)).collect();
        assert_eq!(delays, [0, 30, 60, 120, 240, 480, 600, 600, 600]);
    }

    #[test]
    fn a_clock_that_is_put_back_ends_the_wait() {
        let mut backoff = SpawnBackoff::default();
        fail(&mut backoff, Docker, "x", 86_400.0);
        fail(&mut backoff, Docker, "x", 86_400.0);
        assert_eq!(backoff.seconds_left(Docker, at(86_400.0)), Some(30.0));
        assert_eq!(backoff.seconds_left(Docker, at(0.0)), None);
        // The next failure counts on.
        assert_eq!(fail(&mut backoff, Docker, "x", 0.0), 60);
        assert_eq!(backoff.seconds_left(Docker, at(10.0)), Some(50.0));
    }

    #[test]
    fn a_runtime_is_held_until_its_wait_is_over() {
        let mut backoff = SpawnBackoff::default();
        fail(&mut backoff, Docker, "a", 0.0);
        assert_eq!(backoff.seconds_left(Docker, at(0.0)), None);
        assert_eq!(backoff.held(at(0.0)), BTreeSet::new());
        fail(&mut backoff, Docker, "b", 0.0);
        assert_eq!(backoff.seconds_left(Docker, at(10.0)), Some(20.0));
        assert_eq!(backoff.held(at(10.0)), BTreeSet::from([Docker]));
        assert_eq!(backoff.seconds_left(Docker, at(30.0)), None);
        assert_eq!(
            backoff.seconds_left(Tart, at(10.0)),
            None,
            "each runtime waits by itself"
        );

        assert_eq!(fail(&mut backoff, Docker, "c", 31.0), 60);
        assert_eq!(backoff.seconds_left(Docker, at(32.0)), Some(59.0));
    }

    #[test]
    fn a_success_ends_the_streak() {
        let mut backoff = SpawnBackoff::default();
        fail(&mut backoff, Docker, "a", 0.0);
        fail(&mut backoff, Docker, "b", 0.0);
        backoff.record_success(Docker);
        assert_eq!(backoff, SpawnBackoff::default());
        assert_eq!(fail(&mut backoff, Docker, "c", 0.0), 0);
    }

    #[test]
    fn a_runtime_is_failing_from_its_second_failure_until_a_success() {
        let mut backoff = SpawnBackoff::default();
        fail(&mut backoff, Docker, "a", 0.0);
        assert_eq!(backoff.failing().count(), 0);
        fail(&mut backoff, Docker, "b", 0.0);
        let reason = RedactedText::new("b", &Unchanged);
        assert_eq!(backoff.failing().collect::<Vec<_>>(), [(Docker, 2, &reason)]);
    }

    #[test]
    fn the_summary_names_the_first_runtime_by_name() {
        let mut backoff = SpawnBackoff::default();
        assert_eq!(backoff.summary(at(0.0)), None);
        for runtime in [Tart, AppleContainer] {
            fail(&mut backoff, runtime, "", 0.0);
            fail(&mut backoff, runtime, " exit 1: boom\n", 0.0);
        }
        assert_eq!(
            backoff.summary(at(0.5)).unwrap(),
            "runner starts failing on appleContainer (2 in a row) — retrying in 30s: exit 1: boom"
        );
        assert_eq!(backoff.summary(at(60.0)), None);
    }

    #[test]
    fn a_long_reason_is_cut_and_an_empty_one_left_out() {
        for (reason, end) in [
            (" ".to_owned(), "30s".to_owned()),
            ("é".repeat(300), format!("30s: {}", "é".repeat(200))),
        ] {
            let mut backoff = SpawnBackoff::default();
            fail(&mut backoff, Tart, "", 0.0);
            fail(&mut backoff, Tart, &reason, 0.0);
            let summary = backoff.summary(at(0.0)).unwrap();
            assert!(summary.ends_with(&end), "{summary}");
        }
    }
}
