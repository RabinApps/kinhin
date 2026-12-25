//! What to do about each problem, pass after pass. The decisions of `HealingAgent.swift` and its extensions.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::Timestamp;

use super::budget::Budget;
use super::journal::{Event, Journal, Outcome, Source};
use super::playbook::{Abilities, candidates, instructions, minimum_age, remediations};
use super::remediation::{Remediation, RemediationKind, Tier};
use super::signal::Signal;

/// What the config and the engine's timings say about healing.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Policy {
    /// `healing.auto`: whether automatic repairs run without approval.
    pub is_automatic: bool,
    /// `healing.idle_reclaim: approval`: the reclaim waits for approval even then.
    pub reclaim_needs_approval: bool,
    /// `healing.max_attempts`.
    pub max_attempts: u32,
    /// The seconds between two tries of one repair for one problem.
    pub cooldown: f64,
    /// Scales [`minimum_age`]. 1 except in tests.
    pub age_scale: f64,
}

/// The time of a decision, and a random number for the id of the event it may make.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Moment {
    /// The time.
    pub now: Timestamp,
    /// The number.
    pub random: u32,
}

/// A repair to carry out now. It ends with [`Agent::finish`].
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Order {
    /// The event about it.
    pub id: String,
    /// The repair.
    pub fix: Remediation,
}

/// What to do about a problem.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Step {
    /// Nothing now.
    Wait,
    /// Carry this out.
    Run(Order),
    /// Ask the advisor, and give its answer to [`Agent::advised`].
    Ask(Question),
}

/// A problem that no rule solves.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Question {
    /// The repairs to choose from.
    pub candidates: Vec<Remediation>,
    /// What the user is told when nothing comes of it.
    base: String,
}

/// The answer of an advisor. It comes from a model, so nothing in it is trusted.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Advice {
    /// The name of a repair; `None` when it found none that fits.
    pub pick: Option<String>,
    /// Whether it is sure.
    pub is_confident: bool,
    /// Whether only the model itself says that it is sure. The repair then waits for approval.
    pub is_self_reported: bool,
    /// Why, in one sentence, without credentials.
    pub explanation: String,
    /// Which model answered.
    pub model: String,
}

/// How a repair ended.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Ending {
    /// It did what it is for.
    Succeeded,
    /// It did not.
    Failed,
    /// It could not be done now, so nothing was. That uses up no try.
    Deferred,
}

/// Why an event can be neither approved nor dismissed.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum NotOpen {
    /// There is none with that id.
    Unknown,
    /// It is not waiting for the user.
    Closed(Outcome),
}

/// Remembers the problems and what was done about them.
///
/// Each pass begins with [`settle`](Self::settle) and goes on with [`consider`](Self::consider) for every problem.
#[derive(Clone, Debug)]
pub struct Agent {
    policy: Policy,
    /// Who chooses when no rule does, for the texts.
    advisor: String,
    budget: Budget,
    journal: Journal,
    /// When each problem that is there was first seen.
    first_seen: BTreeMap<String, Timestamp>,
    /// The problems that went to the advisor or the user already.
    escalated: BTreeSet<String>,
    /// The problems the user does not want to see, until they go away.
    dismissed: BTreeSet<String>,
}

impl Agent {
    /// An agent that has seen no problem yet. `advisor` is the name of the one that is asked when no rule has an answer.
    #[must_use]
    pub fn new(policy: Policy, advisor: impl Into<String>, journal: Journal) -> Self {
        Self {
            budget: Budget::new(policy.max_attempts, policy.cooldown),
            policy,
            advisor: advisor.into(),
            journal,
            first_seen: BTreeMap::new(),
            escalated: BTreeSet::new(),
            dismissed: BTreeSet::new(),
        }
    }

    /// What happened so far.
    #[must_use]
    pub const fn journal(&self) -> &Journal {
        &self.journal
    }

    /// Takes in every problem there is now. What was open about the others is closed, and they start over when they come
    /// back.
    pub fn settle(&mut self, signals: &[Signal], now: Timestamp) {
        let live: BTreeSet<String> = signals.iter().map(Signal::key).collect();
        // A repair that is under way reports its own end.
        let is_over = |event: &Event| event.outcome != Outcome::Running && !live.contains(&event.signal.key());
        self.journal
            .close(now, Outcome::Resolved, Some("the problem went away"), is_over);
        self.first_seen.retain(|key, _| live.contains(key));
        for key in &live {
            // The clock can have been put back since.
            let first = self.first_seen.entry(key.clone()).or_insert(now);
            *first = (*first).min(now);
        }
        self.escalated.retain(|key| live.contains(key));
        self.dismissed.retain(|key| live.contains(key));
        self.budget.keep_only(&live);
    }

