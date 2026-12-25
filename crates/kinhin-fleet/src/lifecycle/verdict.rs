//! What the runner list of a forge says about one instance. The rules of `awaitRunnerExit` in `FleetLifecycle.swift`,
//! without its waits: a list goes in, and what to do comes out.
//!
//! The usual list is a few seconds old. It can only raise a [`Question`], which a fresh list answers, so nothing is
//! removed because of an old one.

use std::collections::BTreeSet;
use std::time::Duration;

use kinhin_domain::{ForgeExitSemantics, ForgeRunner, VmPhase};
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
    /// The forge removes a runner after its job, so one that was listed and is gone has finished, even if no list
    /// showed it online.
    leaves: bool,
    /// How long idle runners wait for another job; `None` on a forge that removes them after one.
    idle_grace: Option<Duration>,
    /// Its runners take one job after another, so being idle is no end.
    is_kept_when_idle: bool,
    /// When every runner has to be online.
    deadline: Instant,
    /// The runners the instance still answers for. One that misses the deadline is dropped, and taken back when it comes
    /// online late.
    expected: BTreeSet<String>,
    /// The runners that were listed once, online or not, and those the forge says have finished.
    listed: BTreeSet<String>,
    /// The runners the forge says have finished a job.
    reported: BTreeSet<String>,
    /// The runners that were online once.
    online: BTreeSet<String>,
    /// The runners a fresh list showed at work, online or not.
    serving: BTreeSet<String>,
    idle_since: Option<Instant>,
}

impl Verdict {
    /// The runners `names` of a forge with these `semantics`. With `is_one_job` its server removes them after their job
    /// whatever the semantics say, and they were listed: the script fails when a registration does.
    pub(super) fn new(
        names: Vec<String>,
        semantics: ForgeExitSemantics,
        is_one_job: bool,
        idle: Duration,
        deadline: Instant,
    ) -> Self {
        let deregisters = semantics == ForgeExitSemantics::Deregisters;
        let expected: BTreeSet<_> = names.iter().cloned().collect();
        Self {
            listed: if is_one_job { expected.clone() } else { BTreeSet::new() },
            expected,
            names,
            leaves: deregisters || is_one_job,
            idle_grace: (!deregisters).then_some(idle),
            is_kept_when_idle: false,
            deadline,
            reported: BTreeSet::new(),
            online: BTreeSet::new(),
            serving: BTreeSet::new(),
            idle_since: None,
        }
    }

    /// With `is_kept` the runners take one job after another, and only their end is that of the instance.
    pub(super) fn kept_when_idle(self, is_kept: bool) -> Self {
        Self {
            is_kept_when_idle: is_kept,
            ..self
        }
    }

    /// Whether some runner was online, or worked without being seen.
    pub(super) fn has_worked(&self) -> bool {
        !(self.online.is_empty() && self.reported.is_empty())
    }

    /// The runners the instance answers for.
    pub(super) fn expected(&self) -> Vec<String> {
        self.expected.iter().cloned().collect()
    }

    /// The instance does not answer for the runner `name` any more: it has finished, and is not in it.
    pub(super) fn forget(&mut self, name: &str) {
        self.names.retain(|known| known != name);
        self.expected.remove(name);
        self.serving.remove(name);
    }

    /// The runners that no list showed yet, not even `runners`. On a forge that removes them after their job, one may
    /// have come and gone between two lists, which only the forge can tell. Empty on the others.
    pub(super) fn unseen(&mut self, runners: &[ForgeRunner]) -> Vec<String> {
        self.note(runners);
        let has_grace = self.idle_grace.is_some();
        let unseen = self.expected.difference(&self.listed).filter(|_| !has_grace);
        unseen.cloned().collect()
    }

    /// Whether every runner had to be online by now.
    pub(super) fn is_overdue(&self, now: Instant) -> bool {
        now > self.deadline
    }

    /// Takes in which runners the forge says have finished a job.
    pub(super) fn report(&mut self, finished: BTreeSet<String>) {
        self.listed.extend(finished.iter().cloned());
        self.reported.extend(finished);
    }

    /// Whether the forge said that some runner has finished a job.
    pub(super) fn has_reports(&self) -> bool {
        !self.reported.is_empty()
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
            self.is_overdue(now).then_some(Question::Missing)
        } else {
            let grace = self
                .idle_grace
                .filter(|_| is_present && !is_busy && !self.is_kept_when_idle);
            let is_over = grace.is_some_and(|grace| now - *self.idle_since.get_or_insert(now) >= grace);
            is_over.then_some(Question::Idle)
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

    /// Whether `name`, which was never online, failed to register: it does not work, and it did not finish either. One
    /// has finished only when it is gone from a list it was on, on a forge that takes it off.
    fn is_missing(&self, name: &str, fresh: &[ForgeRunner]) -> bool {
        let runner = fresh.iter().find(|runner| runner.name == name);
        runner.map_or(!(self.leaves && self.listed.contains(name)), |runner| !runner.busy)
    }

    /// Takes in what a list shows. Returns whether a runner that was dropped is back; it gets the whole idle time.
    fn admit(&mut self, runners: &[ForgeRunner]) -> bool {
        self.note(runners);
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

    fn note(&mut self, runners: &[ForgeRunner]) {
        self.listed.extend(runners.iter().map(|runner| runner.name.clone()));
    }

    fn expects(&self, runner: &ForgeRunner) -> bool {
        self.expected.contains(&runner.name)
    }

    /// Whether every runner was online.
    fn is_complete(&self) -> bool {
        self.expected.is_subset(&self.online)
    }

    /// Whether every runner has finished if none is listed.
    fn is_finished(&self) -> bool {
        self.is_complete() || self.leaves && self.expected.is_subset(&self.listed)
    }
}

#[cfg(test)]
mod tests;
