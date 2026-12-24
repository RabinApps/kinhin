//! Which runs start now, without a clock, a file or a process. The decisions of `TaskScheduler.swift`.
//!
//! One pass starts what waits, then what was asked for, then what is due. A run that is due more than [`GRACE`] ago was
//! missed: the machine was asleep, kinhin did not run, or the clock was set forward. `missed:` says what happens then.

use std::collections::{BTreeMap, BTreeSet};
use std::time::Duration;

use kinhin_config::{MissedRuns, Task, TaskConcurrency, TaskSchedule};
use kinhin_domain::{Iso8601Date, RedactedText, Redactor, Timestamp};
use kinhin_fleet::Alert;

use super::{
    PendingRun, RunReason, RunRecord, RunStatus, RunTrigger, ScheduleState, SkipReason, count_runs, describe_schedule,
    next_run,
};

/// The longest time between two passes.
pub(super) const LONGEST_PAUSE: Duration = Duration::from_secs(5);
/// The shortest.
const SHORTEST_PAUSE: Duration = Duration::from_secs(1);
/// How many seconds late a run may start without being a missed one.
const GRACE: f64 = 120.0;
/// How many runs of a task with `concurrency: queue` may wait.
const MOST_WAITING: usize = 10;
/// The most missed runs that are counted.
const MOST_COUNTED: i64 = 1_000;

/// The time and what the user switched off, for one pass.
#[derive(Clone, Debug)]
pub(super) struct Moment {
    pub(super) now: Timestamp,
    /// The tasks that the schedule does not start.
    pub(super) disabled: BTreeSet<String>,
    /// Nothing starts, because a restart waits for what runs.
    pub(super) is_draining: bool,
}

/// What a pass asks for.
#[derive(Clone, Debug, PartialEq)]
pub(super) enum Step {
    /// Start a run.
    Start { task: Box<Task>, run: PendingRun },
    /// Write down a run that does not take place.
    Note {
        task: String,
        run: PendingRun,
        status: RunStatus,
        reason: RunReason,
    },
    /// Log this: something that was asked for has no task any more.
    Warn(String),
}

/// Why a run that was asked for does not start.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum RunRefusal {
    /// There is no such task.
    #[error("no task named '{0}' (tasks: in the config)")]
    UnknownTask(String),
    /// It is running, and must not overlap itself.
    #[error("task '{0}' is already running (concurrency: forbid)")]
    AlreadyRunning(String),
    /// The daemon ends.
    #[error("kinhin is stopping")]
    Stopping,
}

/// The tasks, when each runs next, and what runs and waits now.
#[derive(Debug, Default)]
pub(super) struct Timetable {
    tasks: Vec<Task>,
    /// `tasks` is what the config says now, not what it said when it was last good.
    is_current: bool,
    states: BTreeMap<String, ScheduleState>,
    waiting: BTreeMap<String, Vec<PendingRun>>,
    running: BTreeMap<String, usize>,
}

impl Timetable {
    /// Goes on where the last daemon stopped.
    pub(super) fn new(states: BTreeMap<String, ScheduleState>, waiting: BTreeMap<String, Vec<PendingRun>>) -> Self {
        Self {
            states,
            waiting,
            ..Self::default()
        }
    }

    /// Takes the tasks of the config, or with `None` keeps those it had, because the config cannot be used now.
    pub(super) fn set_tasks(&mut self, tasks: Option<Vec<Task>>) {
        self.is_current = tasks.is_some();
        if let Some(tasks) = tasks {
            self.tasks = tasks;
        }
    }

    pub(super) const fn states(&self) -> &BTreeMap<String, ScheduleState> {
        &self.states
    }

    /// The runs that wait, by task. No list is empty.
    pub(super) const fn waiting(&self) -> &BTreeMap<String, Vec<PendingRun>> {
        &self.waiting
    }

    /// One pass. `requests` are the tasks that `kinhin task run` asked for.
    pub(super) fn pass(&mut self, moment: &Moment, requests: &[String]) -> Vec<Step> {
        self.pass_waiting_slots(moment.now);
        let mut steps = self.start_waiting(moment);
        for name in requests {
            match self.task(name) {
                Some(task) => steps.extend(self.start(task, by_hand(), moment)),
                None => steps.push(Step::Warn(format!("ignoring a request to run unknown task '{name}'"))),
            }
        }
        for task in self.tasks.clone() {
            if let Some(schedule) = &task.schedule {
                steps.extend(self.start_due(&task, schedule, moment));
            }
        }
        steps
    }

