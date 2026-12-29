//! Long work on this machine that a client starts, follows and cancels: installing what runs jobs, starting the service of
//! Apple's `container`, making an image, running a command in the sandbox. `InstallCoordinator.swift`, which does the first
//! three in the app.
//!
//! One goes on at a time, and it ends with the daemon. [`MachineJobs`] keeps what is known of the last few. What the work is
//! comes from [`work`].

mod command;
mod library;
mod output;
mod reset;
mod sandbox;
mod video;
mod watched;
mod work;
mod workflow;

use std::collections::VecDeque;
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

use kinhin_core::clock::Clock;
use kinhin_core::log::Log;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{Redactor, RuntimeId};
use kinhin_schema::rpc::{self, JobStatusReply, MachineJobKind, MachineJobState};
use kinhin_schema::{DateError, Timestamp};
use tokio_util::sync::CancellationToken;
use tokio_util::task::TaskTracker;

use crate::dispatch::date;

pub use output::JobOutput;
pub use sandbox::SandboxPart;

/// How many are remembered, for a client that asks for one after the next has started.
const REMEMBERED: usize = 8;

/// What a job is, as clients see it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Subject {
    pub(crate) kind: MachineJobKind,
    pub(crate) runtime: Option<RuntimeId>,
    pub(crate) image: Option<String>,
}

/// Why a job did not do its work.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) enum Halt {
    Cancelled,
    Failed {
        /// Why. It can still hold a secret.
        problem: String,
        /// What the user can run in a terminal instead.
        command: Option<String>,
    },
}

