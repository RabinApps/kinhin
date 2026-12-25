//! Runs tasks when they are due, inside the daemon. `TaskScheduler.swift`, without the decisions, which are in
//! [`Timetable`].
//!
//! One task owns the timetable, so there is no lock around it. Each run is a task of its own. What others ask for goes
//! through a [`Scheduler`], which is only a handle.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::{Arc, OnceLock};
use std::time::Duration;

use kinhin_config::Task;
use kinhin_core::clock::Clock;
use kinhin_domain::{Secret, Timestamp};
use kinhin_fleet::{Alert, DrainHold};
use tokio::sync::{mpsc, oneshot, watch};
use tokio::task::{Id, JoinError, JoinHandle, JoinSet, spawn_blocking};
use tokio::time::{sleep, timeout};
use tokio_util::sync::CancellationToken;

use super::check::CHECK_TIMEOUT;
use super::store::COMPONENT;
use super::timetable::{Moment, Step, Timetable};
use super::{
    CheckReport, GivenSecrets, PendingRun, RunEvent, RunRecord, RunRefusal, RunRequest, ScheduleState, TaskRunner,
};

mod checks;

pub use checks::CheckProgress;
use checks::Checks;

/// How often what dead processes left is cleared up, the first time at the start.
const SWEEP: Duration = Duration::from_mins(1);
/// How many questions may wait for the next pass.
const QUESTIONS: usize = 16;

/// Where the tasks are configured.
pub trait TaskSource: Send + Sync {
    /// The tasks as the config has them now. It blocks, and is asked every few seconds.
    ///
    /// # Errors
    ///
    /// Why the config cannot be used. The tasks stay as they were then.
    fn load(&self) -> Result<Vec<Task>, String>;
}

/// A run that goes on.
#[derive(Clone, Debug)]
struct Running {
    /// Whose times it changes. A check changes none.
    task: Option<String>,
    /// Its id, once it has one.
    run: Arc<OnceLock<String>>,
    cancel: CancellationToken,
}

/// What the user wants now.
enum Question {
    /// To run a task.
    Run {
        task: String,
        answer: oneshot::Sender<Result<(), RunRefusal>>,
    },
    /// To check one, which need not be in the config.
    Check {
        task: Box<Task>,
        secrets: BTreeMap<String, Secret<String>>,
        answer: oneshot::Sender<Result<String, RunRefusal>>,
    },
}

/// The scheduler of the daemon, for those who ask it something. A clone is another handle.
#[derive(Clone)]
pub struct Scheduler {
    questions: mpsc::Sender<Question>,
    running: watch::Receiver<BTreeMap<Id, Running>>,
    alerts: watch::Receiver<Vec<Alert>>,
    checks: watch::Receiver<Checks>,
    hold: Arc<DrainHold>,
    clock: Arc<dyn Clock>,
}

impl Scheduler {
    /// The handle, and the work to do for it: [`Schedule::run`].
    #[must_use]
    pub fn new(runner: TaskRunner, source: Arc<dyn TaskSource>) -> (Self, Schedule) {
        let (questions, asked) = mpsc::channel(QUESTIONS);
        let (is_running, running) = watch::channel(BTreeMap::new());
        let (raise, alerts) = watch::channel(Vec::new());
        let (note_check, checks) = watch::channel(Checks::default());
        let hold = Arc::new(DrainHold::default());
        let handle = Self {
            questions,
            running,
            alerts,
            checks,
            hold: Arc::clone(&hold),
            clock: Arc::clone(&runner.clock),
        };
        let schedule = Schedule {
            runner,
            source,
            hold,
            asked,
            is_running,
            raise,
            note_check: Arc::new(note_check),
            runs: JoinSet::new(),
            saved: Saved::default(),
            config_error: None,
            sweeping: None,
            swept_at: None,
        };
        (handle, schedule)
    }

