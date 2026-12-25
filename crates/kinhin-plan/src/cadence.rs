//! How long the engine waits before it looks at the queue again. Ported from `PollCadence.swift`.

use kinhin_domain::{ForgeRateLimit, Timestamp};

/// How long the fleet must be idle before it polls less often. Workflows with several stages leave it empty for a moment
/// between their jobs, and the next stage must not wait for that.
pub const IDLE_GRACE_SECONDS: f64 = 300.0;
/// Seconds between two polls of an idle fleet.
pub const IDLE_INTERVAL: u32 = 60;
/// The longest wait for a rate limit to reset, in seconds. GitHub resets every hour.
pub const MAX_BUDGET_WAIT: u32 = 900;

/// Why the fleet polls less often than `poll_interval`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Slowdown {
    /// Nothing waits and nothing runs.
    Idle,
    /// A forge's rate limit runs low. It resets at this time.
    ApiBudget(Timestamp),
}

impl Slowdown {
    /// The reason as the status shows it.
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Idle => "idle",
            Self::ApiBudget(_) => "API budget low",
        }
    }
}

/// Whether there is anything to react to.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Activity {
    /// Jobs wait or instances exist.
    Active,
    /// Neither.
    Idle,
    /// The user paused the fleet. It never slows down for being idle, because it promises to check the queue every
    /// `poll_interval`.
    Paused,
}

/// The next wait.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Wait {
    /// How many seconds.
    pub seconds: u32,
    /// Why it is longer than `poll_interval`, if it is.
    pub slowdown: Option<Slowdown>,
}

/// Remembers since when the fleet is idle.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct PollCadence {
    idle_since: Option<Timestamp>,
}

impl PollCadence {
    /// The wait after a pass. `base` is `poll_interval` in seconds, and `budget` the tightest of the attached forges'.
    pub fn next(&mut self, base: u32, activity: Activity, budget: Option<ForgeRateLimit>, now: Timestamp) -> Wait {
        self.idle_since = (activity == Activity::Idle).then(|| self.idle_since.map_or(now, |since| since.min(now)));
        let is_long_idle = self
            .idle_since
            .is_some_and(|since| now.seconds_since(since) >= IDLE_GRACE_SECONDS);
        let wait = if is_long_idle && IDLE_INTERVAL > base {
            Wait {
                seconds: IDLE_INTERVAL,
                slowdown: Some(Slowdown::Idle),
            }
        } else {
            Wait {
                seconds: base,
                slowdown: None,
            }
        };
        budget
            .map(|budget| Wait {
                seconds: stretched(base, budget, now),
                slowdown: Some(Slowdown::ApiBudget(budget.reset_at)),
            })
            .filter(|stretched| stretched.seconds > wait.seconds)
            .unwrap_or(wait)
    }
}

/// `base`, longer when little of `budget` is left. Without any, until it resets: a poll before that only fails.
fn stretched(base: u32, budget: ForgeRateLimit, now: Timestamp) -> u32 {
    if budget.remaining == 0 {
        let until_reset = budget.reset_at.seconds_since(now);
        // In whole seconds, rounded up.
        let waits = (base..MAX_BUDGET_WAIT).find(|seconds| f64::from(*seconds) >= until_reset);
        waits.unwrap_or(MAX_BUDGET_WAIT)
    } else if budget.is_low() {
        base.saturating_mul(4)
    } else if budget.fraction_remaining() < ForgeRateLimit::TIGHT_FRACTION {
        base.saturating_mul(2)
    } else {
        base
    }
}

/// The budget with the smallest share left.
#[must_use]
pub fn tightest(budgets: impl IntoIterator<Item = ForgeRateLimit>) -> Option<ForgeRateLimit> {
    budgets
        .into_iter()
        .min_by(|a, b| a.fraction_remaining().total_cmp(&b.fraction_remaining()))
}

#[cfg(test)]
mod tests {
    use super::*;
    use Activity::{Active, Idle, Paused};

    fn at(seconds: f64) -> Timestamp {
        Timestamp::from_unix_seconds(1_000_000.0 + seconds).unwrap()
    }

