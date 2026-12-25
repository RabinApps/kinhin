//! One run of a task, from its secrets to its record. `TaskRunner.swift`.

use std::collections::BTreeMap;
use std::io;
use std::pin::pin;
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use kinhin_config::{Task, TaskConcurrency};
use kinhin_core::clock::Clock;
use kinhin_core::file_lock::FileLock;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::redact::{ChunkedOutput, LogRedactor};
use kinhin_domain::{Redactor, Secret, Timestamp};
use tokio::sync::mpsc::{UnboundedSender, unbounded_channel};
use tokio::task::{JoinHandle, spawn_blocking};
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::executor::{Attempt, Execution, Executor, LostError, Note, StartError, TaskSecrets};
use super::log_buffer::{KEPT, LogBuffer};
use super::store::{COMPONENT, StoreError, random_id};
use super::{
    Failure, MissingSecret, PendingRun, RunReason, RunRecord, RunStatus, Seconds, SkipReason, TaskProblem, TaskStore,
};

/// How often a run that waits for another process looks again.
const LOOK_AGAIN: Duration = Duration::from_secs(1);
/// How often the log of a run is written while it prints.
const WRITE_LOG: Duration = Duration::from_secs(1);
/// The longest sleep in one piece. tokio's time stands still while the machine is asleep, that of a run must not.
const LONGEST_SLEEP: Duration = Duration::from_secs(15);
/// A shorter secret is not masked, because it would mangle ordinary text.
const SHORTEST_MASKED: usize = 8;

/// What a run tells while it goes on.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum RunEvent<'a> {
    /// It has started.
    Started(&'a RunRecord),
    /// It printed this. Secrets are masked.
    Text(&'a str),
}

/// Takes what a run tells.
pub type OnEvent<'a> = dyn FnMut(RunEvent<'_>) + Send + 'a;

/// Runs tasks. The daemon has one, and so has `kinhin task run` when there is no daemon.
#[derive(Clone)]
pub struct TaskRunner {
    /// Where the tasks run.
    pub executor: Arc<dyn Executor>,
    /// Where their secrets are.
    pub secrets: Arc<dyn TaskSecrets>,
    /// Their files.
    pub store: TaskStore,
    /// The machine.
    pub os: Arc<dyn Os>,
    /// The time.
    pub clock: Arc<dyn Clock>,
    /// Learns their secrets.
    pub redactor: Arc<LogRedactor>,
    /// kinhin's own log.
    pub log: Log,
}

/// How one try ended.
#[derive(Debug, PartialEq)]
enum End {
    Exited(i32),
    TimedOut,
    Cancelled,
    Failed {
        failure: Failure,
        /// It can work the next time.
        is_transient: bool,
    },
}

impl End {
    const fn is_worth_another_try(&self) -> bool {
        match self {
            Self::Exited(code) => *code != 0,
            Self::TimedOut => true,
            Self::Cancelled => false,
            Self::Failed { is_transient, .. } => *is_transient,
        }
    }

    const fn refused(failure: Failure) -> Self {
        Self::Failed {
            failure,
            is_transient: false,
        }
    }
}

impl TaskRunner {
    /// Runs `task` and returns its record, which is in the store too. Cancelling ends its processes first.
    pub async fn run(
        &self,
        task: &Task,
        asked: PendingRun,
        cancel: &CancellationToken,
        on_event: &mut OnEvent<'_>,
    ) -> RunRecord {
        // Held until this returns. The daemon and every command see the same lock.
        let slot = self.slot(task, cancel).await;
        let mut record = self.new_record(&task.name, asked, RunStatus::Running, None);
        let _slot = match slot {
            Ok(slot) => slot,
            Err((status, reason)) => {
                record.status = status;
                record.reason = Some(reason.redacted(&*self.redactor));
                record.ended_at = Some(record.started_at);
                self.save(&record).await;
                return record;
            }
        };
        record.attempts = 1;
        let owner = self.own(&record.id).await;
        self.save(&record).await;
        on_event(RunEvent::Started(&record));
        let mut log = LogBuffer::new(KEPT);
        let end = self.attempts(task, &mut record, &mut log, cancel, on_event).await;
        self.finish(&mut record, end, task.timeout);
        // Before the record says that the run is over: a command reads the log right after.
        self.write_log(&record.id, &log).await;
        self.save(&record).await;
        drop(owner);
        let run = record.id.clone();
        self.with_store(move |store| {
            store.disown_run(&run);
            Ok(())
        })
        .await;
        record
    }

