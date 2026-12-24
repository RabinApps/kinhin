//! How far to trust an estimate.

use kinhin_domain::Timestamp;

use super::means::median;

const SECONDS_PER_DAY: f64 = 86_400.0;

/// How far to trust an estimate. The weakest of three signals decides: how much the durations differ, how old the newest
/// sample is, and whether the samples come from the runtimes the queue needs.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Confidence {
    /// A rough guess.
    Low,
    /// Usable, with one weak signal.
    Medium,
    /// Alike, recent samples from the right runtimes.
    High,
}

impl Confidence {
    /// The name on the wire.
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Low => "low",
            Self::Medium => "medium",
            Self::High => "high",
        }
    }

    /// `Low` above `low`, `Medium` above `medium`, otherwise `High`.
    fn from_limits(value: f64, medium: f64, low: f64) -> Self {
        if value > low {
            Self::Low
        } else if value > medium {
            Self::Medium
        } else {
            Self::High
        }
    }
}

/// From the distance between the quartiles, as a share of the median. Two samples are the least that can differ.
pub(super) fn spread(sorted: &[f64]) -> Confidence {
    let (lower, _) = sorted.split_at(sorted.len() / 2);
    let (_, upper) = sorted.split_at(sorted.len().div_ceil(2));
    match (median(lower), median(sorted), median(upper)) {
        (Some(lower), Some(center), Some(upper)) if center > 0.0 => {
            Confidence::from_limits((upper - lower) / center, 0.35, 0.75)
        }
        _ => Confidence::Low,
    }
}

/// From the age of the newest sample, as a share of the days that count.
pub(super) fn recency(newest: Option<Timestamp>, lookback_days: u32, now: Timestamp) -> Confidence {
    newest.map_or(Confidence::Low, |newest| {
        let days = now.seconds_since(newest) / SECONDS_PER_DAY;
        let window = f64::from(lookback_days);
        Confidence::from_limits(days, 0.25 * window, 0.5 * window)
    })
}

/// From the samples without a runtime, and from whether a queued job had to use the mean of all runtimes.
pub(super) fn runtime_mix(unknown: usize, total: usize, fell_back: bool) -> Confidence {
    if total == 0 || unknown.saturating_mul(4) > total {
        Confidence::Low
    } else if unknown > 0 || fell_back {
        Confidence::Medium
    } else {
        Confidence::High
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use Confidence::{High, Low, Medium};

    #[test]
    fn the_weakest_level_is_the_smallest() {
        assert_eq!([High, Low, Medium].iter().min(), Some(&Low));
        assert_eq!([Low, Medium, High].map(Confidence::as_str), ["low", "medium", "high"]);
    }

    #[test]
    fn durations_that_differ_more_are_trusted_less() {
        for (sorted, expected) in [
            (vec![58.0, 60.0, 62.0, 64.0], High),
            (vec![50.0, 60.0, 70.0, 90.0], Medium),
            (vec![10.0, 20.0, 100.0, 200.0], Low),
            // The middle one of an odd count is in neither half: (150 - 50) / 100.
            (vec![50.0, 100.0, 150.0], Low),
            // Exactly at a limit is still the better level: 35 / 100 and 75 / 100.
            (vec![65.0, 100.0, 100.0], High),
            (vec![25.0, 100.0, 100.0], Medium),
            (vec![], Low),
            (vec![60.0], Low),
            (vec![0.0, 0.0, 0.0, 0.0], Low),
        ] {
            assert_eq!(spread(&sorted), expected, "{sorted:?}");
        }
    }

    #[test]
    fn older_samples_are_trusted_less() {
        let now = Timestamp::from_unix_seconds(1_800_000_000.0).unwrap();
        let days_ago = |days: f64| Timestamp::from_unix_seconds(1_800_000_000.0 - days * SECONDS_PER_DAY).unwrap();
        for (days, expected) in [
            // A clock that was set back.
            (-1.0, High),
            (2.0, High),
            (7.5, High),
            (10.0, Medium),
            (15.0, Medium),
            (20.0, Low),
        ] {
            assert_eq!(recency(Some(days_ago(days)), 30, now), expected, "{days}");
        }
        assert_eq!(recency(None, 30, now), Low);
    }

    #[test]
    fn samples_from_other_runtimes_are_trusted_less() {
        for (unknown, total, fell_back, expected) in [
            (0, 20, false, High),
            (0, 20, true, Medium),
            (1, 20, false, Medium),
            (5, 20, false, Medium),
            (6, 20, false, Low),
            (0, 0, false, Low),
        ] {
            assert_eq!(runtime_mix(unknown, total, fell_back), expected, "{unknown} of {total}");
        }
    }
}
