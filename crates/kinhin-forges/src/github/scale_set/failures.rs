//! How long a listener waits after a failure.

use std::time::Duration;

use kinhin_domain::Timestamp;

use super::error::ScaleSetError;
use crate::Error;

/// The wait after the first failure. It doubles with every other.
const FIRST_PAUSE: Duration = Duration::from_secs(2);
/// The longest wait, unless GitHub asks for more.
const LONGEST_PAUSE: Duration = Duration::from_secs(30);
/// The longest wait because GitHub asks for it. A limit lasts an hour at most; looking earlier costs little.
const LONGEST_LIMIT: Duration = Duration::from_mins(15);
/// How many conflicts in a row show that somebody keeps the other session alive.
const CONFLICTS_BEFORE_HINT: u32 = 3;

/// How often something failed in a row.
#[derive(Default)]
pub(super) struct Failures {
    count: u32,
    conflicts: u32,
}

impl Failures {
    pub(super) fn note(&mut self, error: &Error) {
        let is_conflict = matches!(error, Error::ScaleSet(ScaleSetError::Conflict));
        self.conflicts = if is_conflict { self.conflicts + 1 } else { 0 };
        self.count = self.count.saturating_add(1);
    }

    /// Whether somebody seems to keep the other session alive.
    pub(super) const fn are_lasting_conflicts(&self) -> bool {
        self.conflicts >= CONFLICTS_BEFORE_HINT
    }

    /// How long to wait before the next attempt at `now`.
    pub(super) fn pause(&self, error: &Error, now: Option<Timestamp>) -> Duration {
        let doubled = 2_u32.saturating_pow(self.count.saturating_sub(1));
        let pause = FIRST_PAUSE.saturating_mul(doubled).min(LONGEST_PAUSE);
        let lifted = lifted_at(error)
            .zip(now)
            .map(|(end, now)| end.unix_seconds() - now.unix_seconds());
        let limit = lifted.and_then(|seconds| Duration::try_from_secs_f64(seconds).ok());
        limit.map_or(pause, |limit| limit.clamp(pause, LONGEST_LIMIT))
    }
}

/// When GitHub answers again, if it said so.
fn lifted_at(error: &Error) -> Option<Timestamp> {
    match error {
        Error::RateLimited { reset_at, .. } => Some(*reset_at),
        Error::ScaleSet(ScaleSetError::AdminToken(error) | ScaleSetError::Id(error)) => lifted_at(error),
        _ => None,
    }
}
