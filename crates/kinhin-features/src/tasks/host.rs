//! Runs a task on this machine, as the user of kinhin: `isolation: none`. `HostTaskExecutor.swift`.
//!
//! The script and every value reach the shell on its standard input, never as an argument, which `ps` shows to every user
//! of the machine. The shell starts from an empty environment, so that no token of the daemon gets into a task. On Windows,
//! which the Swift engine does not have, the shell is PowerShell.

pub(super) mod powershell;

use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;
use std::{fmt, io};

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_core::file_lock::{FileLock, IfHeld, is_held};
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_domain::{HostOs, Secret};
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::store::COMPONENT;
use super::{Attempt, Execution, Executor, LostError, StartError, artifacts, run_folder};

pub use powershell::TASK_SUPERVISOR_ARGUMENT;
#[cfg(windows)]
pub use powershell::supervise_task;

/// The variable that says where the files with the secrets are.
pub(crate) const SECRETS_VARIABLE: &str = "KINHIN_SECRETS_DIR";
/// Their folder in that of the run.
const SECRETS: &str = "secrets";
/// The folder that the command starts in.
const WORK: &str = "work";
/// Locked for as long as the process that has the run lives.
pub(crate) const OWNER: &str = "owner.lock";
/// The variable that tells which processes are of a run.
const RUN_VARIABLE: &str = "KINHIN_TASK_RUN_ID";
/// The runner of the task keeps the time. This is only not for ever.
pub(super) const NO_LIMIT: Duration = Duration::from_hours(24 * 365 * 10);
/// How long bringing files from a container, or from another user, may take.
pub(super) const COPYING: Duration = Duration::from_mins(10);
/// How much of the output is kept beside the log.
pub(super) const RETAINED: usize = 64 * 1024;
/// How often processes are looked for that go on after a stop. Those that were just starting others need a second look.
const LOOKS: usize = 5;
/// A listing of all processes is no larger.
const LISTING: usize = 64 * 1024 * 1024;

/// Runs tasks on this machine.
#[derive(Clone)]
pub struct HostExecutor {
    /// Runs the shell. It has to stop whole process groups.
    pub commands: Arc<dyn CommandRunner>,
    /// The machine.
    pub os: Arc<dyn Os>,
    /// Its system.
    pub system: HostOs,
    /// The folder with one folder for each run.
    pub work: PathBuf,
    /// The home of the user.
    pub home: PathBuf,
    /// kinhin's own command, which looks after the shell on Windows.
    pub supervisor: PathBuf,
    /// kinhin's own log.
    pub log: Log,
}

impl HostExecutor {
    /// Makes the folder of a run, and puts its secrets there.
    fn prepare(&self, folder: &Path, attempt: &Attempt) -> Result<FileLock, kinhin_core::Error> {
        // What an earlier try left must not get to this one.
        run_folder::remove(&*self.os, folder, run_folder::volume_of)?;
        create_private_directory(&*self.os, &folder.join(WORK))?;
        // The sweep looks at it for a moment only.
        let owner = FileLock::acquire(&*self.os, &folder.join(OWNER), IfHeld::Wait)?;
        let secrets = folder.join(SECRETS);
        let written = create_private_directory(&*self.os, &secrets).and_then(|()| {
            let mut all = attempt.secrets.iter();
            all.try_for_each(|(name, value)| {
                write_private_file(&*self.os, value.expose().as_bytes(), &secrets.join(name))
            })
        });
        if written.is_err() {
            self.remove_secrets(folder);
        }
        written.map(|()| owner)
    }

    fn remove_secrets(&self, folder: &Path) {
        let removed = self.os.remove_dir_all(&folder.join(SECRETS));
        super::store::report(&self.log, "removing the secrets of a run", removed);
    }