    /// Writes down a run that does not take place.
    pub(super) async fn note(&self, task: &str, asked: PendingRun, status: RunStatus, reason: RunReason) {
        self.save(&self.new_record(task, asked, status, Some(reason))).await;
    }

    fn now(&self) -> Timestamp {
        self.clock.wall().into()
    }

    fn new_record(&self, task: &str, asked: PendingRun, status: RunStatus, reason: Option<RunReason>) -> RunRecord {
        let started_at = self.now().into();
        RunRecord {
            // Without random numbers the time is as good.
            id: random_id(&*self.os, 4).unwrap_or_else(|_| format!("{:08x}", self.clock.elapsed().subsec_nanos())),
            task: task.to_owned(),
            trigger: asked.trigger,
            scheduled_for: asked.scheduled_for,
            started_at,
            ended_at: (status != RunStatus::Running).then_some(started_at),
            status,
            attempts: 0,
            exit_code: None,
            reason,
            waiting_for: None,
            artifacts: Vec::new(),
        }
    }

    /// The right to run, or how the run ends without it. A task that may overlap itself needs none.
    async fn slot(&self, task: &Task, cancel: &CancellationToken) -> Result<Option<FileLock>, (RunStatus, RunReason)> {
        if task.concurrency == TaskConcurrency::Allow {
            return Ok(None);
        }
        let could_not_lock = |error: kinhin_core::Error| {
            let detail = error.to_string();
            let failure = Failure::CouldNotLock { detail };
            (RunStatus::Failed, RunReason::Failed { failure })
        };
        loop {
            let (store, name) = (self.store.clone(), task.name.clone());
            let locking = spawn_blocking(move || store.lock_task(&name)).await;
            let locking = locking.map_err(io::Error::from).map_err(kinhin_core::Error::Os);
            if let Some(lock) = locking.and_then(|lock| lock).map_err(could_not_lock)? {
                return Ok(Some(lock));
            }
            if task.concurrency == TaskConcurrency::Forbid {
                let why = SkipReason::AlreadyRunning;
                return Err((RunStatus::Skipped, RunReason::Skipped { why }));
            }
            if cancel.run_until_cancelled(sleep(LOOK_AGAIN)).await.is_none() {
                return Err((RunStatus::Cancelled, RunReason::Cancelled {}));
            }
        }
    }

    /// Shows other processes that the run goes on.
    async fn own(&self, run: &str) -> Option<FileLock> {
        let (store, log, run) = (self.store.clone(), self.log.clone(), run.to_owned());
        let owning = spawn_blocking(move || {
            let owned = store.own_run(&run);
            owned
                .inspect_err(|error| log.warn(COMPONENT, &format!("marking run {run} as running failed: {error}")))
                .ok()
        });
        owning.await.unwrap_or_default()
    }

    async fn attempts(
        &self,
        task: &Task,
        record: &mut RunRecord,
        log: &mut LogBuffer,
        cancel: &CancellationToken,
        on_event: &mut OnEvent<'_>,
    ) -> End {
        let most = task.retries.saturating_add(1);
        loop {
            let number = record.attempts;
            if number > 1 {
                log.append(&format!("\n--- attempt {number} of {most} ---\n"));
            }
            let end = self.attempt(task, record, log, cancel, on_event).await;
            if number >= most || !end.is_worth_another_try() {
                return end;
            }
            if cancel
                .run_until_cancelled(self.wait(retry_delay(number)))
                .await
                .is_none()
            {
                return End::Cancelled;
            }
            // Whoever looks at the run while it goes on sees which try it is.
            record.attempts += 1;
            self.save(record).await;
        }
    }

