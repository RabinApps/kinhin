//! The API budget a forge reports.

use crate::Timestamp;

/// A forge's API budget as its last response reported it. The engine stretches its poll cadence and drops cosmetic reads
/// as the budget runs low, instead of running into the wall.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ForgeRateLimit {
    /// Requests left.
    pub remaining: i32,
    /// Requests per window.
    pub limit: i32,
    /// When the window ends.
    pub reset_at: Timestamp,
}

impl ForgeRateLimit {
    /// Below this share of the budget, cosmetic reads (running-job attribution) stop and the poll cadence stretches the
    /// most.
    pub const LOW_FRACTION: f64 = 0.10;
    /// Below this share, the poll cadence starts stretching.
    pub const TIGHT_FRACTION: f64 = 0.25;

    /// Reads the rate-limit headers: `X-RateLimit-*`, or GitLab's unprefixed `RateLimit-*`, whose reset is also in epoch
    /// seconds. `None` when a response carries none. `header` looks a name up without regard to case.
    pub fn from_headers<'a>(header: impl Fn(&str) -> Option<&'a str>) -> Option<Self> {
        let find = |name: &str| header(&format!("X-RateLimit-{name}")).or_else(|| header(&format!("RateLimit-{name}")));
        let count = |name: &str| find(name)?.parse::<i64>().ok().map(saturate);
        Some(Self {
            remaining: count("Remaining")?,
            limit: count("Limit")?,
            reset_at: Timestamp::from_unix_seconds(find("Reset")?.parse().ok()?).ok()?,
        })
    }

    /// The share of the budget that is left; all of it when the forge reports no limit.
    #[must_use]
    pub fn fraction_remaining(&self) -> f64 {
        if self.limit > 0 {
            f64::from(self.remaining) / f64::from(self.limit)
        } else {
            1.0
        }
    }

    /// Whether cosmetic reads must stop.
    #[must_use]
    pub fn is_low(&self) -> bool {
        self.fraction_remaining() < Self::LOW_FRACTION
    }
}

/// No forge's budget comes near two billion, so a larger number means "plenty".
fn saturate(count: i64) -> i32 {
    i32::try_from(count.max(i32::MIN.into())).unwrap_or(i32::MAX)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn from(headers: &[(&str, &'static str)]) -> Option<ForgeRateLimit> {
        ForgeRateLimit::from_headers(|name| headers.iter().find(|(key, _)| *key == name).map(|(_, value)| *value))
    }

    // GitHubClientCachingTests.testEveryResponseRecordsTheRateLimit, the parsing.
    #[test]
    fn github_headers_are_read() {
        let limit = from(&[
            ("X-RateLimit-Remaining", "412"),
            ("X-RateLimit-Limit", "5000"),
            ("X-RateLimit-Reset", "1800000000"),
        ])
        .unwrap();
        let reset_at = Timestamp::from_unix_seconds(1_800_000_000.0).unwrap();
        assert_eq!(
            limit,
            ForgeRateLimit {
                remaining: 412,
                limit: 5000,
                reset_at
            }
        );
        assert!(limit.is_low());
    }

    // GitLabClientTests.testRateLimitHeadersAreRecorded, the parsing.
    #[test]
    fn gitlabs_unprefixed_headers_are_read() {
        let limit = from(&[
            ("RateLimit-Limit", "2000"),
            ("RateLimit-Remaining", "1500"),
            ("RateLimit-Reset", "60"),
        ])
        .unwrap();
        assert_eq!((limit.limit, limit.remaining), (2000, 1500));
        assert!((limit.fraction_remaining() - 0.75).abs() < f64::EPSILON);
        assert!(!limit.is_low());
    }

    #[test]
    fn a_missing_or_unreadable_header_means_no_limit_is_known() {
        let complete = [
            ("RateLimit-Remaining", "1"),
            ("RateLimit-Limit", "2"),
            ("RateLimit-Reset", "3"),
        ];
        assert!(from(&complete).is_some());
        for index in 0..complete.len() {
            for bad in [None, Some("soon"), Some("1e300")] {
                let mut headers = complete.to_vec();
                match bad {
                    Some(value) => headers[index].1 = value,
                    None => drop(headers.remove(index)),
                }
                assert_eq!(from(&headers), None, "{headers:?}");
            }
        }
    }

    #[test]
    fn numbers_beyond_the_range_saturate() {
        let headers = [
            ("RateLimit-Remaining", "-9000000000"),
            ("RateLimit-Limit", "9000000000"),
            ("RateLimit-Reset", "3"),
        ];
        let limit = from(&headers).unwrap();
        assert_eq!((limit.remaining, limit.limit), (i32::MIN, i32::MAX));
    }

    #[test]
    fn a_forge_without_a_limit_has_its_whole_budget() {
        let reset_at = Timestamp::from_unix_seconds(0.0).unwrap();
        let limit = ForgeRateLimit {
            remaining: 0,
            limit: 0,
            reset_at,
        };
        assert!((limit.fraction_remaining() - 1.0).abs() < f64::EPSILON);
    }
}