    /// Ends the processes of a run that left the process group of its shell. They have the variable of the run, whoever
    /// started them. macOS does not show it for its own programs, so one of those can go on there. On Windows nothing is
    /// left: all of them were in one job object.
    async fn kill_rest(&self, run: &str) {
        // A listing holds the variables of other processes too: it must not get into any message.
        let list = match self.system {
            HostOs::MacOs => ["-axEww", "-o", "pid=,command="],
            HostOs::Linux => ["axeww", "-o", "pid=,args="],
            HostOs::Windows => return,
        };
        for _ in 0..LOOKS {
            let mut list = Command::new("ps", list);
            list.output_limit = Some(LISTING);
            let never = CancellationToken::new();
            let listing = match self.commands.run(&list, &never).await {
                Ok(result) if result.exit_code == 0 => result.stdout,
                Ok(result) => return self.warn_of_rest(run, &format!("ps ended with {}", result.exit_code)),
                Err(error) => return self.warn_of_rest(run, &error),
            };
            let processes = processes_of(run, &listing);
            if processes.is_empty() {
                return;
            }
            let script = ["-c".to_owned(), r#"kill -KILL "$@""#.to_owned(), "sh".to_owned()];
            let kill = Command::new("/bin/sh", script.into_iter().chain(processes));
            // One that has just ended by itself is an error too. The next look tells.
            drop(self.commands.run(&kill, &never).await);
        }
        self.warn_of_rest(run, &"they start others all the time");
    }

    fn warn_of_rest(&self, run: &str, why: &dyn fmt::Display) {
        let text = format!("processes that run {run} left may go on: {why}");
        self.log.warn(COMPONENT, &text);
    }
}

#[async_trait]
impl Executor for HostExecutor {
    async fn start(&self, attempt: Attempt, _: &CancellationToken) -> Result<Box<dyn Execution>, StartError> {
        let folder = self.work.join(&attempt.run);
        let (executor, attempt, path) = (self.clone(), Arc::new(attempt), folder.clone());
        let asked = Arc::clone(&attempt);
        let preparing = spawn_blocking(move || executor.prepare(&path, &asked)).await;
        let preparing = preparing.map_err(io::Error::from).map_err(kinhin_core::Error::Os);
        let owner = preparing.and_then(|owner| owner);
        let owner = owner.map_err(|error| StartError::Failed(error.to_string()))?;
        Ok(Box::new(HostExecution {
            executor: self.clone(),
            attempt,
            folder,
            _owner: owner,
        }))
    }

    /// Removes the secrets of runs whose process is gone. The rest stays: a command that it started may still use it.
    async fn sweep(&self) {
        let executor = self.clone();
        let sweeping = spawn_blocking(move || {
            for run in executor.os.read_dir(&executor.work).unwrap_or_default() {
                let folder = executor.work.join(run);
                let owner = folder.join(OWNER);
                let has_owner = executor.os.symlink_metadata(&owner).is_ok();
                if !has_owner || !is_held(&*executor.os, &owner) {
                    executor.remove_secrets(&folder);
                }
            }
        });
        // It fails only when the process ends.
        drop(sweeping.await);
    }
}

/// One try on this machine.
struct HostExecution {
    executor: HostExecutor,
    attempt: Arc<Attempt>,
    folder: PathBuf,
    /// Tells a sweep that the folder is in use.
    _owner: FileLock,
}

impl HostExecution {
    fn command(&self) -> Command {
        let shell = match self.executor.system {
            HostOs::MacOs | HostOs::Linux => self.shell(),
            HostOs::Windows => Command::new(&self.executor.supervisor, [TASK_SUPERVISOR_ARGUMENT]),
        };
        let script = match self.executor.system {
            HostOs::MacOs | HostOs::Linux => self.script(),
            HostOs::Windows => powershell::input(&powershell::script(&self.attempt, &self.folder)),
        };
        Command {
            input: Some(Secret::new(script.into_bytes())),
            directory: Some(self.folder.join(WORK)),
            timeout: NO_LIMIT,
            retained_output: Some(RETAINED),
            ..shell
        }
    }

    fn shell(&self) -> Command {
        let home = format!("HOME={}", self.executor.home.display());
        // Nothing here is secret or comes from the task.
        let arguments = [
            "-i",
            "PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin",
            &home,
            "LANG=en_US.UTF-8",
            "/bin/sh",
            "-s",
        ];
        Command::new("/usr/bin/env", arguments)
    }