    /// Runs `task` now, or lines it up. Returns once that is decided.
    ///
    /// # Errors
    ///
    /// When there is no such task, it is running and must not overlap itself, or the daemon ends.
    pub async fn run_now(&self, task: &str) -> Result<(), RunRefusal> {
        let (answer, answered) = oneshot::channel();
        let task = task.to_owned();
        // A question that nobody takes any more is dropped, and its answer with it.
        drop(self.questions.send(Question::Run { task, answer }).await);
        answered.await.unwrap_or(Err(RunRefusal::Stopping))
    }

    /// Runs `task` once to see whether it can run here, and returns the id of that run as soon as it has started.
    /// `secrets` stand in for the stored ones, by the name of their item. What came out is in [`Self::check_progress`].
    ///
    /// # Errors
    ///
    /// When the daemon ends, or is about to.
    pub async fn check(&self, task: Task, secrets: BTreeMap<String, Secret<String>>) -> Result<String, RunRefusal> {
        let (answer, answered) = oneshot::channel();
        let question = Question::Check {
            task: Box::new(task),
            secrets,
            answer,
        };
        drop(self.questions.send(question).await);
        answered.await.unwrap_or(Err(RunRefusal::Stopping))
    }

    /// How far the check with this id is.
    #[must_use]
    pub fn check_progress(&self, run: &str) -> CheckProgress {
        self.checks.borrow().progress(run)
    }

    /// How many runs go on. A restart would lose them.
    #[must_use]
    pub fn running(&self) -> usize {
        self.running.borrow().len()
    }

    /// Stops the run with this id. Returns whether there was one. It does not wait for its end.
    #[must_use]
    pub fn cancel(&self, run: &str) -> bool {
        let running = self.running.borrow();
        let found = running.values().find(|it| it.run.get().is_some_and(|id| id == run));
        found.inspect(|it| it.cancel.cancel()).is_some()
    }

    /// Stops every run, and waits until they are over, but no longer than `at_most`. The sweep of the next daemon clears
    /// up what is left then.
    pub async fn cancel_all(&self, at_most: Duration) {
        let mut running = self.running.clone();
        running.borrow().values().for_each(|it| it.cancel.cancel());
        // Late, or the daemon ends: both are no reason to wait on.
        drop(timeout(at_most, running.wait_for(BTreeMap::is_empty)).await);
    }

    /// Starts no run for `lease` from now on. What is due waits, for this daemon or the next.
    pub fn drain(&self, lease: Duration) {
        self.hold.take(lease, &*self.clock);
    }

    /// Starts runs again.
    pub fn undrain(&self) {
        self.hold.lift(&*self.clock);
    }

    /// Whether a restart is waited for.
    #[must_use]
    pub fn is_draining(&self) -> bool {
        self.hold.is_active(&*self.clock)
    }

    /// The tasks that failed or were missed, as they change.
    #[must_use]
    pub fn alerts(&self) -> watch::Receiver<Vec<Alert>> {
        self.alerts.clone()
    }
}

/// What the files hold.
#[derive(Default)]
struct Saved {
    states: BTreeMap<String, ScheduleState>,
    waiting: BTreeMap<String, Vec<PendingRun>>,
}

/// What wakes the schedule before the next pass is due.
enum Wake {
    Asked(Question),
    Ended(Result<(Id, Option<RunRecord>), JoinError>),
    Time,
}

/// The work of a [`Scheduler`].
pub struct Schedule {
    runner: TaskRunner,
    source: Arc<dyn TaskSource>,
    hold: Arc<DrainHold>,
    asked: mpsc::Receiver<Question>,
    is_running: watch::Sender<BTreeMap<Id, Running>>,
    raise: watch::Sender<Vec<Alert>>,
    note_check: Arc<watch::Sender<Checks>>,
    /// The runs that go on. A check has no record that anyone here needs.
    runs: JoinSet<Option<RunRecord>>,
    saved: Saved,
    /// What is wrong with the config, which is logged once.
    config_error: Option<String>,
    sweeping: Option<JoinHandle<()>>,
    swept_at: Option<Duration>,
}