    async fn attempt(
        &self,
        task: &Task,
        record: &mut RunRecord,
        log: &mut LogBuffer,
        cancel: &CancellationToken,
        on_event: &mut OnEvent<'_>,
    ) -> End {
        let (notes, mut told) = unbounded_channel();
        let attempt = match self.prepare(task, record, notes).await {
            Ok(attempt) => attempt,
            Err(failure) => return End::refused(failure),
        };
        let mut starting = self.executor.start(attempt, cancel);
        let started = loop {
            tokio::select! {
                biased;
                Some(note) = told.recv() => self.heed(note, record, log, on_event).await,
                started = &mut starting => break started,
            }
        };
        drop(starting);
        // What it told last. A run that did not get its place waits for none either.
        while let Ok(note) = told.try_recv() {
            self.heed(note, record, log, on_event).await;
        }
        self.heed(Note::Goes, record, log, on_event).await;
        let execution = match started {
            Ok(execution) => execution,
            Err(StartError::Cancelled) => return End::Cancelled,
            Err(StartError::Refused(error)) => return End::refused(Failure::TaskError { error }),
            Err(StartError::NotPossible(detail)) => return End::refused(Failure::CouldNotStart { detail }),
            Err(StartError::Failed(detail)) => {
                return End::Failed {
                    failure: Failure::CouldNotStart { detail },
                    is_transient: true,
                };
            }
        };
        let end = self.watch(&*execution, task, record, log, cancel, on_event).await;
        if end != End::Cancelled && !task.artifacts.is_empty() {
            self.collect(&*execution, task, record).await;
        }
        // Also when the run was cancelled. What it left behind is a failure of the run.
        match execution.destroy().await {
            Ok(()) => end,
            Err(detail) => End::refused(Failure::LostTask {
                detail: format!("teardown failed: {detail}"),
            }),
        }
    }

    /// Shows what the place of a try tells.
    async fn heed(&self, note: Note, record: &mut RunRecord, log: &mut LogBuffer, on_event: &mut OnEvent<'_>) {
        let waiting_for = match note {
            Note::Waits(why) => Some(self.redactor.redact(&why)),
            Note::Goes => None,
            Note::Says(text) => {
                let line = format!("{}\n", self.redactor.redact(&text));
                log.append(&line);
                on_event(RunEvent::Text(&line));
                self.write_log(&record.id, log).await;
                return;
            }
        };
        // It is told again and again while nothing changes.
        if record.waiting_for != waiting_for {
            record.waiting_for = waiting_for;
            self.save(record).await;
        }
    }

    /// Runs the command for as long as it may.
    async fn watch(
        &self,
        execution: &dyn Execution,
        task: &Task,
        record: &RunRecord,
        log: &mut LogBuffer,
        cancel: &CancellationToken,
        on_event: &mut OnEvent<'_>,
    ) -> End {
        let output = Mutex::new(Output {
            runner: self,
            run: &record.id,
            masked: ChunkedOutput::new(Arc::clone(&self.redactor)),
            log,
            on_event,
            is_unwritten: false,
            writing: None,
        });
        let stop = cancel.child_token();
        let mut on_text = |text: &str| lock(&output).take(text);
        let mut running = execution.run(&stop, &mut on_text);
        let limit = Duration::from_secs(u64::try_from(task.timeout).unwrap_or(0));
        let mut limit = pin!(self.wait(limit));
        let ended = loop {
            tokio::select! {
                ended = &mut running => break Some(ended),
                () = &mut limit => break None,
                // Not when something is printed: a command that then says nothing for an hour would show nothing.
                () = sleep(WRITE_LOG) => lock(&output).write(),
            }
        };
        let end = match ended {
            Some(Ok(code)) => End::Exited(code),
            Some(Err(LostError::Cancelled)) => End::Cancelled,
            Some(Err(LostError::Lost(detail))) => End::Failed {
                failure: Failure::LostTask { detail },
                is_transient: true,
            },
            None => {
                stop.cancel();
                // Its processes are gone when this returns, and nothing else about it counts any more.
                drop((&mut running).await);
                End::TimedOut
            }
        };
        drop(running);
        output
            .into_inner()
            .unwrap_or_else(PoisonError::into_inner)
            .finish()
            .await;
        end
    }

