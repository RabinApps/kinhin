//! Running other programs. Ported from `Shell.swift`.
//!
//! One future drives a whole run: it feeds the input, reads both outputs, waits for the exit and keeps the deadlines. So
//! there is no shared state, no lock and no task that outlives the call. It returns only once the program is gone, also
//! when it was cancelled; use the token for that, not dropping the future, which only kills the program.

mod excerpt;
mod output;
mod signals;

pub use excerpt::failure_excerpt;

use std::collections::BTreeMap;
use std::io;
use std::path::PathBuf;
use std::process::{ExitStatus, Stdio};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{CategorizedError, ErrorCategory, Secret, ShellResult};
use tokio::io::AsyncWriteExt;
use tokio::process::{Child, ChildStdin};
use tokio::time::{Instant, sleep, sleep_until};
use tokio_util::sync::CancellationToken;

use output::Output;
use signals::Signals;

use crate::runtime_guard::check_start;

/// The exit status of a command that ran out of time, as `timeout` reports it.
pub const TIMED_OUT: i32 = 124;

/// What to run, and within which limits.
#[derive(Clone, Debug)]
pub struct Command {
    /// The program.
    pub program: PathBuf,
    /// Its arguments. Every user of the host can read them with `ps`, so a secret goes into `input` or `environment`.
    pub arguments: Vec<String>,
    /// Variables that it gets besides ours.
    pub environment: BTreeMap<String, Secret<String>>,
    /// What it reads from standard input. Without any it reads nothing, and never waits for ours.
    pub input: Option<Secret<Vec<u8>>>,
    /// Where it runs; our own working directory when `None`.
    pub directory: Option<PathBuf>,
    /// How long it may run before it is stopped.
    pub timeout: Duration,
    /// How many bytes it may write to both outputs together before it is stopped. All of them are held in memory, so set
    /// it when the output is not trusted.
    pub output_limit: Option<usize>,
    /// How many bytes of the end of each output the result keeps, for a long run whose output is read as it is written.
    pub retained_output: Option<usize>,
    /// Whether [`CommandRunner::stream`] also hands on what it writes to standard error, as it comes, as in a terminal.
    pub streams_errors: bool,
}

impl Command {
    /// A command without input that may take two minutes.
    pub fn new<A: Into<String>>(program: impl Into<PathBuf>, arguments: impl IntoIterator<Item = A>) -> Self {
        Self {
            program: program.into(),
            arguments: arguments.into_iter().map(Into::into).collect(),
            environment: BTreeMap::new(),
            input: None,
            directory: None,
            timeout: Duration::from_mins(2),
            output_limit: None,
            retained_output: None,
            streams_errors: false,
        }
    }
}

/// Why a command gave no result. One that ran and failed is a [`ShellResult`].
#[derive(Debug, thiserror::Error)]
pub enum CommandError {
    /// It did not start.
    #[error("Failed to launch process: {}: {source}", program.display())]
    Launch {
        /// The program.
        program: PathBuf,
        /// What the system said.
        source: io::Error,
    },
    /// How it ended could not be learned.
    #[error("Failed to wait for the process: {0}")]
    Wait(#[source] io::Error),
    /// It wrote more than [`Command::output_limit`]. It was stopped, and its output dropped.
    #[error("The process wrote more than {0} bytes and was stopped")]
    OutputLimit(usize),
    /// The caller cancelled it. It was stopped.
    #[error("cancelled")]
    Cancelled,
}

impl CategorizedError for CommandError {
    fn category(&self) -> ErrorCategory {
        ErrorCategory::Runtime
    }
}

/// Takes text as it is written.
pub type OnText<'a> = dyn FnMut(&str) + Send + 'a;

/// Runs commands. A trait so that tests can script what a tool says.
#[async_trait]
pub trait CommandRunner: Send + Sync {
    /// Runs `command` to its end, handing what it writes to standard output to `on_stdout` while it runs. The pieces add
    /// up to the result's `stdout`, unless that keeps only the end or [`Command::streams_errors`] is set.
    ///
    /// When `cancel` is cancelled first, it stops the command, waits until it is gone and returns
    /// [`CommandError::Cancelled`].
    async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError>;

    /// Runs `command` to its end.
    async fn run(&self, command: &Command, cancel: &CancellationToken) -> Result<ShellResult, CommandError> {
        self.stream(command, cancel, &mut |_| {}).await
    }
}

/// How much of what a command started is stopped with it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Reach {
    /// Only the command.
    Process,
    /// Its process group, for commands that start others, such as a task's script. Those would otherwise live on and hold
    /// the outputs open. On Windows this is the command alone.
    Group,
}