    /// What the shell reads: both outputs into one, the variables, and the command of the task.
    fn script(&self) -> String {
        let Attempt { task, run, number, .. } = &*self.attempt;
        let mut lines = vec!["exec 2>&1".to_owned()];
        let export = |name: &str, value: &str| format!("export {name}={}", quoted(value));
        let variables = self.attempt.environment.iter();
        lines.extend(variables.map(|(name, value)| export(name, value.expose())));
        if !self.attempt.secrets.is_empty() {
            lines.push(export(SECRETS_VARIABLE, &self.folder.join(SECRETS).to_string_lossy()));
        }
        lines.push(export("KINHIN_TASK", &task.name));
        lines.push(export(RUN_VARIABLE, run));
        lines.push(export("KINHIN_TASK_ATTEMPT", &number.to_string()));
        // In one piece, and with an input of its own: a program that reads would take the rest of the script otherwise.
        lines.push(format!("{{\n{}\n}} </dev/null\n", task.run));
        lines.join("\n")
    }
}

#[async_trait]
impl Execution for HostExecution {
    async fn run(&self, cancel: &CancellationToken, on_text: &mut OnText<'_>) -> Result<i32, LostError> {
        match self.executor.commands.stream(&self.command(), cancel, on_text).await {
            Ok(result) => Ok(result.exit_code),
            Err(CommandError::Cancelled) => {
                self.executor.kill_rest(&self.attempt.run).await;
                Err(LostError::Cancelled)
            }
            Err(error) => Err(LostError::Lost(error.to_string())),
        }
    }

    async fn collect(&self, patterns: &[String], destination: &Path) -> Result<Vec<String>, String> {
        let source = self.folder.join(WORK);
        collect(&self.executor.os, &self.executor.log, source, patterns, destination).await
    }

    async fn destroy(&self) -> Result<(), String> {
        let (executor, folder) = (self.executor.clone(), self.folder.clone());
        let removing = spawn_blocking(move || {
            // Also when the rest cannot be removed.
            executor.remove_secrets(&folder);
            run_folder::remove(&*executor.os, &folder, run_folder::volume_of)
        });
        let removed = removing.await.map_err(io::Error::from);
        removed.and_then(|removed| removed).map_err(|error| error.to_string())
    }
}

/// Copies the files that match `patterns` from `source`.
pub(super) async fn collect(
    os: &Arc<dyn Os>,
    log: &Log,
    source: PathBuf,
    patterns: &[String],
    destination: &Path,
) -> Result<Vec<String>, String> {
    let (os, patterns, destination) = (Arc::clone(os), patterns.to_vec(), destination.to_path_buf());
    let copying = spawn_blocking(move || {
        let source = artifacts::open(&*os, &source);
        artifacts::copy(&*os, &patterns, source.as_deref(), &destination, artifacts::MOST_BYTES)
    });
    let copied = copying.await.map_err(io::Error::from).map_err(kinhin_core::Error::Os);
    let copied = copied.and_then(|copied| copied).map_err(|error| error.to_string())?;
    if let Some(file) = copied.left_out {
        let text = format!("artifact limit reached; {file} and later files were not collected");
        log.warn(COMPONENT, &text);
    }
    Ok(copied.files)
}

/// The ids of the processes in `listing` that have the variable of `run`.
fn processes_of(run: &str, listing: &str) -> Vec<String> {
    let variable = format!("{RUN_VARIABLE}={run}");
    let lines = listing.lines().filter_map(|line| line.trim_start().split_once(' '));
    let theirs = lines.filter(|(_, rest)| rest.split(' ').any(|word| word == variable));
    theirs.map(|(id, _)| id.to_owned()).collect()
}

/// `value` as one word of a shell.
pub(crate) fn quoted(value: &str) -> String {
    format!("'{}'", value.replace('\'', r"'\''"))
}

#[cfg(test)]
mod tests;