    async fn collect(&self, execution: &dyn Execution, task: &Task, record: &mut RunRecord) {
        let destination = self.store.artifacts(&task.name, &record.id);
        // The files of an earlier try would pass for those of this one.
        record.artifacts = Vec::new();
        let (os, old) = (Arc::clone(&self.os), destination.clone());
        let what = format!("removing the artifacts of an earlier try of {}", task.name);
        let log = self.log.clone();
        let removing = spawn_blocking(move || super::store::report(&log, &what, os.remove_dir_all(&old)));
        // It fails only when the process ends.
        drop(removing.await);
        match execution.collect(&task.artifacts, &destination).await {
            Ok(files) => record.artifacts = files,
            Err(error) => {
                let text = format!("collecting the artifacts of {} failed: {error}", task.name);
                self.log.warn(COMPONENT, &text);
            }
        }
    }

    /// Reads the secrets of the task.
    async fn prepare(&self, task: &Task, record: &RunRecord, notes: UnboundedSender<Note>) -> Result<Attempt, Failure> {
        let items = task
            .secrets
            .iter()
            .map(|(name, secret)| (name.clone(), secret.keychain.clone()));
        let (items, store) = (items.collect::<Vec<_>>(), Arc::clone(&self.secrets));
        let reading = spawn_blocking(move || {
            let read = items.into_iter().map(|(env, item)| {
                let value = store.read(&item);
                (env, item, value)
            });
            read.collect::<Vec<_>>()
        });
        // It fails only when the process ends.
        let read = reading.await.unwrap_or_default();
        let (mut secrets, mut missing) = (BTreeMap::new(), Vec::new());
        for (env, item, value) in read {
            match value {
                Ok(Some(value)) => {
                    self.mask(&env, value.expose());
                    secrets.insert(env, value);
                }
                Ok(None) => missing.push(MissingSecret {
                    env,
                    item,
                    detail: None,
                }),
                Err(detail) => missing.push(MissingSecret {
                    env,
                    item,
                    detail: Some(detail),
                }),
            }
        }
        if !missing.is_empty() {
            let error = TaskProblem::SecretsMissing { secrets: missing };
            return Err(Failure::TaskError { error });
        }
        let plain = |(name, value): (&String, &String)| (name.clone(), Secret::new(value.clone()));
        let mut environment: BTreeMap<_, _> = task.env.iter().map(plain).collect();
        let wanted = |name: &String| task.secrets.get(name).is_some_and(|secret| secret.in_environment);
        for (name, value) in secrets.iter().filter(|(name, _)| wanted(name)) {
            if value.expose().contains('\0') {
                let detail = format!(
                    "secret {name} contains a NUL byte and cannot be an environment variable; remove env: true to use \
                     it as a file only"
                );
                return Err(Failure::CouldNotStart { detail });
            }
            environment.insert(name.clone(), value.clone());
        }
        Ok(Attempt {
            task: task.clone(),
            run: record.id.clone(),
            number: record.attempts,
            environment,
            secrets,
            notes,
        })
    }

    /// Masks a secret from now on, and each line of a long one: `set -x` or an error message can print one alone.
    fn mask(&self, name: &str, value: &str) {
        self.redactor.register_secret(value);
        value.lines().for_each(|line| self.redactor.register_secret(line));
        if value.trim().chars().count() < SHORTEST_MASKED {
            let text = format!(
                "the secret {name} is shorter than {SHORTEST_MASKED} characters, so it is not masked in logs; use a \
                 longer value, or keep it out of the output"
            );
            self.log.warn(COMPONENT, &text);
        }
    }

    fn finish(&self, record: &mut RunRecord, end: End, timeout: i64) {
        let (status, reason) = match end {
            End::Exited(code) => {
                record.exit_code = Some(code);
                match code {
                    0 => (RunStatus::Succeeded, None),
                    _ => (RunStatus::Failed, Some(RunReason::Exited { code })),
                }
            }
            End::TimedOut => {
                let timeout = Seconds(timeout);
                (RunStatus::TimedOut, Some(RunReason::TimedOut { timeout }))
            }
            End::Cancelled => (RunStatus::Cancelled, Some(RunReason::Cancelled {})),
            End::Failed { failure, .. } => (RunStatus::Failed, Some(RunReason::Failed { failure })),
        };
        record.status = status;
        record.reason = reason.map(|reason| reason.redacted(&*self.redactor));
        record.ended_at = Some(self.now().into());
    }

