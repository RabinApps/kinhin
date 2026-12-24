//! What was repaired, waits for approval, or needs the user. `HealingEvent.swift` and `HealingJournal.swift`, without the
//! file, which the engine reads and writes.

use kinhin_domain::{Iso8601Date, Timestamp};
use serde::{Deserialize, Serialize};

use super::raw::raw_enum;
use super::remediation::Remediation;
use super::signal::Signal;

/// The most events that are kept.
const CAPACITY: usize = 100;
/// How many closed events the status shows.
const STATUS_HISTORY: usize = 10;

raw_enum! {
    /// How far an event is.
    pub enum Outcome {
        /// The repair waits for approval.
        Pending = "pending",
        /// The repair is under way.
        Running = "running",
        /// It worked. The problem may still be there.
        Succeeded = "succeeded",
        /// It did not work.
        Failed = "failed",
        /// Shown to the user, because kinhin can do nothing about it.
        Surfaced = "surfaced",
        /// The user does not want to see it.
        Dismissed = "dismissed",
        /// The problem went away before anyone did something.
        Resolved = "resolved",
        /// Open when the engine stopped, or put off before anything was done.
        Expired = "expired",
    }
}

raw_enum! {
    /// Who chose the repair.
    pub enum Source {
        /// The rules.
        Playbook = "playbook",
        /// A model, from the repairs the rules allow.
        Advisor = "advisor",
    }
}

impl Outcome {
    /// Whether it still waits for the user or for kinhin.
    #[must_use]
    pub const fn is_open(self) -> bool {
        matches!(self, Self::Pending | Self::Running | Self::Surfaced)
    }
}

/// One entry of the journal. Its JSON is that of `healing.json`.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Event {
    /// `h-` and eight hex digits, short enough to type.
    pub id: String,
    /// The problem.
    pub signal: Signal,
    /// The repair; `None` when there is none.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub remediation: Option<Remediation>,
    /// Who chose it.
    pub source: Source,
    /// How far it is.
    pub outcome: Outcome,
    /// What happened, or what the user should do.
    pub detail: String,
    /// Why the advisor chose it.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub explanation: Option<String>,
    /// When it began.
    pub created_at: Iso8601Date,
    /// When it last changed.
    pub updated_at: Iso8601Date,
}

/// The events, the oldest first.
#[derive(Clone, Debug, Default, PartialEq, Serialize)]
#[serde(transparent)]
pub struct Journal {
    events: Vec<Event>,
}

impl Journal {
    /// The events an earlier engine left, at `now`. The open ones expire: that engine is gone, and a problem that is
    /// still there is found again.
    #[must_use]
    pub fn left_behind(events: Vec<Event>, now: Timestamp) -> Self {
        let mut journal = Self { events };
        let surplus = journal.events.len().saturating_sub(CAPACITY);
        journal.events.drain(..surplus);
        journal.close(now, Outcome::Expired, None, |_| true);
        journal
    }

    /// Adds `event`. When there are too many, the oldest closed one goes: an open one still waits for somebody.
    pub(super) fn append(&mut self, event: Event) {
        self.events.push(event);
        let oldest = self.events.iter().position(|event| !event.outcome.is_open());
        if let Some(oldest) = oldest.filter(|_| self.events.len() > CAPACITY) {
            self.events.remove(oldest);
        }
    }

    /// Changes the event `id`, if it is still there.
    pub(super) fn update(&mut self, id: &str, now: Timestamp, change: impl FnOnce(&mut Event)) {
        if let Some(event) = self.events.iter_mut().find(|event| event.id == id) {
            change(event);
            event.updated_at = now.into();
        }
    }

    /// Closes the open events that `is_meant` names, with `outcome` and, if there is one, a new `detail`.
    pub(super) fn close(
        &mut self,
        now: Timestamp,
        outcome: Outcome,
        detail: Option<&str>,
        is_meant: impl Fn(&Event) -> bool,
    ) {
        let open = self.events.iter_mut().filter(|event| event.outcome.is_open());
        for event in open.filter(|event| is_meant(event)) {
            event.outcome = outcome;
            event.updated_at = now.into();
            if let Some(detail) = detail {
                detail.clone_into(&mut event.detail);
            }
        }
    }

    pub(super) fn event(&self, id: &str) -> Option<&Event> {
        self.events.iter().find(|event| event.id == id)
    }