/// Runs commands on this host.
#[derive(Clone, Copy, Debug)]
pub struct SystemRunner {
    /// What is stopped.
    pub reach: Reach,
    /// How long a command has to end by itself after it was asked to, before it is killed.
    pub grace: Duration,
    /// How long the outputs have to end once the command has. A process it left behind can hold them open.
    pub drain: Duration,
}

impl SystemRunner {
    /// The usual periods, of 5 seconds each.
    #[must_use]
    pub const fn new(reach: Reach) -> Self {
        Self {
            reach,
            grace: Duration::from_secs(5),
            drain: Duration::from_secs(5),
        }
    }
}

/// Why a command is stopped.
#[derive(Clone, Copy, PartialEq, Eq)]
enum Stop {
    TimedOut,
    Cancelled,
    OutputLimit,
}

#[async_trait]
impl CommandRunner for SystemRunner {
    async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let mut child = start(command).map_err(|source| CommandError::Launch {
            program: command.program.clone(),
            source,
        })?;
        let signals = Signals::new(&child, self.reach);
        let mut output = Output::new(&mut child, command, on_stdout);
        let (status, mut stop) = self.wait(command, cancel, &mut child, &signals, &mut output).await;
        if stop.is_some() {
            signals.kill_rest();
        }
        tokio::select! {
            () = output.finish() => {}
            () = cancel.cancelled(), if stop.is_none() => {
                stop = Some(Stop::Cancelled);
                signals.kill_rest();
            }
            () = sleep(self.drain) => signals.kill_rest(),
        }
        let status = status.map_err(CommandError::Wait)?;
        match (stop, command.output_limit) {
            (Some(Stop::Cancelled), _) => Err(CommandError::Cancelled),
            (_, Some(limit)) if output.is_over_limit() => Err(CommandError::OutputLimit(limit)),
            (stop, _) => {
                let (stdout, stderr) = output.into_text();
                let exit_code = if stop.is_some() {
                    TIMED_OUT
                } else {
                    signals::exit_code(status)
                };
                Ok(ShellResult {
                    exit_code,
                    stdout,
                    stderr,
                })
            }
        }
    }
}

impl SystemRunner {
    /// Waits until the command has ended, stopping it when it has to be: first politely, then not. The outputs are read
    /// meanwhile, as a command waits while they are full.
    async fn wait(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        child: &mut Child,
        signals: &Signals,
        output: &mut Output<'_>,
    ) -> (io::Result<ExitStatus>, Option<Stop>) {
        let mut stop = None;
        let mut deadline = Instant::now() + command.timeout;
        let input = feed(child.stdin.take(), command.input.as_ref());
        tokio::pin!(input);
        let mut is_fed = false;
        loop {
            let reason = tokio::select! {
                status = child.wait() => return (status, stop),
                () = &mut input, if !is_fed => {
                    is_fed = true;
                    continue;
                }
                () = output.read(), if !output.has_ended() => {
                    if stop.is_some() || !output.is_over_limit() {
                        continue;
                    }
                    Stop::OutputLimit
                }
                () = cancel.cancelled(), if stop.is_none() => Stop::Cancelled,
                () = sleep_until(deadline) => Stop::TimedOut,
            };
            signals.stop(child, stop.is_some());
            stop.get_or_insert(reason);
            deadline = Instant::now() + self.grace;
        }
    }
}

fn start(command: &Command) -> io::Result<Child> {
    check_start(&command.program, &command.arguments);
    let input = if command.input.is_some() {
        Stdio::piped()
    } else {
        Stdio::null()
    };
    let mut process = tokio::process::Command::new(&command.program);
    process
        .args(&command.arguments)
        .envs(command.environment.iter().map(|(name, value)| (name, value.expose())))
        .stdin(input)
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .kill_on_drop(true);
    if let Some(directory) = &command.directory {
        process.current_dir(directory);
    }
    signals::lead_a_group(&mut process);
    process.spawn()
}

/// Writes all of `input`, then closes the pipe. A command that ends without reading it makes this fail, which is fine.
async fn feed(pipe: Option<ChildStdin>, input: Option<&Secret<Vec<u8>>>) {
    if let (Some(mut pipe), Some(input)) = (pipe, input) {
        let _ = pipe.write_all(input.expose()).await;
        // Windows sends what was written only when it is flushed.
        let _ = pipe.shutdown().await;
    }
}
