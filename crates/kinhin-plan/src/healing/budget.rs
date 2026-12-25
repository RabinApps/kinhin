//! How often one repair is tried for one problem. `HealingBudget.swift`.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::Timestamp;

use super::remediation::Remediation;
use super::signal::{Signal, key};

#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct Entry {
    attempts: u32,
    last: Option<Timestamp>,
}

/// Counts the tries, so that a repair that does not help is not repeated for ever. When they are used up the problem goes
/// to the advisor or the user. A problem that went away starts over.
#[derive(Clone, Debug, PartialEq)]
pub(super) struct Budget {
    max_attempts: u32,
    /// The seconds between two tries of one repair for one problem.
    cooldown: f64,
    /// By the key of the problem and that of the repair.
    entries: BTreeMap<(String, String), Entry>,
}

impl Budget {
    /// At least one try is always allowed.
    pub(super) fn new(max_attempts: u32, cooldown: f64) -> Self {
        Self {
            max_attempts: max_attempts.max(1),
            cooldown,
            entries: BTreeMap::new(),
        }
    }

    /// Whether every try was used.
    pub(super) fn is_exhausted(&self, signal: &Signal, fix: &Remediation) -> bool {
        self.entry(signal, fix).attempts >= self.max_attempts
    }

    /// Whether the last try is long enough ago, or there was none. One in the future is from before the clock was put back.
    pub(super) fn has_cooled_down(&self, signal: &Signal, fix: &Remediation, now: Timestamp) -> bool {
        let last = self.entry(signal, fix).last;
        last.is_none_or(|last| !(0.0..self.cooldown).contains(&now.seconds_since(last)))
    }

    pub(super) fn record(&mut self, signal: &Signal, fix: &Remediation, now: Timestamp) {
        let entry = self.entry_mut(signal, fix);
        entry.attempts = entry.attempts.saturating_add(1);
        entry.last = Some(now);
    }

    /// Gives the last try back: it did nothing. Its time stays, so that the next one still waits.
    pub(super) fn refund(&mut self, signal: &Signal, fix: &Remediation) {
        let entry = self.entry_mut(signal, fix);
        entry.attempts = entry.attempts.saturating_sub(1);
    }

    /// Uses up every try: the repair worked and did not help.
    pub(super) fn exhaust(&mut self, signal: &Signal, fix: &Remediation) {
        let max = self.max_attempts;
        self.entry_mut(signal, fix).attempts = max;
    }

    /// Forgets the problems that are not in `live`.
    pub(super) fn keep_only(&mut self, live: &BTreeSet<String>) {
        self.entries.retain(|(signal, _), _| live.contains(signal));
    }

    fn entry(&self, signal: &Signal, fix: &Remediation) -> Entry {
        self.entries.get(&pair(signal, fix)).copied().unwrap_or_default()
    }

    fn entry_mut(&mut self, signal: &Signal, fix: &Remediation) -> &mut Entry {
        self.entries.entry(pair(signal, fix)).or_default()
    }
}

fn pair(signal: &Signal, fix: &Remediation) -> (String, String) {
    (signal.key(), key(fix.kind.as_str(), fix.subject.as_deref()))
}

/// `HealingBudgetTests`.
#[cfg(test)]
mod tests {
    use super::*;
    use crate::healing::{RemediationKind, SignalKind};

    fn at(seconds: f64) -> Timestamp {
        Timestamp::from_unix_seconds(1_000_000.0 + seconds).unwrap()
    }

    fn pair() -> (Signal, Remediation) {
        let signal = Signal::new(SignalKind::DiskPressure, "full");
        (signal, Remediation::new(RemediationKind::PruneToolchainCache, None))
    }

    #[test]
    fn tries_are_counted_and_spaced() {
        let (signal, fix) = pair();
        let mut budget = Budget::new(2, 60.0);
        assert!(budget.has_cooled_down(&signal, &fix, at(0.0)));
        budget.record(&signal, &fix, at(0.0));
        assert!(!budget.has_cooled_down(&signal, &fix, at(30.0)));
        assert!(budget.has_cooled_down(&signal, &fix, at(60.0)));
        assert!(
            budget.has_cooled_down(&signal, &fix, at(-1.0)),
            "the clock was put back"
        );
        assert!(!budget.is_exhausted(&signal, &fix));
        budget.record(&signal, &fix, at(60.0));
        assert!(budget.is_exhausted(&signal, &fix));
    }

    #[test]
    fn a_refund_gives_the_try_back_but_keeps_its_time() {
        let (signal, fix) = pair();
        let mut budget = Budget::new(1, 60.0);
        budget.record(&signal, &fix, at(0.0));
        budget.refund(&signal, &fix);
        assert!(!budget.is_exhausted(&signal, &fix));
        assert!(!budget.has_cooled_down(&signal, &fix, at(30.0)));
        budget.refund(&signal, &fix);
        budget.record(&signal, &fix, at(60.0));
        assert!(budget.is_exhausted(&signal, &fix), "nothing is given back twice");
    }

    #[test]
    fn a_repair_that_did_not_help_is_used_up_at_once() {
        let (signal, fix) = pair();
        let mut budget = Budget::new(3, 0.0);
        budget.exhaust(&signal, &fix);
        assert!(budget.is_exhausted(&signal, &fix));
    }

    #[test]
    fn each_problem_and_repair_has_its_own_tries() {
        let (signal, fix) = pair();
        let mut budget = Budget::new(0, 0.0);
        assert!(!budget.is_exhausted(&signal, &fix), "at least one try");
        budget.record(&signal, &fix, at(0.0));
        let other = Remediation::new(RemediationKind::PruneImages, None);
        assert!(!budget.is_exhausted(&signal, &other));
        assert!(!budget.is_exhausted(&signal.clone().about("x"), &fix));

        budget.keep_only(&BTreeSet::from([signal.key()]));
        assert!(budget.is_exhausted(&signal, &fix));
        budget.keep_only(&BTreeSet::new());
        assert!(
            !budget.is_exhausted(&signal, &fix),
            "a problem that went away starts over"
        );
    }
}
