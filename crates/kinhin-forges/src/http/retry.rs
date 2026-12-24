//! Which failures are worth another attempt, and when. Ported from `ForgeRetryPolicy.swift`.
//!
//! - Network errors and 5xx retry with exponential backoff and jitter.
//! - 429, and a 403 that is a real rate limit, wait as long as the server asks, if that is not long. A longer wait is the
//!   caller's to report: it would hold up a poll for minutes.
//! - Any other 403 is a missing permission. Trying again only delays the message the user needs to see.

use std::time::{Duration, SystemTime};

use reqwest::StatusCode;
use reqwest::header::HeaderMap;

use super::pacer::Pacer;
use super::rate_limit::requested_wait;
use crate::Error;

/// Attempts after the first.
const RETRIES: u32 = 2;
/// The first backoff. Each later one is twice as long.
const BASE_DELAY: Duration = Duration::from_secs(1);
/// The longest wait, also when the server asks for one.
const MAX_DELAY: Duration = Duration::from_secs(30);

/// Whether to try again.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Retry {
    /// It would fail again.
    Never,
    /// After a backoff.
    Backoff,
    /// After the time the server asks for.
    After(Duration),
}

/// An attempt that failed.
pub(super) struct Failure {
    /// What to report when no attempt is left.
    pub(super) error: Error,
    /// Whether another attempt may help.
    pub(super) retry: Retry,
}

/// Runs `attempt` until it succeeds, fails for good, or no attempt is left. The last error is the one reported.
pub(super) async fn run<T, F>(pacer: &dyn Pacer, attempt: impl Fn() -> F + Send + Sync) -> Result<T, Error>
where
    F: Future<Output = Result<T, Failure>> + Send,
{
    let mut retries = 0;
    loop {
        let Failure { error, retry } = match attempt().await {
            Ok(value) => return Ok(value),
            Err(failure) => failure,
        };
        if retries == RETRIES || retry == Retry::Never {
            return Err(error);
        }
        pacer.pause(delay(retry, retries, pacer.jitter())).await;
        retries += 1;
    }
}

/// How long to wait after `earlier` retries. What the server asks for is never cut short, and a little is added so that
/// many clients do not come back at once. A backoff is half fixed and half random.
fn delay(retry: Retry, earlier: u32, jitter: f64) -> Duration {
    if let Retry::After(requested) = retry {
        let spread = requested
            .div_f64(10.0)
            .clamp(Duration::from_millis(50), Duration::from_secs(1));
        requested + spread.mul_f64(jitter)
    } else {
        let backoff = BASE_DELAY.saturating_mul(2_u32.saturating_pow(earlier)).min(MAX_DELAY);
        backoff.mul_f64(0.5 + 0.5 * jitter)
    }
}

/// Whether to try again after an answer that is no success.
pub(super) fn after_status(status: StatusCode, headers: &HeaderMap, now: SystemTime) -> Retry {
    let requested = requested_wait(headers, now);
    let soon = requested.filter(|wait| *wait <= MAX_DELAY).map(Retry::After);
    if status.is_server_error() {
        soon.unwrap_or(Retry::Backoff)
    } else if status == StatusCode::TOO_MANY_REQUESTS && requested.is_none() {
        Retry::Backoff
    } else if status == StatusCode::TOO_MANY_REQUESTS || status == StatusCode::FORBIDDEN {
        soon.unwrap_or(Retry::Never)
    } else {
        Retry::Never
    }
}

#[cfg(test)]
mod tests {
    use std::time::UNIX_EPOCH;

    use reqwest::header::{HeaderName, HeaderValue};

    use super::*;

    const fn after(seconds: u64) -> Retry {
        Retry::After(Duration::from_secs(seconds))
    }

    // ForgeRetryPolicyTests.testBackoffGrowsWithEqualJitterAndIsCapped
    #[test]
    fn a_backoff_doubles_up_to_its_limit() {
        for (earlier, jitter, seconds) in [
            (0, 0.0, 0.5),
            (0, 1.0, 1.0),
            (1, 0.0, 1.0),
            (1, 0.5, 1.5),
            (9, 1.0, 30.0),
            (u32::MAX, 1.0, 30.0),
        ] {
            let delay = delay(Retry::Backoff, earlier, jitter);
            assert_eq!(delay, Duration::from_secs_f64(seconds), "{earlier} {jitter}");
        }
    }

    // ForgeRetryPolicyTests.testServerRequestedWaitIsHonoredAndNeverShorter
    #[test]
    fn a_requested_wait_is_never_cut_short() {
        for (requested, jitter, seconds) in [(7, 0.0, 7.0), (7, 0.5, 7.35), (0, 1.0, 0.05), (30, 1.0, 31.0)] {
            let delay = delay(after(requested), 0, jitter);
            assert_eq!(delay, Duration::from_secs_f64(seconds), "{requested} {jitter}");
        }
    }

    // ForgeRetryPolicyTests, "Verdicts"; ForgeHTTPTests.testNetworkBlipsAndServerErrorsAreTransient
    #[test]
    fn the_status_and_the_requested_wait_decide() {
        for (status, retry_after, expected) in [
            (403, None, Retry::Never),
            (403, Some("5"), after(5)),
            (403, Some("31"), Retry::Never),
            (429, None, Retry::Backoff),
            (429, Some("3"), after(3)),
            (429, Some("600"), Retry::Never),
            (500, None, Retry::Backoff),
            (503, Some("2"), after(2)),
            (503, Some("600"), Retry::Backoff),
            (302, None, Retry::Never),
            (400, None, Retry::Never),
            (401, Some("1"), Retry::Never),
            (404, None, Retry::Never),
        ] {
            let headers = retry_after
                .map(|value| (HeaderName::from_static("retry-after"), HeaderValue::from_static(value)))
                .into_iter()
                .collect();
            let status = StatusCode::from_u16(status).unwrap();
            assert_eq!(
                after_status(status, &headers, UNIX_EPOCH),
                expected,
                "{status} {retry_after:?}"
            );
        }
    }
}