    /// Waits, and counts the time that the machine is asleep.
    pub(super) async fn wait(&self, time: Duration) {
        let start = self.clock.elapsed();
        loop {
            let left = time.saturating_sub(self.clock.elapsed().saturating_sub(start));
            if left.is_zero() {
                return;
            }
            sleep(left.min(LONGEST_SLEEP)).await;
        }
    }

    async fn save(&self, record: &RunRecord) {
        let record = record.clone();
        self.with_store(move |store| store.record(&record)).await;
    }

    async fn write_log(&self, run: &str, log: &LogBuffer) {
        // It fails only when the process ends.
        drop(self.start_writing(run, log).await);
    }

    fn start_writing(&self, run: &str, log: &LogBuffer) -> JoinHandle<bool> {
        let (runner, run, text) = (self.clone(), run.to_owned(), log.text());
        // Masked again, for a secret that the task got only with a later try.
        spawn_blocking(move || runner.has_worked(&runner.store.write_log(&run, &runner.redactor.redact(&text))))
    }

    /// Changes the files of the tasks. A failure is logged, and does not stop a run. Returns whether it worked.
    pub(super) async fn with_store(
        &self,
        work: impl FnOnce(&TaskStore) -> Result<(), StoreError> + Send + 'static,
    ) -> bool {
        let runner = self.clone();
        // It fails only when the process ends.
        let working = spawn_blocking(move || runner.has_worked(&work(&runner.store)));
        working.await.unwrap_or_default()
    }

    fn has_worked(&self, result: &Result<(), StoreError>) -> bool {
        if let Err(error) = result {
            self.log.warn(COMPONENT, &error.to_string());
        }
        result.is_ok()
    }
}

/// What a command prints, on its way to the log.
struct Output<'a, 'b> {
    runner: &'a TaskRunner,
    run: &'a str,
    masked: ChunkedOutput,
    log: &'a mut LogBuffer,
    on_event: &'a mut OnEvent<'b>,
    /// The file does not have all of it yet.
    is_unwritten: bool,
    writing: Option<JoinHandle<bool>>,
}

impl Output<'_, '_> {
    fn take(&mut self, text: &str) {
        let shown = self.masked.append(text);
        if shown.is_empty() {
            return;
        }
        self.show(&shown);
        self.is_unwritten = true;
    }

    /// Brings the file up to date.
    fn write(&mut self) {
        // One at a time, or an old text could replace a new one.
        if self.is_unwritten && self.writing.as_ref().is_none_or(JoinHandle::is_finished) {
            self.is_unwritten = false;
            self.writing = Some(self.runner.start_writing(self.run, self.log));
        }
    }

    fn show(&mut self, text: &str) {
        self.log.append(text);
        (self.on_event)(RunEvent::Text(text));
    }

    async fn finish(mut self) {
        let masked = std::mem::replace(&mut self.masked, ChunkedOutput::new(Arc::clone(&self.runner.redactor)));
        let rest = masked.finish();
        if !rest.is_empty() {
            self.show(&rest);
        }
        if let Some(writing) = self.writing {
            // It fails only when the process ends.
            drop(writing.await);
        }
    }
}

fn lock<T>(value: &Mutex<T>) -> MutexGuard<'_, T> {
    value.lock().unwrap_or_else(PoisonError::into_inner)
}

/// How long to wait after a try: half a minute, then twice as long each time, up to ten minutes.
fn retry_delay(tries: i64) -> Duration {
    let doublings = u32::try_from(tries.saturating_sub(1)).unwrap_or(0);
    Duration::from_secs(2_u64.saturating_pow(doublings).saturating_mul(30).min(600))
}

#[cfg(test)]
mod tests;