    /// How long nothing is due after `now`.
    pub(super) fn pause(&self, now: Timestamp) -> Duration {
        let scheduled = self.tasks.iter().filter(|task| task.schedule.is_some());
        let next = scheduled.filter_map(|task| self.states.get(&task.name)?.next_run);
        let wait = next.min().map(|next| next.timestamp().seconds_since(now));
        // A time that has passed is no duration.
        let wait = wait.map(|wait| Duration::try_from_secs_f64(wait).unwrap_or_default());
        wait.map_or(LONGEST_PAUSE, |wait| wait.clamp(SHORTEST_PAUSE, LONGEST_PAUSE))
    }

    /// A run that the user asks for now.
    pub(super) fn run_now(&mut self, name: &str, moment: &Moment) -> Result<Option<Step>, RunRefusal> {
        let task = self
            .task(name)
            .ok_or_else(|| RunRefusal::UnknownTask(name.to_owned()))?;
        if task.concurrency == TaskConcurrency::Forbid && self.is_running(name) {
            return Err(RunRefusal::AlreadyRunning(name.to_owned()));
        }
        Ok(self.start(task, by_hand(), moment))
    }

    /// Takes the end of a run. What waited for it starts with the next pass. Without a record nobody knows how it ended.
    pub(super) fn finished(&mut self, task: &str, run: Option<&RunRecord>) {
        let others = self.running.remove(task).unwrap_or_default().saturating_sub(1);
        if others > 0 {
            self.running.insert(task.to_owned(), others);
        }
        // One that another process kept out says nothing about the task.
        let Some(run) = run.filter(|run| run.status != RunStatus::Skipped) else {
            return;
        };
        let state = self.states.entry(task.to_owned()).or_default();
        state.last_run_id = Some(run.id.clone());
        state.last_status = Some(run.status);
        state.last_run_at = run.ended_at;
        state.last_reason.clone_from(&run.reason);
        if run.status == RunStatus::Succeeded {
            state.last_success_at = run.ended_at;
        }
    }

    /// The tasks that want an alert: those whose last run failed or was missed.
    pub(super) fn alerts(&self, disabled: &BTreeSet<String>, redactor: &dyn Redactor) -> Vec<Alert> {
        let watched = self
            .tasks
            .iter()
            .filter(|task| task.notify && !disabled.contains(&task.name));
        let alerts = watched.filter_map(|task| {
            let state = self.states.get(&task.name)?;
            let status = state.last_status.filter(|status| status.is_failure())?;
            let reason = state.last_reason.as_ref().map(RunReason::describe);
            let reason = reason.unwrap_or_else(|| status.as_str().to_owned());
            Some(Alert {
                source: format!("task:{}", task.name),
                message: RedactedText::new(&format!("task {}: {reason}", task.name), redactor),
            })
        });
        alerts.collect()
    }

    fn task(&self, name: &str) -> Option<Task> {
        self.tasks.iter().find(|task| task.name == name).cloned()
    }

    fn is_running(&self, name: &str) -> bool {
        self.running.contains_key(name)
    }

    /// A waiting run has its time already. A daemon that ended between saving the queue and saving the times would start
    /// it a second time otherwise.
    fn pass_waiting_slots(&mut self, now: Timestamp) {
        for (name, runs) in &self.waiting {
            let task = self.tasks.iter().find(|task| task.name == *name);
            let schedule = task.and_then(|task| task.schedule.as_ref());
            let Some((schedule, state)) = schedule.zip(self.states.get_mut(name)) else {
                continue;
            };
            for run in runs {
                let is_ahead = |slot: &Iso8601Date| state.next_run.is_some_and(|next| next <= *slot);
                if let Some(slot) = run.scheduled_for.filter(is_ahead) {
                    // One that makes up for missed runs stands for all of them up to now.
                    let is_catch_up = run.trigger == RunTrigger::CatchUp;
                    let from = if is_catch_up { now } else { slot.timestamp() };
                    state.next_run = next_run(schedule, from).map(Into::into);
                }
            }
        }
    }

    /// Drops the runs of paused tasks, except those that were asked for by hand.
    fn drop_paused(&mut self, disabled: &BTreeSet<String>) {
        for (name, runs) in &mut self.waiting {
            runs.retain(|run| run.trigger == RunTrigger::Manual || !disabled.contains(name));
        }
        self.waiting.retain(|_, runs| !runs.is_empty());
    }

