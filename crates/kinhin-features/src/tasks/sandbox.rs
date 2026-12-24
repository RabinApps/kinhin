//! Runs a task on this machine in the sandbox, as the user of kinhin: `isolation: shared`. `SandboxTaskExecutor.swift`.
//!
//! Each run has a folder of its own, which goes with it. Nothing of the task runs before a look from the inside has shown
//! that its sandbox holds.

use std::collections::BTreeMap;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_config::SandboxProfile;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_core::file_lock::{FileLock, is_held};
use kinhin_domain::{HostOs, Secret};
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::host::{NO_LIMIT, OWNER, RETAINED, collect};
use super::store::COMPONENT;
use super::{Attempt, Execution, Executor, LostError, SandboxProblem, StartError, TaskProblem};
use crate::sandbox::{PrepareError, Request, RunFolder, Sandbox, SandboxLimit, Script, SelfCheckError, Tools};

/// Runs tasks in the sandbox of this machine.
#[derive(Clone)]
pub struct SandboxExecutor(pub Sandbox);

pub(super) const fn refused(problem: SandboxProblem) -> StartError {
    StartError::Refused(TaskProblem::Sandbox { problem })
}

/// The variables of a run.
pub(super) fn variables(attempt: &Attempt) -> BTreeMap<String, Secret<String>> {
    let mut variables = attempt.environment.clone();
    for (name, value) in [
        ("KINHIN_TASK", attempt.task.name.clone()),
        ("KINHIN_TASK_RUN_ID", attempt.run.clone()),
        ("KINHIN_TASK_ATTEMPT", attempt.number.to_string()),
    ] {
        variables.insert(name.to_owned(), Secret::new(value));
    }
    variables
}

/// Runs a task in its sandbox to the end. When it fails, `on_text` also gets what the sandbox had to do with it.
pub(super) async fn stream(
    commands: &dyn CommandRunner,
    command: &Command,
    cancel: &CancellationToken,
    on_text: &mut OnText<'_>,
) -> Result<i32, LostError> {
    let mut note = None;
    let mut pass_on = |text: &str| {
        note = note.or(SandboxLimit::explanation(text));
        on_text(text);
    };
    match commands.stream(command, cancel, &mut pass_on).await {
        Ok(result) => {
            if result.exit_code != 0 {
                // The errors of the task are in its output. These are of `srt`.
                on_text(&result.stderr);
                on_text(note.unwrap_or_default());
            }
            Ok(result.exit_code)
        }
        Err(CommandError::Cancelled) => Err(LostError::Cancelled),
        Err(error) => Err(LostError::Lost(error.to_string())),
    }
}

impl From<PrepareError> for StartError {
    fn from(error: PrepareError) -> Self {
        match error {
            PrepareError::Refused(problem) => refused(problem),
            PrepareError::Failed(error) => Self::Failed(error.to_string()),
        }
    }
}

impl From<SelfCheckError> for StartError {
    fn from(error: SelfCheckError) -> Self {
        match error {
            SelfCheckError::Cancelled => Self::Cancelled,
            SelfCheckError::Fails(detail) => refused(SandboxProblem::Requirement { detail }),
        }
    }
}

impl SandboxExecutor {
    /// Sets up the sandbox of `attempt`, sees whether it holds, and only then writes what the task is given.
    async fn set_up(
        &self,
        folder: &RunFolder,
        tools: &Tools,
        attempt: &Arc<Attempt>,
        cancel: &CancellationToken,
    ) -> Result<FileLock, StartError> {
        let sandbox = &self.0;
        let user = sandbox.mac_user(attempt.task.profile).await.map_err(refused)?;
        let identity = user.identity.clone();
        let (theirs, place, programs, asked) = (sandbox.clone(), folder.clone(), tools.clone(), Arc::clone(attempt));
        let preparing = spawn_blocking(move || {
            let request = Request {
                profile: asked.task.profile,
                hosts: &asked.task.network,
                reads: &asked.task.allow_read,
                inspect_tls: asked.task.inspect_tls,
            };
            theirs.prepare(&place, &programs, &user, &request)
        });
        let prepared = preparing.await.map_err(io::Error::from).map_err(PrepareError::from);
        let prepared = prepared.and_then(|prepared| prepared)?;
        for path in &prepared.refused_reads {
            let text = format!(
                "{}: allow_read {path} would open a home folder or keys now",
                attempt.task.name
            );
            sandbox.log.warn(COMPONENT, &text);
        }
        sandbox.self_check(folder, tools, attempt.task.profile, cancel).await?;
        let (theirs, place, asked) = (sandbox.clone(), folder.clone(), Arc::clone(attempt));
        let writing = spawn_blocking(move || {
            let script = Script {
                profile: asked.task.profile,
                identity: identity.as_ref(),
                environment: &variables(&asked),
                command: &asked.task.run,
            };
            theirs.write_script(&place, &script, &asked.secrets)
        });
        let written = writing.await.map_err(io::Error::from).map_err(PrepareError::from);
        written.and_then(|written| Ok(written?))?;
        Ok(prepared.owner)
    }
}