    fn budget(remaining: i32, reset_in: f64) -> ForgeRateLimit {
        ForgeRateLimit {
            remaining,
            limit: 5_000,
            reset_at: at(reset_in),
        }
    }

    fn plain(seconds: u32) -> Wait {
        Wait {
            seconds,
            slowdown: None,
        }
    }

    // PollCadenceTests
    #[test]
    fn only_a_fleet_that_stays_idle_slows_down() {
        let idle = Wait {
            seconds: 60,
            slowdown: Some(Slowdown::Idle),
        };
        for (base, activity, after, expected) in [
            (20, Active, 3600.0, plain(20)),
            (20, Idle, 299.0, plain(20)),
            (20, Idle, 300.0, idle),
            (20, Paused, 3600.0, plain(20)),
            // Already slower than an idle fleet.
            (120, Idle, 3600.0, plain(120)),
        ] {
            let mut cadence = PollCadence::default();
            assert_eq!(cadence.next(base, activity, None, at(0.0)), plain(base));
            let wait = cadence.next(base, activity, None, at(after));
            assert_eq!(wait, expected, "{base} {activity:?} {after}");
        }
    }

    #[test]
    fn work_starts_the_idle_time_again() {
        let mut cadence = PollCadence::default();
        cadence.next(20, Idle, None, at(0.0));
        cadence.next(20, Active, None, at(299.0));
        cadence.next(20, Idle, None, at(300.0));
        assert_eq!(cadence.next(20, Idle, None, at(599.0)), plain(20));
        assert_eq!(cadence.next(20, Idle, None, at(600.0)).slowdown, Some(Slowdown::Idle));
    }

    #[test]
    fn the_idle_time_begins_again_when_the_clock_is_put_back() {
        let mut cadence = PollCadence::default();
        cadence.next(20, Idle, None, at(86_400.0));
        assert_eq!(cadence.next(20, Idle, None, at(0.0)), plain(20));
        assert_eq!(cadence.next(20, Idle, None, at(300.0)).slowdown, Some(Slowdown::Idle));
    }

    #[test]
    fn a_low_budget_stretches_the_wait() {
        for (remaining, reset_in, seconds) in [
            (4_000, 1800.0, 20),
            (1_250, 1800.0, 20),
            (1_000, 1800.0, 40),
            (500, 1800.0, 40),
            (400, 1800.0, 80),
            // None left: until the reset, within bounds.
            (0, 300.0, 300),
            (0, 299.5, 300),
            (0, 3000.0, 900),
            (0, -10.0, 20),
        ] {
            for activity in [Active, Paused] {
                let budget = budget(remaining, reset_in);
                let wait = PollCadence::default().next(20, activity, Some(budget), at(0.0));
                let slowdown = (seconds > 20).then_some(Slowdown::ApiBudget(at(reset_in)));
                assert_eq!(wait, Wait { seconds, slowdown }, "{remaining} {reset_in}");
            }
        }
    }

    #[test]
    fn the_longer_of_two_slowdowns_counts() {
        for (remaining, slowdown) in [
            (4_983, Slowdown::Idle),
            (1_000, Slowdown::Idle),
            (400, Slowdown::ApiBudget(at(1800.0))),
        ] {
            let mut cadence = PollCadence::default();
            cadence.next(20, Idle, None, at(0.0));
            let wait = cadence.next(20, Idle, Some(budget(remaining, 1800.0)), at(300.0));
            assert_eq!(wait.slowdown, Some(slowdown), "{remaining}");
        }
        assert_eq!(Slowdown::Idle.as_str(), "idle");
        assert_eq!(Slowdown::ApiBudget(at(0.0)).as_str(), "API budget low");
    }

    #[test]
    fn the_tightest_budget_has_the_smallest_share_left() {
        let small = ForgeRateLimit {
            limit: 1_000,
            ..budget(100, 0.0)
        };
        assert_eq!(tightest([budget(4_000, 0.0), small, budget(2_000, 0.0)]), Some(small));
        assert_eq!(tightest([]), None);
    }
}