    /// Decides about `signal`, one of the problems [`settle`](Self::settle) was given.
    pub fn consider(&mut self, signal: &Signal, abilities: &Abilities, at: Moment) -> Step {
        let key = signal.key();
        let first = self.first_seen.get(&key).copied().unwrap_or(at.now);
        let age = f64::from(minimum_age(signal.kind)) * self.policy.age_scale;
        let is_too_new = at.now.seconds_since(first) < age;
        if is_too_new || self.dismissed.contains(&key) || self.journal.is_open(&key) {
            return Step::Wait;
        }
        self.note_what_did_not_help(signal, first, at.now);
        let (fixes, missing): (Vec<_>, Vec<_>) = remediations(signal, abilities)
            .into_iter()
            .partition(|fix| abilities.can(fix));
        let next = fixes.iter().find(|fix| !self.budget.is_exhausted(signal, fix));
        let Some(fix) = next else {
            return self.escalate(signal, &fixes, &missing, abilities, at);
        };
        if !self.budget.has_cooled_down(signal, fix, at.now) {
            return Step::Wait;
        }
        let fix = fix.clone();
        let order = self.apply(fix, Draft::new(signal, Source::Playbook), false, at);
        order.map_or(Step::Wait, Step::Run)
    }

    /// Takes in what the advisor `name` said about `signal`; `None` when it could not be asked or did not answer.
    /// Returns the repair to carry out, if there is one now.
    pub fn advised(
        &mut self,
        signal: &Signal,
        question: Question,
        advice: Option<Advice>,
        at: Moment,
    ) -> Option<Order> {
        let Question { candidates, base } = question;
        let Some(advice) = advice else {
            self.surface(Draft::new(signal, Source::Advisor), base, at);
            return None;
        };
        let mut draft = Draft::new(signal, Source::Advisor);
        draft.explanation = Some(advice.explanation);
        // Only a repair the rules allow for this problem counts, and what it is allowed to do is up to its kind.
        let is_picked = |fix: &Remediation| advice.pick.as_deref() == Some(fix.kind.as_str());
        let picked = candidates.into_iter().find(is_picked);
        match picked {
            Some(fix) if advice.is_confident => self.apply(fix, draft, advice.is_self_reported, at),
            Some(fix) => {
                let detail = format!("{base} ({} suggests: {}, but is not sure)", advice.model, fix.summary());
                self.surface(draft, detail, at);
                None
            }
            None => {
                self.surface(draft, base, at);
                None
            }
        }
    }

    /// Shows the user a problem no advisor can be asked about.
    pub fn unadvised(&mut self, signal: &Signal, question: Question, at: Moment) {
        self.surface(Draft::new(signal, Source::Playbook), question.base, at);
    }

    /// Records how the repair of the event `id` ended.
    pub fn finish(&mut self, id: &str, ending: Ending, detail: &str, now: Timestamp) {
        if ending == Ending::Deferred
            && let Some(event) = self.journal.event(id)
            && let Some(fix) = &event.remediation
        {
            self.budget.refund(&event.signal, fix);
        }
        let (outcome, detail) = match ending {
            Ending::Succeeded => (Outcome::Succeeded, detail.to_owned()),
            Ending::Failed => (Outcome::Failed, detail.to_owned()),
            Ending::Deferred => (Outcome::Expired, format!("deferred: {detail}")),
        };
        self.journal.update(id, now, |event| {
            event.outcome = outcome;
            event.detail = detail;
        });
    }

    /// The user wants the repair of the event `id`. Returns what to carry out.
    ///
    /// # Errors
    /// [`NotOpen`] when it is not waiting for approval.
    pub fn approve(&mut self, id: &str, now: Timestamp) -> Result<Order, NotOpen> {
        let event = self.journal.event(id).ok_or(NotOpen::Unknown)?;
        let fix = event.remediation.clone().filter(|_| event.outcome == Outcome::Pending);
        let fix = fix.ok_or(NotOpen::Closed(event.outcome))?;
        self.budget.record(&event.signal, &fix, now);
        self.journal.update(id, now, |event| {
            event.outcome = Outcome::Running;
            event.detail = format!("approved: {}", fix.summary());
        });
        Ok(Order { id: id.to_owned(), fix })
    }

    /// The user does not want to see the event `id`. Its problem is left alone until it goes away.
    ///
    /// # Errors
    /// [`NotOpen`] when it is not waiting for the user.
    pub fn dismiss(&mut self, id: &str, now: Timestamp) -> Result<(), NotOpen> {
        let event = self.journal.event(id).ok_or(NotOpen::Unknown)?;
        if !matches!(event.outcome, Outcome::Pending | Outcome::Surfaced) {
            return Err(NotOpen::Closed(event.outcome));
        }
        self.dismissed.insert(event.signal.key());
        self.journal.update(id, now, |event| event.outcome = Outcome::Dismissed);
        Ok(())
    }

    /// Records a repair the engine made by itself, so that all of them are in one place.
    pub fn note(&mut self, signal: &Signal, fix: Remediation, detail: String, at: Moment) {
        let mut draft = Draft::new(signal, Source::Playbook);
        draft.fix = Some(fix);
        self.append(draft, Outcome::Succeeded, detail, at);
    }