impl Schedule {
    /// Runs the tasks until `cancel` is cancelled. Then it stops the runs that go on, and returns when they are recorded.
    pub async fn run(mut self, cancel: CancellationToken) {
        let store = self.runner.store.clone();
        let saved = spawn_blocking(move || Saved {
            states: store.states(),
            waiting: store.waiting(),
        });
        // It fails only when the process ends.
        self.saved = saved.await.unwrap_or_default();
        let mut table = Timetable::new(self.saved.states.clone(), self.saved.waiting.clone());
        let mut question = None;
        while !cancel.is_cancelled() {
            self.sweep();
            let pause = self.pass(&mut table, question.take()).await;
            let woken = tokio::select! {
                () = cancel.cancelled() => break,
                Some(asked) = self.asked.recv() => Wake::Asked(asked),
                Some(ended) = self.runs.join_next_with_id() => Wake::Ended(ended),
                () = sleep(pause) => Wake::Time,
            };
            match woken {
                Wake::Asked(asked) => question = Some(asked),
                Wake::Ended(run) => self.ended(&mut table, run),
                Wake::Time => {}
            }
        }
        self.stop(&mut table).await;
    }

    /// One look at everything. Returns how long nothing is due.
    async fn pass(&mut self, table: &mut Timetable, question: Option<Question>) -> Duration {
        let is_draining = self.hold.is_active(&*self.runner.clock);
        let (source, store) = (Arc::clone(&self.source), self.runner.store.clone());
        let look = spawn_blocking(move || {
            // A request stays on the disk during a drain, for whoever takes over.
            let requests = if is_draining { Vec::new() } else { store.take_requests() };
            (source.load(), store.disabled(), requests)
        });
        // It fails only when the process ends.
        let nothing = (Err("the daemon ends".to_owned()), BTreeSet::new(), Vec::new());
        let (tasks, disabled, requests) = look.await.unwrap_or(nothing);
        table.set_tasks(self.usable(tasks));
        let now: Timestamp = self.runner.clock.wall().into();
        let moment = Moment {
            now,
            disabled,
            is_draining,
        };
        let mut steps = Vec::new();
        // Nobody has to wait for the answers.
        match question {
            Some(Question::Run { task, answer }) => {
                let started = table.run_now(&task, &moment);
                drop(answer.send(started.map(|step| steps.extend(step))));
            }
            Some(Question::Check { answer, .. }) if is_draining => drop(answer.send(Err(RunRefusal::Stopping))),
            Some(Question::Check { task, secrets, answer }) => self.check(*task, secrets, answer),
            None => {}
        }
        let names: Vec<String> = requests.into_iter().map(|request: RunRequest| request.task).collect();
        steps.extend(table.pass(&moment, &names));
        // Before anything starts. A daemon that is killed in between must not start it again.
        self.save(table).await;
        for step in steps {
            self.take(step).await;
        }
        let alerts = table.alerts(&moment.disabled, &*self.runner.redactor);
        self.raise.send_if_modified(|raised| {
            let is_new = *raised != alerts;
            *raised = alerts;
            is_new
        });
        table.pause(now)
    }

    fn usable(&mut self, tasks: Result<Vec<Task>, String>) -> Option<Vec<Task>> {
        let error = tasks.as_ref().err().cloned();
        if let Some(why) = error.as_ref().filter(|_| error != self.config_error) {
            let text = format!("the task list is unusable, keeping the last good one: {why}");
            self.runner.log.warn(COMPONENT, &text);
        }
        self.config_error = error;
        tasks.ok()
    }