#[async_trait]
impl Executor for SandboxExecutor {
    async fn start(&self, attempt: Attempt, cancel: &CancellationToken) -> Result<Box<dyn Execution>, StartError> {
        // Its administrator has not allowed it. Before the rest, because nothing else about the task matters then.
        if self.0.is_own_user_off().await {
            return Err(refused(SandboxProblem::OwnUserOff {}));
        }
        let is_xcode = attempt.task.profile == SandboxProfile::Xcode;
        let has_xcode = self.0.system == HostOs::MacOs;
        let limit = SandboxLimit::required_by(&attempt.task.run);
        let limit = limit.or((is_xcode && !has_xcode).then_some(SandboxLimit::Xcode));
        if let Some(limit) = limit {
            return Err(refused(SandboxProblem::LimitUnavailable { limit }));
        }
        let tools = self.0.tools().await.map_err(refused)?;
        let (folder, attempt) = (self.0.folder(&attempt.run), Arc::new(attempt));
        match self.set_up(&folder, &tools, &attempt, cancel).await {
            Ok(owner) => Ok(Box::new(SandboxExecution {
                sandbox: self.0.clone(),
                command: Command {
                    timeout: NO_LIMIT,
                    retained_output: Some(RETAINED),
                    ..self.0.command(&folder, &tools, attempt.task.profile, &folder.script())
                },
                keeps_launchd: is_xcode,
                folder,
                _owner: owner,
            })),
            Err(error) => {
                if let Err(why) = self.0.clean_up(&folder).await {
                    let text = format!("removing the folder of run {} failed: {why}", attempt.run);
                    self.0.log.warn(COMPONENT, &text);
                }
                Err(error)
            }
        }
    }

    /// Ends the runs whose kinhin is gone, and removes their folders: their scripts can hold secrets too.
    async fn sweep(&self) {
        let sandbox = self.0.clone();
        let looking = spawn_blocking(move || {
            let runs = sandbox.os.read_dir(&sandbox.work).unwrap_or_default();
            let folders = runs.iter().map(|run| sandbox.folder(&run.to_string_lossy()));
            let is_dead = |folder: &RunFolder| {
                let is_sandboxed = sandbox.os.symlink_metadata(Path::new(&folder.settings())).is_ok();
                is_sandboxed && !is_held(&*sandbox.os, &Path::new(folder.root()).join(OWNER))
            };
            folders.filter(is_dead).collect::<Vec<_>>()
        });
        // It fails only when the process ends.
        for folder in looking.await.unwrap_or_default() {
            let text = format!("removing {}, left behind by a run whose process ended", folder.root());
            self.0.log.info(COMPONENT, &text);
            if let Err(error) = self.0.clean_up(&folder).await {
                self.0
                    .log
                    .warn(COMPONENT, &format!("removing {} failed: {error}", folder.root()));
            }
        }
    }
}

/// One try in its sandbox.
struct SandboxExecution {
    sandbox: Sandbox,
    folder: RunFolder,
    command: Command,
    /// The run has a connection to `launchd`, so what it changes there is put back.
    keeps_launchd: bool,
    /// Tells a sweep that the folder is in use.
    _owner: FileLock,
}

#[async_trait]
impl Execution for SandboxExecution {
    async fn run(&self, cancel: &CancellationToken, on_text: &mut OnText<'_>) -> Result<i32, LostError> {
        let launchd = &self.sandbox.mac.launchd;
        let is_noted = self.keeps_launchd && launchd.begin().await;
        let ended = stream(&*self.sandbox.commands, &self.command, cancel, on_text).await;
        // However it ended, and before anyone looks for its files.
        let reaped = self.sandbox.reap(&self.folder).await;
        if is_noted {
            // Only now can nothing of the run change it again.
            launchd.end().await;
        }
        reaped.map_err(LostError::Lost)?;
        ended
    }

    async fn collect(&self, patterns: &[String], destination: &Path) -> Result<Vec<String>, String> {
        let source = PathBuf::from(self.folder.work());
        collect(&self.sandbox.os, &self.sandbox.log, source, patterns, destination).await
    }

    async fn destroy(&self) -> Result<(), String> {
        self.sandbox.clean_up(&self.folder).await
    }
}