    /// The engine ends: nobody will carry out what is still open.
    pub fn expire(&mut self, now: Timestamp) {
        self.journal.close(now, Outcome::Expired, None, |_| true);
    }

    /// A repair that worked in this episode while the problem is still there after its cooldown did not help. One from an
    /// earlier episode says nothing.
    fn note_what_did_not_help(&mut self, signal: &Signal, first: Timestamp, now: Timestamp) {
        let last = self.journal.last_about(&signal.key());
        let is_recent = |event: &&Event| event.outcome == Outcome::Succeeded && event.created_at.timestamp() >= first;
        if let Some(fix) = last.filter(is_recent).and_then(|event| event.remediation.as_ref())
            && self.budget.has_cooled_down(signal, fix, now)
        {
            self.budget.exhaust(signal, fix);
        }
    }

    /// Nothing is left to try: the problem goes to the advisor or the user, once in each episode.
    fn escalate(
        &mut self,
        signal: &Signal,
        tried: &[Remediation],
        missing: &[Remediation],
        abilities: &Abilities,
        at: Moment,
    ) -> Step {
        if !self.escalated.insert(signal.key()) {
            self.surface_failed_advice(signal, at);
            return Step::Wait;
        }
        let list = |fixes: &[Remediation]| fixes.iter().map(Remediation::summary).collect::<Vec<_>>().join(", ");
        let mut base = signal.detail.clone();
        if !tried.is_empty() {
            base = format!("kinhin tried {} and the problem remains: {base}", list(tried));
        }
        if !missing.is_empty() {
            base = format!("{base} (this version of kinhin cannot {} yet)", list(missing));
        }
        let mut candidates = candidates(signal, abilities);
        candidates.retain(|fix| abilities.can(fix) && !self.budget.is_exhausted(signal, fix));
        let question = Question { candidates, base };
        if question.candidates.is_empty() {
            self.unadvised(signal, question, at);
            return Step::Wait;
        }
        Step::Ask(question)
    }

    /// What the advisor chose was done, and the problem is still there: says so once.
    fn surface_failed_advice(&mut self, signal: &Signal, at: Moment) {
        let last = self.journal.last_about(&signal.key());
        let ending = last.and_then(|event| match event.outcome {
            Outcome::Succeeded if event.source == Source::Advisor => Some("ran"),
            Outcome::Failed if event.source == Source::Advisor => Some("failed"),
            _ => None,
        });
        let fix = last.and_then(|event| event.remediation.as_ref());
        let fix = fix.filter(|fix| self.budget.has_cooled_down(signal, fix, at.now));
        let Some((fix, ending)) = fix.zip(ending) else {
            return;
        };
        let detail = format!(
            "{} chose {}, which {ending}, and the problem remains: {}",
            self.advisor,
            fix.summary(),
            signal.detail
        );
        self.surface(Draft::new(signal, Source::Advisor), detail, at);
    }

    /// Runs, queues or shows `fix`, by its tier. Returns it when it is to be carried out now.
    fn apply(&mut self, fix: Remediation, mut draft: Draft, needs_approval: bool, at: Moment) -> Option<Order> {
        draft.fix = Some(fix.clone());
        let is_held = needs_approval
            || !self.policy.is_automatic
            || (fix.kind == RemediationKind::ReclaimIdleInstances && self.policy.reclaim_needs_approval);
        let summary = fix.summary();
        match fix.kind.tier() {
            Tier::Automatic if !is_held => {
                self.budget.record(&draft.signal, &fix, at.now);
                let id = self.append(draft, Outcome::Running, summary, at);
                Some(Order { id, fix })
            }
            Tier::Automatic | Tier::Approval => {
                let detail = format!("{summary} needs approval: {}", draft.signal.detail);
                self.append(draft, Outcome::Pending, detail, at);
                None
            }
            Tier::Manual => {
                let detail = instructions(&fix, &draft.signal);
                self.surface(draft, detail, at);
                None
            }
        }
    }

    fn surface(&mut self, draft: Draft, detail: String, at: Moment) {
        self.append(draft, Outcome::Surfaced, detail, at);
    }

    fn append(&mut self, draft: Draft, outcome: Outcome, detail: String, at: Moment) -> String {
        let mut number = at.random;
        while self.journal.event(&event_id(number)).is_some() {
            number = number.wrapping_add(1);
        }
        let id = event_id(number);
        self.journal.append(Event {
            id: id.clone(),
            signal: draft.signal,
            remediation: draft.fix,
            source: draft.source,
            outcome,
            detail,
            explanation: draft.explanation,
            created_at: at.now.into(),
            updated_at: at.now.into(),
        });
        id
    }
}

fn event_id(number: u32) -> String {
    format!("h-{number:08x}")
}

/// What an event is about.
struct Draft {
    signal: Signal,
    fix: Option<Remediation>,
    source: Source,
    explanation: Option<String>,
}

impl Draft {
    fn new(signal: &Signal, source: Source) -> Self {
        Self {
            signal: signal.clone(),
            fix: None,
            source,
            explanation: None,
        }
    }
}

#[cfg(test)]
mod tests;