/// Why none was started.
#[derive(Debug, thiserror::Error)]
pub(crate) enum NotStarted {
    #[error("the daemon is already busy with '{0}': wait for its end, or cancel it")]
    Busy(&'static str),
    #[error("the daemon is stopping")]
    Stopping,
    #[error(transparent)]
    Clock(#[from] DateError),
}

/// There is none with this id. Those of an earlier daemon are forgotten.
#[derive(Debug, thiserror::Error)]
#[error("no job matches '{0}'")]
pub(crate) struct NoSuchJob(String);

/// The long work of this daemon. A clone is another handle.
#[derive(Clone)]
pub(crate) struct MachineJobs(Arc<Shared>);

struct Shared {
    log: Log,
    clock: Arc<dyn Clock>,
    redactor: Arc<LogRedactor>,
    /// Is cancelled when the daemon ends.
    stop: CancellationToken,
    tasks: TaskTracker,
    /// A leaf lock, held only to copy a job, to add one or to write down its end.
    jobs: Mutex<Jobs>,
}

#[derive(Default)]
struct Jobs {
    started: u64,
    /// The newest is the last. Only that one can still run.
    known: VecDeque<Job>,
}

#[derive(Clone)]
struct Job {
    id: String,
    subject: Subject,
    started_at: Timestamp,
    cancel: CancellationToken,
    output: Arc<JobOutput>,
    /// `None` while it runs.
    end: Option<End>,
}

#[derive(Clone)]
struct End {
    at: Option<Timestamp>,
    result: Result<(), Halt>,
}

impl MachineJobs {
    /// None yet. What starts later ends when `stop` is cancelled.
    pub(crate) fn new(log: Log, clock: Arc<dyn Clock>, redactor: Arc<LogRedactor>, stop: CancellationToken) -> Self {
        Self(Arc::new(Shared {
            log,
            clock,
            redactor,
            stop,
            tasks: TaskTracker::new(),
            jobs: Mutex::default(),
        }))
    }

    /// Starts `work`, whose output goes to `output`, and returns the id of the job. The work ends early when its token is
    /// cancelled.
    ///
    /// # Errors
    /// When another one runs, or the daemon ends.
    pub(crate) fn start<Doing: Future<Output = Result<(), Halt>> + Send + 'static>(
        &self,
        subject: Subject,
        output: Arc<JobOutput>,
        work: impl FnOnce(CancellationToken) -> Doing,
    ) -> Result<String, NotStarted> {
        let started_at = date(self.0.clock.wall())?;
        let mut jobs = self.0.jobs();
        if self.0.stop.is_cancelled() {
            return Err(NotStarted::Stopping);
        }
        if let Some(running) = jobs.known.back().filter(|job| job.end.is_none()) {
            return Err(NotStarted::Busy(name(&running.subject.kind)));
        }
        jobs.started += 1;
        // With the time, so that one of an earlier daemon is never taken for one of this.
        let id = format!("{}-{}", started_at.to_iso8601(), jobs.started);
        let job = Job {
            id: id.clone(),
            subject,
            started_at,
            cancel: self.0.stop.child_token(),
            output,
            end: None,
        };
        if jobs.known.len() >= REMEMBERED {
            jobs.known.pop_front();
        }
        jobs.known.push_back(job.clone());
        // Under the lock, so that `end` waits for every one that was started.
        let doing = work(job.cancel.clone());
        self.0.tasks.spawn(Arc::clone(&self.0).follow(job, doing));
        Ok(id)
    }

    /// What runs now. A restart would lose it.
    pub(crate) fn running(&self) -> Option<MachineJobKind> {
        let jobs = self.0.jobs();
        let newest = jobs.known.back().filter(|job| job.end.is_none());
        newest.map(|job| job.subject.kind.clone())
    }

    /// How far the job `id` is, or the newest, with the lines after the first `after_line`. `None` when there was none yet.
    ///
    /// # Errors
    /// [`NoSuchJob`]
    pub(crate) fn status(&self, id: Option<&str>, after_line: u64) -> Result<Option<JobStatusReply>, NoSuchJob> {
        let job = match id {
            Some(id) => Some(self.find(id)?),
            None => self.0.jobs().known.back().cloned(),
        };
        Ok(job.map(|job| job.status(after_line, &self.0.redactor)))
    }

    /// Asks the job `id` to end. One that has ended is left as it is.
    ///
    /// # Errors
    /// [`NoSuchJob`]
    pub(crate) fn cancel(&self, id: &str) -> Result<(), NoSuchJob> {
        self.find(id).map(|job| job.cancel.cancel())
    }

    /// Ends what runs, waits until it has cleaned up, and starts nothing any more.
    pub(crate) async fn end(&self) {
        self.0.stop.cancel();
        // Whoever was about to start one has done so once this is free.
        drop(self.0.jobs());
        self.0.tasks.close();
        self.0.tasks.wait().await;
    }

    fn find(&self, id: &str) -> Result<Job, NoSuchJob> {
        let jobs = self.0.jobs();
        let found = jobs.known.iter().find(|job| job.id == id).cloned();
        found.ok_or_else(|| NoSuchJob(id.to_owned()))
    }
}

impl Shared {
    fn jobs(&self) -> MutexGuard<'_, Jobs> {
        self.jobs.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Does `work` and writes down how it ended.
    async fn follow(self: Arc<Self>, job: Job, work: impl Future<Output = Result<(), Halt>> + Send + 'static) {
        let name = name(&job.subject.kind);
        self.log.info("jobs", &format!("{name} started"));
        // In a task of its own, so that a panic is only the end of the job.
        let result = tokio::spawn(work).await.unwrap_or_else(|error| {
            self.log.error("jobs", &format!("{name} broke down: {error}"));
            Err(Halt::Failed {
                problem: "the daemon failed while it did this; its log says more".to_owned(),
                command: None,
            })
        });
        match &result {
            Ok(()) => self.log.info("jobs", &format!("{name} succeeded")),
            Err(Halt::Cancelled) => self.log.info("jobs", &format!("{name} was cancelled")),
            Err(Halt::Failed { problem, .. }) => self.log.error("jobs", &format!("{name} failed: {problem}")),
        }
        // Only a clock that shows an impossible date has none.
        let at = date(self.clock.wall()).ok();
        let mut jobs = self.jobs();
        // The newest: no other one starts while it runs.
        let newest = jobs.known.back_mut();
        drop(newest.map(|job| job.end.replace(End { at, result })));
    }
}

impl Job {
    /// This is a copy from before it reads the lines, so whoever is told that the job has ended has the last of them.
    fn status(self, after_line: u64, redactor: &LogRedactor) -> JobStatusReply {
        let lines = self.output.after(after_line);
        let (state, problem, command) = match self.end.as_ref().map(|end| &end.result) {
            None => (MachineJobState::Running, None, None),
            Some(Ok(())) => (MachineJobState::Succeeded, None, None),
            Some(Err(Halt::Cancelled)) => (MachineJobState::Cancelled, None, None),
            Some(Err(Halt::Failed { problem, command })) => {
                let problem = redactor.redact(problem);
                (MachineJobState::Failed, Some(problem), command.clone())
            }
        };
        JobStatusReply {
            command,
            dropped_lines: number(lines.dropped),
            ended_at: self.end.and_then(|end| end.at).map(Into::into),
            id: self.id,
            image: self.subject.image,
            kind: self.subject.kind,
            library: self.output.library().clone(),
            lines: lines.kept,
            next_line: number(lines.next),
            problem,
            runtime: self
                .subject
                .runtime
                .map(|runtime| rpc::RuntimeId::from(runtime.as_str().to_owned())),
            started_at: self.started_at.into(),
            state,
            workflow: self.output.workflow().clone(),
        }
    }
}

/// What people call it.
pub(crate) const fn name(kind: &MachineJobKind) -> &'static str {
    match kind {
        MachineJobKind::Install => "installing a tool",
        MachineJobKind::StartContainerService => "starting the container service",
        MachineJobKind::PrepareImage => "making an image",
        MachineJobKind::InstallSandbox => "setting up the sandbox",
        MachineJobKind::RunCommand => "running a command",
        MachineJobKind::Reset => "a reset",
        MachineJobKind::TestWorkflow => "testing a workflow",
        MachineJobKind::MakeVideo => "making a video",
        MachineJobKind::UseLibraryImage => "using an image of the library",
        MachineJobKind::SaveLibraryImage => "saving an image in the library",
        MachineJobKind::Benchmark => "a benchmark",
        MachineJobKind::Unknown(_) => "long work",
    }
}

fn number(count: u64) -> i64 {
    i64::try_from(count).unwrap_or(i64::MAX)
}

#[cfg(test)]
mod tests;
