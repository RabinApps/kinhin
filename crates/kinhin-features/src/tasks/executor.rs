//! Where a task runs, as its runner sees it. `TaskExecutor.swift`.

use std::collections::BTreeMap;
use std::path::Path;

use async_trait::async_trait;
use kinhin_config::Task;
use kinhin_core::command::OnText;
use kinhin_domain::Secret;
use tokio::sync::mpsc::UnboundedSender;
use tokio_util::sync::CancellationToken;

use super::TaskProblem;

/// What the place of a try tells while it is prepared, which can take many minutes.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Note {
    /// Nothing happens until there is room, and why there is none.
    Waits(String),
    /// There is room.
    Goes,
    /// A line for the log of the run.
    Says(String),
}

/// One try of a run.
#[derive(Clone, Debug)]
pub struct Attempt {
    /// The task.
    pub task: Task,
    /// The id of the run.
    pub run: String,
    /// Which try it is, from 1.
    pub number: i64,
    /// Its variables: `env` of the task, and the secrets that want to be one. Every user of the machine can read the
    /// arguments of a process, so these must not get into any.
    pub environment: BTreeMap<String, Secret<String>>,
    /// Its secrets, each for a file that only the task can read.
    pub secrets: BTreeMap<String, Secret<String>>,
    /// Takes what there is to tell before the command starts. Nobody has to listen.
    pub notes: UnboundedSender<Note>,
}

impl Attempt {
    /// Tells the run that `note`.
    pub fn tell(&self, note: Note) {
        // Whoever does not listen any more has no use for it.
        drop(self.notes.send(note));
    }
}

/// Why a try did not start.
#[derive(Clone, Debug, PartialEq, thiserror::Error)]
pub enum StartError {
    /// The run was cancelled.
    #[error("cancelled")]
    Cancelled,
    /// The task asks for what it cannot get here. Another try would not either.
    #[error("{}", .0.describe())]
    Refused(TaskProblem),
    /// The same, for a reason that the files of the Swift engine have no case for.
    #[error("{0}")]
    NotPossible(String),
    /// Something failed that can work the next time.
    #[error("{0}")]
    Failed(String),
}

/// Why nobody knows how the command of a task ended.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum LostError {
    /// It was cancelled, and its processes are gone.
    #[error("cancelled")]
    Cancelled,
    /// Something failed around it.
    #[error("{0}")]
    Lost(String),
}

/// A place where tasks run.
#[async_trait]
pub trait Executor: Send + Sync {
    /// Prepares the place for one try. It must fail when it cannot give the isolation that the task asks for, and never
    /// give less.
    async fn start(&self, attempt: Attempt, cancel: &CancellationToken) -> Result<Box<dyn Execution>, StartError>;

    /// Removes what the tries of dead processes left behind.
    async fn sweep(&self);
}

/// The place of one try.
#[async_trait]
pub trait Execution: Send + Sync {
    /// Runs the command to its end and returns its exit code. `on_text` gets what it prints, on both outputs. Cancelling
    /// ends every process of it, and this returns once they are gone.
    async fn run(&self, cancel: &CancellationToken, on_text: &mut OnText<'_>) -> Result<i32, LostError>;

    /// Copies the files that match `patterns` into `destination`, and returns their paths in there. Only between
    /// [`run`](Self::run) and [`destroy`](Self::destroy).
    async fn collect(&self, patterns: &[String], destination: &Path) -> Result<Vec<String>, String>;

    /// Removes the place with everything in it, however the run ended. An error says what is left behind.
    async fn destroy(&self) -> Result<(), String>;
}

/// Where the values of `secrets` are.
pub trait TaskSecrets: Send + Sync {
    /// The value that is stored under `item`, or nothing. It blocks.
    ///
    /// # Errors
    ///
    /// Why nobody can tell.
    fn read(&self, item: &str) -> Result<Option<Secret<String>>, String>;
}
