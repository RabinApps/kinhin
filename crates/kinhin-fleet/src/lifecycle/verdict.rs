//! What the runner list of a forge says about one instance. The rules of `awaitRunnerExit` in `FleetLifecycle.swift`,
//! without its waits: a list goes in, and what to do comes out.
//!
//! The usual list is a few seconds old. It can only raise a [`Question`], which a fresh list answers, so nothing is
//! removed because of an old one.

use std::collections::BTreeSet;
use std::time::Duration;

use kinhin_domain::{ForgeRunner, VmPhase};
use tokio::time::Instant;

/// What an instance seems to need.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Question {
    /// Every runner has worked and is gone.
    Gone,
    /// Every runner has been idle for long enough.
    Idle,
    /// Some runner did not come online in time.
    Missing,
}

/// What a fresh list says about a [`Question`].
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) enum Answer {
    /// Go on watching.
    Keep,
    /// The work is done.
    Finished,
    /// No runner came online.
    NeverRegistered,
    /// Some runners never came online. The instance goes on with the others.
    Partial {
        /// How many are missing.
        missing: usize,
        /// How many are left.
        left: usize,
    },
}

/// What a list shows.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct Sight {
    /// `ready` or `busy`; `None` when no runner is listed.
    pub(super) phase: Option<VmPhase>,
    pub(super) question: Option<Question>,
}

/// What was seen of the runners of one instance.
pub(super) struct Verdict {
    names: Vec<String>,
    /// The server removes the runner after its job, so one that is gone has finished, even if no list showed it online.
    is_one_job: bool,
    idle_grace: Duration,
    /// When every runner has to be online.
    deadline: Instant,
    /// The runners the instance still answers for. One that misses the deadline is dropped, and taken back when it comes
    /// online late.
    expected: BTreeSet<String>,
    /// The runners that were online once.
    online: BTreeSet<String>,
    /// The runners a fresh list showed at work, online or not.
    serving: BTreeSet<String>,
    idle_since: Option<Instant>,
}

impl Verdict {
    pub(super) fn new(names: Vec<String>, is_one_job: bool, idle_grace: Duration, deadline: Instant) -> Self {
        Self {
            expected: names.iter().cloned().collect(),
            names,
            is_one_job,
            idle_grace,
            deadline,
            online: BTreeSet::new(),
            serving: BTreeSet::new(),
            idle_since: None,
        }
    }

    /// Whether some runner was online.
    pub(super) fn has_been_online(&self) -> bool {
        !self.online.is_empty()
    }

    /// Takes in a list that may be a few seconds old.
    pub(super) fn look(&mut self, runners: &[ForgeRunner], now: Instant) -> Sight {
        self.admit(runners);
        let live: Vec<_> = runners.iter().filter(|runner| self.expects(runner)).collect();
        let is_busy = live.iter().any(|runner| runner.busy);
        let is_present = !live.is_empty();
        if is_busy {
            self.idle_since = None;
        }
        let question = if !is_present && self.is_finished() {
            Some(Question::Gone)
        } else if !self.is_complete() {
            (now > self.deadline).then_some(Question::Missing)
        } else if is_present && !is_busy {
            let since = *self.idle_since.get_or_insert(now);
            (now - since >= self.idle_grace).then_some(Question::Idle)
        } else {
            None
        };
        let phase = if is_busy { VmPhase::Busy } else { VmPhase::Ready };
        Sight {
            phase: is_present.then_some(phase),
            question,
        }
    }

    /// Nobody could answer the question: idleness is counted anew.
    pub(super) fn unanswered(&mut self) {
        self.idle_since = None;
    }

    /// Answers a question from a fresh list.
    pub(super) fn answer(&mut self, question: Question, fresh: &[ForgeRunner]) -> Answer {
        let busy = fresh.iter().filter(|runner| runner.busy);
        self.serving.extend(busy.map(|runner| runner.name.clone()));
        let took_back = self.admit(fresh);
        let is_kept = match question {
            Question::Gone => fresh.iter().any(|runner| self.expects(runner)),
            Question::Idle => took_back || fresh.iter().any(|runner| runner.busy && self.expects(runner)),
            Question::Missing => return self.answer_missing(fresh),
        };
        if is_kept {
            self.idle_since = None;
            Answer::Keep
        } else {
            Answer::Finished
        }
    }

    /// A runner that is missing on its own must not cost the ones that are there.
    fn answer_missing(&mut self, fresh: &[ForgeRunner]) -> Answer {
        let missing: BTreeSet<_> = self
            .expected
            .iter()
            .filter(|name| !self.online.contains(*name) && self.is_missing(name, fresh))
            .cloned()
            .collect();
        // Every other runner that was not seen online has finished.
        if missing.is_empty() {
            return Answer::Keep;
        }
        let is_up = |runner: &ForgeRunner| (runner.online || runner.busy) && self.expects(runner);
        if !fresh.iter().any(is_up) {
            return Answer::NeverRegistered;
        }
        self.expected.retain(|name| !missing.contains(name));
        self.serving.retain(|name| !missing.contains(name));
        Answer::Partial {
            missing: missing.len(),
            left: self.expected.len(),
        }
    }

    /// Whether `name`, which was never online, failed to register: it does not work, and it did not finish either. Only
    /// a one-job runner that is gone from the list has finished.
    fn is_missing(&self, name: &str, fresh: &[ForgeRunner]) -> bool {
        let runner = fresh.iter().find(|runner| runner.name == name);
        runner.map_or(!self.is_one_job, |runner| !runner.busy)
    }

    /// Takes in what a list shows. Returns whether a runner that was dropped is back; it gets the whole idle time.
    fn admit(&mut self, runners: &[ForgeRunner]) -> bool {
        let online = runners.iter().filter(|runner| runner.online);
        self.online.extend(online.map(|runner| runner.name.clone()));
        let before = self.expected.len();
        let back = self
            .names
            .iter()
            .filter(|name| self.online.contains(*name) || self.serving.contains(*name));
        self.expected.extend(back.cloned());
        let took_back = self.expected.len() > before;
        if took_back {
            self.idle_since = None;
        }
        took_back
    }

    fn expects(&self, runner: &ForgeRunner) -> bool {
        self.expected.contains(&runner.name)
    }

    /// Whether every runner was online.
    fn is_complete(&self) -> bool {
        self.expected.is_subset(&self.online)
    }

    /// Whether every runner has finished if none is listed. The registration of a one-job runner succeeded, so it was
    /// listed once.
    fn is_finished(&self) -> bool {
        self.is_complete() || self.is_one_job
    }
}

#[cfg(test)]
mod tests;