    /// The newest event about the problem `key`.
    pub(super) fn last_about(&self, key: &str) -> Option<&Event> {
        self.events.iter().rev().find(|event| event.signal.key() == key)
    }

    pub(super) fn is_open(&self, key: &str) -> bool {
        let mut open = self.events.iter().filter(|event| event.outcome.is_open());
        open.any(|event| event.signal.key() == key)
    }

    /// How many repairs wait for approval.
    #[must_use]
    pub fn pending(&self) -> usize {
        let pending = self.events.iter().filter(|event| event.outcome == Outcome::Pending);
        pending.count()
    }

    /// Every event, the newest first.
    #[must_use]
    pub fn newest_first(&self) -> Vec<Event> {
        self.events.iter().rev().cloned().collect()
    }

    /// What the status shows: every open event and the newest closed ones, the newest first.
    #[must_use]
    pub fn for_status(&self) -> Vec<Event> {
        let mut closed = 0;
        let is_shown = |event: &&Event| {
            closed += usize::from(!event.outcome.is_open());
            event.outcome.is_open() || closed <= STATUS_HISTORY
        };
        self.events.iter().rev().filter(is_shown).cloned().collect()
    }
}

/// `HealingJournalTests`, without the file.
#[cfg(test)]
mod tests {
    use super::*;
    use crate::healing::{RemediationKind, SignalKind};

    fn at(seconds: f64) -> Timestamp {
        Timestamp::from_unix_seconds(seconds).unwrap()
    }

    fn event(id: &str, outcome: Outcome) -> Event {
        Event {
            id: id.to_owned(),
            signal: Signal::new(SignalKind::DiskPressure, "full"),
            remediation: Some(Remediation::new(RemediationKind::PruneImages, None)),
            source: Source::Playbook,
            outcome,
            detail: "x".to_owned(),
            explanation: None,
            created_at: at(0.0).into(),
            updated_at: at(0.0).into(),
        }
    }

    #[test]
    fn a_full_journal_drops_the_oldest_closed_event() {
        let mut journal = Journal::default();
        journal.append(event("open", Outcome::Surfaced));
        for _ in 0..120 {
            journal.append(event("closed", Outcome::Succeeded));
        }
        assert_eq!(journal.events.len(), CAPACITY);
        assert_eq!(journal.events[0].id, "open");
        let left = Journal::left_behind(vec![event("x", Outcome::Failed); 130], at(1.0));
        assert_eq!(left.events.len(), CAPACITY);
    }

    #[test]
    fn what_an_earlier_engine_left_open_expires() {
        let outcomes = [
            Outcome::Pending,
            Outcome::Surfaced,
            Outcome::Running,
            Outcome::Succeeded,
        ];
        let left = outcomes.map(|outcome| event("x", outcome)).to_vec();
        let journal = Journal::left_behind(left, at(5.0));
        let seen: Vec<_> = journal
            .events
            .iter()
            .map(|event| (event.outcome, event.updated_at.timestamp()))
            .collect();
        let expired = (Outcome::Expired, at(5.0));
        assert_eq!(seen, [expired, expired, expired, (Outcome::Succeeded, at(0.0))]);
    }

    #[test]
    fn the_status_shows_open_events_and_the_newest_closed_ones() {
        let mut journal = Journal::default();
        journal.append(event("open", Outcome::Pending));
        for number in 0..30 {
            journal.append(event(&number.to_string(), Outcome::Succeeded));
        }
        let shown = journal.for_status();
        assert_eq!(shown.len(), 11);
        assert_eq!((shown[0].id.as_str(), shown[10].id.as_str()), ("29", "open"));
        assert_eq!(journal.newest_first().len(), 31);
        assert_eq!(journal.pending(), 1);
    }

    /// The fixture the Swift tests read too.
    #[test]
    fn the_file_of_the_swift_engine_is_read_and_written_the_same() {
        let text = include_str!("../../../../Tests/Fixtures/state/healing.json");
        let events: Vec<Event> = serde_json::from_str(text).unwrap();
        assert_eq!(events[0].signal.key(), "instance_gone:kinhin-1797000000-a1b2");
        let journal = Journal::left_behind(events, at(0.0));
        let written = serde_json::to_value(&journal).unwrap();
        assert_eq!(written, serde_json::from_str::<serde_json::Value>(text).unwrap());
    }
}
