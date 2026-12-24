//! What a server turned out to offer. An upgrade can change it, so nothing here holds forever.

use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use super::GiteaServer;

/// How long an answer is believed before the server is asked again: it can be upgraded, or replaced by an older one.
const RECHECK_AFTER: Duration = Duration::from_mins(10);
/// The same after the release could not be read, which is likely to pass.
const RECHECK_UNREAD_AFTER: Duration = Duration::from_mins(1);

/// Locks a value that is whole after every change, so that a panic elsewhere does not matter.
pub(super) fn lock<T>(value: &Mutex<T>) -> MutexGuard<'_, T> {
    value.lock().unwrap_or_else(PoisonError::into_inner)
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
    /// The last question had no answer. `supported` is from an earlier one.
    is_unread: bool,
    at: Duration,
}

impl OneJobSupport {
    pub(super) fn supported(&self) -> Option<bool> {
        lock(&self.answer).supported
    }

    pub(super) fn record(&self, supported: Option<bool>, now: Duration) {
        *lock(&self.answer) = Answer {
            supported,
            is_unread: supported.is_none(),
            at: now,
        };
    }

    /// Takes in the answer to a routine question. Without one, what is known stays: a server that is down for a moment
    /// must not cost the runners that wait there. Whoever registers one asks again and [records](Self::record) that.
    pub(super) fn recheck(&self, supported: Option<bool>, now: Duration) {
        let mut answer = lock(&self.answer);
        *answer = Answer {
            supported: supported.or(answer.supported),
            is_unread: supported.is_none(),
            at: now,
        };
    }

    /// Whether the last answer is old enough to ask again. Swift never asks again after a yes.
    pub(super) fn needs_recheck(&self, now: Duration) -> bool {
        let Answer { is_unread, at, .. } = *lock(&self.answer);
        let limit = if is_unread { RECHECK_UNREAD_AFTER } else { RECHECK_AFTER };
        now.saturating_sub(at) >= limit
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
    fn an_answer_is_checked_again_later_than_an_unread_release() {
        for (supported, still_good, stale) in [(Some(false), 699, 700), (Some(true), 699, 700), (None, 159, 160)] {
            let support = OneJobSupport::default();
            support.record(supported, secs(100));
            assert_eq!(support.supported(), supported);
            assert!(!support.needs_recheck(secs(still_good)), "{supported:?}");
            assert!(support.needs_recheck(secs(stale)), "{supported:?}");
        }
        let support = OneJobSupport::default();
        support.record(Some(true), secs(0));
        support.recheck(None, secs(600));
        assert_eq!(support.supported(), Some(true), "it was down for a moment");
        assert!(!support.needs_recheck(secs(659)) && support.needs_recheck(secs(660)));
        support.recheck(Some(false), secs(660));
        assert_eq!(support.supported(), Some(false), "an older server took its place");
        support.record(None, secs(661));
        assert_eq!(support.supported(), None);
    }
}
