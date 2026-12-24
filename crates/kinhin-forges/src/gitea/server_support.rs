//! What a server turned out to offer. An upgrade can change it, so nothing here holds forever.

use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use super::GiteaServer;

/// How long the lack of a feature is believed before the server is asked again.
const RECHECK_AFTER: Duration = Duration::from_mins(10);
/// The same after the release could not be read, which is likely to pass.
const RECHECK_UNREAD_AFTER: Duration = Duration::from_mins(1);

/// Locks a value that is whole after every change, so that a panic elsewhere does not matter.
pub(super) fn lock<T>(value: &Mutex<T>) -> MutexGuard<'_, T> {
    value.lock().unwrap_or_else(PoisonError::into_inner)
}

/// An endpoint the server may lack. A 404 is remembered, so that it is not asked for on every poll.
#[derive(Default)]
pub(super) struct Absence {
    since: Mutex<Option<Duration>>,
}

impl Absence {
    /// Whether the endpoint is known to be missing at `now`.
    pub(super) fn is_known(&self, now: Duration) -> bool {
        let mut since = lock(&self.since);
        *since = since.filter(|since| now.saturating_sub(*since) < RECHECK_AFTER);
        since.is_some()
    }

    pub(super) fn record(&self, now: Duration) {
        *lock(&self.since) = Some(now);
    }
}

/// Whether the server can hold a `strict` runner to one job: Gitea from 1.24 and Forgejo from 15 register it as ephemeral.
/// An older one ignores the flag and keeps the runner's credentials good for any later job, also after its instance is
/// deleted, so `strict` starts no runner for it.
#[derive(Default)]
pub(super) struct OneJobSupport {
    answer: Mutex<Answer>,
}

#[derive(Clone, Copy, Default)]
struct Answer {
    /// `None` when the release could not be read.
    supported: Option<bool>,
    at: Duration,
}

impl OneJobSupport {
    pub(super) fn supported(&self) -> Option<bool> {
        lock(&self.answer).supported
    }

    pub(super) fn record(&self, supported: Option<bool>, now: Duration) {
        *lock(&self.answer) = Answer { supported, at: now };
    }

    /// Whether the last answer is old enough to ask again: the server may have been upgraded, or be readable now.
    pub(super) fn needs_recheck(&self, now: Duration) -> bool {
        let Answer { supported, at } = *lock(&self.answer);
        let age = now.saturating_sub(at);
        match supported {
            Some(true) => false,
            Some(false) => age >= RECHECK_AFTER,
            None => age >= RECHECK_UNREAD_AFTER,
        }
    }
}

/// Whether the release `version` is one of Forgejo, which adds the Gitea API it offers: `15.0.0+gitea-1.22.0`.
pub(super) fn is_forgejo(version: &str) -> bool {
    version.contains("+gitea-")
}

/// Whether the release `version` holds a runner to one job. `None` when it cannot be read.
///
/// Gitea says `1.24.0`, and `28.5.0` since 1.27.
pub(super) fn limits_runners_to_one_job(version: &str, server: GiteaServer) -> Option<bool> {
    let mut numbers = version
        .split(|character: char| !character.is_ascii_digit())
        .filter(|part| !part.is_empty())
        .map(|part| part.parse::<u32>().ok());
    let major = numbers.next()??;
    let minor = numbers.next()??;
    if is_forgejo(version) {
        Some(major >= 15)
    } else if major == 1 {
        Some(minor >= 24)
    } else if server == GiteaServer::Forgejo {
        Some(major >= 15)
    } else {
        // Gitea went from 1.27 to 28.0: no release of it has a major in between.
        (major >= 28).then_some(true)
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

    // OneJobRunnerTests, the version table
    #[test]
    fn the_release_says_whether_a_runner_is_held_to_one_job() {
        use GiteaServer::{Forgejo, Gitea};
        for (version, server, expected) in [
            ("1.24.0", Gitea, Some(true)),
            ("1.23.8", Gitea, Some(false)),
            ("1.27.0+dev-12-gabc", Gitea, Some(true)),
            ("28.5.0", Gitea, Some(true)),
            ("v1.25.5", Gitea, Some(true)),
            ("5.0.0", Gitea, None),
            ("15.0.0+gitea-1.22.0", Forgejo, Some(true)),
            ("15.0.0+gitea-1.22.0", Gitea, Some(true)),
            ("11.0.3+gitea-1.22.0", Forgejo, Some(false)),
            ("15.0.0", Forgejo, Some(true)),
            ("14.0.0", Forgejo, Some(false)),
            ("28", Gitea, None),
            ("99999999999.1", Gitea, None),
            ("1.99999999999", Gitea, None),
            ("", Gitea, None),
            ("development", Gitea, None),
        ] {
            assert_eq!(
                limits_runners_to_one_job(version, server),
                expected,
                "{version} {server:?}"
            );
        }
    }

    // OneJobRunnerTests, when the release is read again
    #[test]
    fn a_refusal_is_checked_again_later_than_an_unread_release() {
        for (supported, still_good, stale) in [(Some(false), 699, 700), (None, 159, 160)] {
            let support = OneJobSupport::default();
            support.record(supported, secs(100));
            assert_eq!(support.supported(), supported);
            assert!(!support.needs_recheck(secs(still_good)), "{supported:?}");
            assert!(support.needs_recheck(secs(stale)), "{supported:?}");
        }
        let support = OneJobSupport::default();
        support.record(Some(true), secs(0));
        assert!(!support.needs_recheck(secs(1_000_000)), "servers are not downgraded");
    }
}