    async fn take(&mut self, step: Step) {
        match step {
            Step::Start { task, run } => {
                let (runner, name) = (self.runner.clone(), task.name.clone());
                self.start(Some(name), |known, cancelled| async move {
                    let mut on_event = |event: RunEvent<'_>| {
                        if let RunEvent::Started(record) = event {
                            known.get_or_init(|| record.id.clone());
                        }
                    };
                    Some(runner.run(&task, run, &cancelled, &mut on_event).await)
                });
            }
            Step::Note {
                task,
                run,
                status,
                reason,
            } => self.runner.note(&task, run, status, reason).await,
            Step::Warn(text) => self.runner.log.warn(COMPONENT, &text),
        }
    }

    /// Spawns what `work` makes of the place for the id of the run and the token that ends it.
    fn start<W>(&mut self, task: Option<String>, work: impl FnOnce(Arc<OnceLock<String>>, CancellationToken) -> W)
    where
        W: Future<Output = Option<RunRecord>> + Send + 'static,
    {
        let (run, cancel) = (Arc::new(OnceLock::new()), CancellationToken::new());
        let handle = self.runs.spawn(work(Arc::clone(&run), cancel.clone()));
        let running = Running { task, run, cancel };
        self.is_running
            .send_modify(|all| drop(all.insert(handle.id(), running)));
    }

    fn check(
        &mut self,
        task: Task,
        values: BTreeMap<String, Secret<String>>,
        answer: oneshot::Sender<Result<String, RunRefusal>>,
    ) {
        let (mut runner, checks) = (self.runner.clone(), Arc::clone(&self.note_check));
        let others = Arc::clone(&runner.secrets);
        runner.secrets = Arc::new(GivenSecrets { values, others });
        self.start(None, |known, cancelled| async move {
            let mut answer = Some(answer);
            let mut on_event = |event: RunEvent<'_>| {
                if let RunEvent::Started(record) = event {
                    let id = known.get_or_init(|| record.id.clone());
                    checks.send_modify(|all| all.start(id));
                    answer.take().map(|answer| answer.send(Ok(id.clone())));
                }
            };
            let report: CheckReport = runner.check(&task, CHECK_TIMEOUT, &cancelled, &mut on_event).await;
            checks.send_modify(|all| all.finish(report));
            None
        });
    }

    fn ended(&self, table: &mut Timetable, run: Result<(Id, Option<RunRecord>), JoinError>) {
        let (id, record) = match run {
            Ok(ended) => ended,
            // It broke off. Its lock is free again, so the next sweep notes that.
            Err(error) => (error.id(), None),
        };
        self.is_running.send_modify(|all| {
            let gone = all.remove(&id);
            // A check that broke off has no report to wait for.
            let check = gone.as_ref().filter(|it| it.task.is_none()).and_then(|it| it.run.get());
            if let Some(run) = check {
                self.note_check.send_modify(|all| all.give_up(run));
            }
            let task = gone.and_then(|it| it.task).into_iter();
            task.for_each(|task| table.finished(&task, record.as_ref()));
        });
    }

    async fn stop(mut self, table: &mut Timetable) {
        // Whoever asks from now on hears that the daemon ends.
        self.asked.close();
        self.is_running.borrow().values().for_each(|it| it.cancel.cancel());
        while let Some(ended) = self.runs.join_next_with_id().await {
            self.ended(table, ended);
        }
        self.save(table).await;
        self.sweeping.iter().for_each(JoinHandle::abort);
    }

    /// Saves what changed. What could not be written is tried again with the next pass.
    async fn save(&mut self, table: &Timetable) {
        // The queue first: a run that it holds is not started again, whatever the times say.
        if *table.waiting() != self.saved.waiting {
            let (waiting, copy) = (table.waiting().clone(), table.waiting().clone());
            if self.runner.with_store(move |store| store.save_waiting(&copy)).await {
                self.saved.waiting = waiting;
            }
        }
        if *table.states() != self.saved.states {
            let (states, copy) = (table.states().clone(), table.states().clone());
            if self.runner.with_store(move |store| store.save_states(&copy)).await {
                self.saved.states = states;
            }
        }
    }

    /// Clears up after dead processes, beside the schedule: that must not hold a run back.
    fn sweep(&mut self) {
        let now = self.runner.clock.elapsed();
        let is_due = self.swept_at.is_none_or(|at| now.saturating_sub(at) >= SWEEP);
        if !is_due || self.sweeping.as_ref().is_some_and(|sweeping| !sweeping.is_finished()) {
            return;
        }
        self.swept_at = Some(now);
        let runner = self.runner.clone();
        self.sweeping = Some(tokio::spawn(async move {
            let now = runner.clock.wall().into();
            runner
                .with_store(move |store| store.interrupt_abandoned_runs(now))
                .await;
            runner.executor.sweep().await;
        }));
    }
}

#[cfg(test)]
mod tests;