    /// Starts what a drain, an earlier run or the daemon before this one left waiting.
    fn start_waiting(&mut self, moment: &Moment) -> Vec<Step> {
        if moment.is_draining {
            return Vec::new();
        }
        self.drop_paused(&moment.disabled);
        let mut steps = Vec::new();
        let names: Vec<String> = self.waiting.keys().cloned().collect();
        for name in names {
            let Some(task) = self.task(&name) else {
                // A config that cannot be used says nothing about which tasks there are.
                if self.is_current {
                    self.waiting.remove(&name);
                    let text = format!("dropping the queued runs of '{name}', which is no longer configured");
                    steps.push(Step::Warn(text));
                }
                continue;
            };
            let can_overlap = task.concurrency == TaskConcurrency::Allow;
            let free = if can_overlap {
                usize::MAX
            } else {
                usize::from(!self.is_running(&name))
            };
            let runs = self.waiting.entry(name).or_default();
            let ready: Vec<_> = runs.drain(..free.min(runs.len())).collect();
            steps.extend(ready.into_iter().map(|run| self.begin(&task, run)));
        }
        self.waiting.retain(|_, runs| !runs.is_empty());
        steps
    }

    /// Starts `task` if it is due, and finds out when it is due next.
    fn start_due(&mut self, task: &Task, schedule: &TaskSchedule, moment: &Moment) -> Option<Step> {
        let now = moment.now;
        let fingerprint = describe_schedule(schedule);
        let state = self.states.entry(task.name.clone()).or_default();
        let next = state.next_run.map(Iso8601Date::timestamp);
        // The clock was set back a long way: with the old time the task would not run for as long. A small step stays
        // unnoticed, or a run that has just taken place would be due again.
        let is_beyond = |next: Timestamp| {
            let shortly = Timestamp::from_unix_seconds(now.unix_seconds() + GRACE).unwrap_or(now);
            next_run(schedule, shortly).is_some_and(|expected| next > expected)
        };
        if state.fingerprint != fingerprint || next.is_none_or(is_beyond) {
            // Times of a new schedule before now were never promised.
            state.fingerprint = fingerprint;
            state.next_run = next_run(schedule, now).map(Into::into);
        }
        let slot = state.next_run.map(Iso8601Date::timestamp).filter(|slot| *slot <= now)?;
        let is_missed = now.seconds_since(slot) > GRACE;
        let is_disabled = moment.disabled.contains(&task.name);
        let following = next_run(schedule, slot).filter(|next| !is_missed && !is_disabled && *next > now);
        state.next_run = following.or_else(|| next_run(schedule, now)).map(Into::into);
        let scheduled_for = Some(slot.into());
        let run = |trigger| PendingRun { trigger, scheduled_for };
        if is_disabled {
            return None;
        }
        if !is_missed {
            return self.start(task.clone(), run(RunTrigger::Schedule), moment);
        }
        if task.missed == MissedRuns::RunOnce {
            return self.start(task.clone(), run(RunTrigger::CatchUp), moment);
        }
        let reason = RunReason::Missed {
            count: count_runs(schedule, slot, now, MOST_COUNTED),
            since: slot.into(),
        };
        state.last_status = Some(RunStatus::Missed);
        state.last_reason = Some(reason.clone());
        state.last_run_at = Some(now.into());
        Some(Step::Note {
            task: task.name.clone(),
            run: run(RunTrigger::Schedule),
            status: RunStatus::Missed,
            reason,
        })
    }

    /// Starts a run, lines it up, or leaves it out, as `concurrency:` says.
    fn start(&mut self, task: Task, run: PendingRun, moment: &Moment) -> Option<Step> {
        let is_running = self.is_running(&task.name);
        let skip = |task: Task, run, why| Step::Note {
            task: task.name,
            run,
            status: RunStatus::Skipped,
            reason: RunReason::Skipped { why },
        };
        if is_running && task.concurrency == TaskConcurrency::Forbid {
            return Some(skip(task, run, SkipReason::AlreadyRunning));
        }
        if !moment.is_draining && (!is_running || task.concurrency == TaskConcurrency::Allow) {
            return Some(self.begin(&task, run));
        }
        // Runs of `forbid` never line up. One that a drain holds back is enough.
        let most = if task.concurrency == TaskConcurrency::Forbid {
            1
        } else {
            MOST_WAITING
        };
        let runs = self.waiting.entry(task.name.clone()).or_default();
        if runs.len() >= most {
            return Some(skip(task, run, SkipReason::QueueFull));
        }
        runs.push(run);
        None
    }

    fn begin(&mut self, task: &Task, run: PendingRun) -> Step {
        *self.running.entry(task.name.clone()).or_default() += 1;
        Step::Start {
            task: Box::new(task.clone()),
            run,
        }
    }
}

const fn by_hand() -> PendingRun {
    PendingRun {
        trigger: RunTrigger::Manual,
        scheduled_for: None,
    }
}

#[cfg(test)]
mod tests;
