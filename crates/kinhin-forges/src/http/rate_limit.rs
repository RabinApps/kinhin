//! How long a server asks to be left alone. Ported from `ForgeRetryPolicy.requestedWait`.

use std::time::{Duration, SystemTime, UNIX_EPOCH};

use kinhin_domain::Timestamp;
use reqwest::header::HeaderMap;

/// The wait a response asks for: `Retry-After`, in seconds or as a date, else the time until `X-RateLimit-Reset` when the
/// budget is spent (`X-RateLimit-Remaining: 0`). `None` when it asks for none.
pub(super) fn requested_wait(headers: &HeaderMap, now: SystemTime) -> Option<Duration> {
    let header = |name| headers.get(name).and_then(|value| value.to_str().ok()).map(str::trim);
    let until = |date: SystemTime| date.duration_since(now).unwrap_or_default();

    let retry_after = header("retry-after").and_then(|text| {
        let date = || httpdate::parse_http_date(text).ok().map(until);
        seconds(text).or_else(date)
    });
    let reset = || spent_until(headers).map(|reset| reset.saturating_sub(since_1970(now)));
    retry_after.or_else(reset)
}

/// When a server that refuses for now answers again. `None` when it does not refuse for that reason, or names a date
/// beyond all bounds.
pub(super) fn lifted_at(headers: &HeaderMap, now: SystemTime) -> Option<Timestamp> {
    let after_wait = || requested_wait(headers, now).map(|wait| since_1970(now).saturating_add(wait));
    let lifted = spent_until(headers).or_else(after_wait)?;
    Timestamp::from_unix_seconds(lifted.as_secs_f64()).ok()
}

/// When a spent budget is full again, since 1970.
fn spent_until(headers: &HeaderMap) -> Option<Duration> {
    let header = |name| headers.get(name).and_then(|value| value.to_str().ok()).map(str::trim);
    let is_spent = header("x-ratelimit-remaining") == Some("0");
    header("x-ratelimit-reset").filter(|_| is_spent).and_then(seconds)
}

fn since_1970(date: SystemTime) -> Duration {
    date.duration_since(UNIX_EPOCH).unwrap_or_default()
}

/// A number of seconds, which may have a fraction. A negative one is no wait, one beyond all bounds the longest there is.
fn seconds(text: &str) -> Option<Duration> {
    let seconds: f64 = text.parse().ok()?;
    Some(Duration::try_from_secs_f64(seconds.max(0.0)).unwrap_or(Duration::MAX))
}

#[cfg(test)]
mod tests {
    use reqwest::header::{HeaderName, HeaderValue};

    use super::*;

    /// Sun, 06 Nov 1994 08:49:37 GMT
    const NOW: u64 = 784_111_777;

    fn map(headers: &[(&'static str, &'static str)]) -> HeaderMap {
        headers
            .iter()
            .map(|(name, value)| (HeaderName::from_static(name), HeaderValue::from_static(value)))
            .collect()
    }

    fn wait(headers: &[(&'static str, &'static str)]) -> Option<f64> {
        requested_wait(&map(headers), UNIX_EPOCH + Duration::from_secs(NOW)).map(|wait| wait.as_secs_f64())
    }

    // ForgeRetryPolicyTests.testRetryAfterAcceptsAnHTTPDate and testSpentBudgetWaitsForResetOnlyWhenItIsSoon
    #[test]
    fn the_wait_comes_from_retry_after_or_a_spent_budget() {
        for (headers, expected) in [
            (vec![], None),
            (vec![("retry-after", "5")], Some(5.0)),
            (vec![("retry-after", " 1.5 ")], Some(1.5)),
            (vec![("retry-after", "-3")], Some(0.0)),
            (vec![("retry-after", "Sun, 06 Nov 1994 08:49:47 GMT")], Some(10.0)),
            (vec![("retry-after", "Sun, 06 Nov 1994 08:49:27 GMT")], Some(0.0)),
            (vec![("retry-after", "soon")], None),
            (
                vec![("x-ratelimit-remaining", "0"), ("x-ratelimit-reset", "784111787")],
                Some(10.0),
            ),
            (
                vec![("x-ratelimit-remaining", "0"), ("x-ratelimit-reset", "1")],
                Some(0.0),
            ),
            (
                vec![("x-ratelimit-remaining", "12"), ("x-ratelimit-reset", "784111787")],
                None,
            ),
            (vec![("x-ratelimit-remaining", "0")], None),
            (vec![("x-ratelimit-reset", "784111787")], None),
            (
                vec![
                    ("retry-after", "2"),
                    ("x-ratelimit-remaining", "0"),
                    ("x-ratelimit-reset", "784111787"),
                ],
                Some(2.0),
            ),
        ] {
            assert_eq!(wait(&headers), expected, "{headers:?}");
        }
    }

    #[test]
    fn a_wait_beyond_all_bounds_is_the_longest_there_is() {
        for text in ["inf", "1e300"] {
            assert_eq!(
                wait(&[("retry-after", text)]),
                Some(Duration::MAX.as_secs_f64()),
                "{text}"
            );
        }
        assert_eq!(wait(&[("retry-after", "nan")]), Some(0.0));
    }

    // ForgeRetryPolicyTests, a spent budget names its reset even next to Retry-After
    #[test]
    fn a_refusal_for_now_ends_at_the_reset_or_after_the_wait() {
        let spent = [("x-ratelimit-remaining", "0"), ("x-ratelimit-reset", "784111787")];
        for (headers, expected) in [
            (vec![], None),
            (vec![("retry-after", "5")], Some("1994-11-06T08:49:42Z")),
            (spent.to_vec(), Some("1994-11-06T08:49:47Z")),
            (
                [&spent[..], &[("retry-after", "600")]].concat(),
                Some("1994-11-06T08:49:47Z"),
            ),
            (vec![("retry-after", "1e300")], None),
        ] {
            let lifted = lifted_at(&map(&headers), UNIX_EPOCH + Duration::from_secs(NOW));
            assert_eq!(lifted.map(Timestamp::to_iso8601).as_deref(), expected, "{headers:?}");
        }
    }
}
