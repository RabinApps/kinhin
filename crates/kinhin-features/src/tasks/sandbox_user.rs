//! Runs a task in the sandbox as a user of its own, on a Mac: `isolation: strict` with `runtime: sandboxed`.
//! `EphemeralUserTaskExecutor.swift`.
//!
//! Root makes the user for one run, and removes it with all its processes and files. kinhin can neither see nor end those
//! itself: it asks root for both, and it asks the user for the artifacts.

use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_core::command::{Command, OnText};
use kinhin_core::file_lock::{FileLock, IfHeld, is_held};
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{HostOs, Secret};
use tokio::sync::Mutex;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::docker::files;
use super::host::{COPYING, NO_LIMIT, OWNER, RETAINED};
use super::sandbox::{refused, stream, variables};
use super::store::COMPONENT;
use super::{Attempt, Execution, Executor, LostError, SandboxProblem, StartError, remove_run_folder, volume_of};
use crate::sandbox::{PerTaskUser, Provisioner, SandboxLimit, SandboxUsers, UserRun};

/// Says in the folder of a run which user it has.
const USER: &str = "user";
/// A record is one line.
const LONGEST_RECORD: u64 = 1024;

/// Runs tasks in the sandbox, each as a user of its own.
#[derive(Clone)]
pub struct SandboxUserExecutor(pub SandboxUsers);

impl SandboxUserExecutor {
    fn folder(&self, run: &str) -> PathBuf {
        // The sweep of the sandbox looks at the same place, and leaves a folder alone that has no settings for `srt`.
        self.0.sandbox.work.join(run)
    }

    /// Notes which user a run has, so that a later process can have it removed.
    async fn note(&self, run: &str, user: &PerTaskUser) -> Result<FileLock, String> {
        let (os, folder) = (Arc::clone(&self.0.sandbox.os), self.folder(run));
        let record = format!("{} {}", user.slot, user.record());
        let noting = spawn_blocking(move || {
            remove_run_folder(&*os, &folder, volume_of)?;
            create_private_directory(&*os, &folder)?;
            // The sweep looks at it for a moment only.
            let owner = FileLock::acquire(&*os, &folder.join(OWNER), IfHeld::Wait)?;
            write_private_file(&*os, record.as_bytes(), &folder.join(USER))?;
            Ok::<_, kinhin_core::Error>(owner)
        });
        let noted = noting.await.map_err(io::Error::from).map_err(kinhin_core::Error::Os);
        noted.and_then(|noted| noted).map_err(|error| error.to_string())
    }

    /// Removes `user`, and then the note about it: as long as the user is there, the next sweep has to find it.
    async fn remove(&self, folder: PathBuf, user: &PerTaskUser) -> Result<(), String> {
        self.remove_user(user).await?;
        self.remove_folder(folder).await
    }

    async fn remove_user(&self, user: &PerTaskUser) -> Result<(), String> {
        let removed = self.0.provisioner().remove(user.slot).await;
        removed.map_err(|detail| {
            let user = user.name.clone();
            SandboxProblem::CouldNotClean { user, detail }.describe()
        })
    }

    async fn remove_folder(&self, folder: PathBuf) -> Result<(), String> {
        let os = Arc::clone(&self.0.sandbox.os);
        let removing = spawn_blocking(move || remove_run_folder(&*os, &folder, volume_of));
        let removed = removing.await.map_err(io::Error::from).and_then(|removed| removed);
        removed.map_err(|error| error.to_string())
    }

    /// The script of `attempt` for `user`.
    fn script(
        &self,
        attempt: &Attempt,
        user: &PerTaskUser,
        tools: &crate::sandbox::Tools,
    ) -> Result<String, StartError> {
        let (sandbox, task) = (&self.0.sandbox, &attempt.task);
        let (open, closed) = UserRun::reads(sandbox, &task.allow_read);
        for path in closed {
            let text = format!("{}: allow_read {path} would open a home folder or keys now", task.name);
            sandbox.log.warn(COMPONENT, &text);
        }
        let run = UserRun {
            user,
            tools,
            profile: task.profile,
            hosts: &task.network,
            reads: &open,
            inspect_tls: task.inspect_tls,
            environment: &variables(attempt),
            secrets: &attempt.secrets,
            command: &task.run,
        };
        run.script(sandbox).map_err(refused)
    }

    async fn start_as(
        &self,
        attempt: Arc<Attempt>,
        user: &PerTaskUser,
        tools: crate::sandbox::Tools,
        cancel: &CancellationToken,
    ) -> Result<(String, FileLock), StartError> {
        let owner = self.note(&attempt.run, user).await.map_err(StartError::Failed)?;
        if cancel.is_cancelled() {
            return Err(StartError::Cancelled);
        }
        let (executor, theirs) = (self.clone(), user.clone());
        // It asks the disk about the paths.
        let writing = spawn_blocking(move || executor.script(&attempt, &theirs, &tools));
        // It fails only when the process ends.
        let script = writing.await.unwrap_or(Err(StartError::Cancelled))?;
        Ok((script, owner))
    }
}

#[async_trait]
impl Executor for SandboxUserExecutor {
    async fn start(&self, attempt: Attempt, cancel: &CancellationToken) -> Result<Box<dyn Execution>, StartError> {
        if let Some(limit) = SandboxLimit::required_by(&attempt.task.run) {
            return Err(refused(SandboxProblem::LimitUnavailable { limit }));
        }
        let tools = self.0.tools().await.map_err(refused)?;
        let made = self.0.provisioner().create().await;
        let user = made.map_err(|detail| refused(SandboxProblem::SeparateUser { detail }))?;
        let attempt = Arc::new(attempt);
        let folder = self.folder(&attempt.run);
        match self.start_as(attempt, &user, tools, cancel).await {
            Ok((script, owner)) => Ok(Box::new(UserExecution {
                executor: self.clone(),
                user,
                folder,
                script,
                is_removed: Mutex::new(false),
                _owner: owner,
            })),
            Err(error) => {
                if let Err(why) = self.remove(folder, &user).await {
                    self.0.sandbox.log.warn(COMPONENT, &why);
                }
                Err(error)
            }
        }
    }

    /// Has the users of runs removed whose kinhin is gone. Swift leaves them.
    async fn sweep(&self) {
        let sandbox = self.0.sandbox.clone();
        let looking = spawn_blocking(move || {
            let mut dead = Vec::new();
            for run in sandbox.os.read_dir(&sandbox.work).unwrap_or_default() {
                let folder = sandbox.work.join(run);
                let Ok(record) = read_bounded(&*sandbox.os, &folder.join(USER), LONGEST_RECORD) else {
                    continue;
                };
                if !is_held(&*sandbox.os, &folder.join(OWNER)) {
                    let record = String::from_utf8_lossy(&record).into_owned();
                    let user = PerTaskUser::parse_with_slot(&record);
                    // Its slot is free again only once its home is gone, and somebody else may have that by now.
                    let user = user.filter(|user| sandbox.os.symlink_metadata(Path::new(&user.home)).is_ok());
                    dead.push((folder, user));
                }
            }
            dead
        });
        // It fails only when the process ends.
        for (folder, user) in looking.await.unwrap_or_default() {
            let text = format!(
                "removing {}, left behind by a run whose process ended",
                folder.display()
            );
            self.0.sandbox.log.info(COMPONENT, &text);
            let removed = if let Some(user) = user {
                self.remove(folder, &user).await
            } else {
                let os = Arc::clone(&self.0.sandbox.os);
                let removing = spawn_blocking(move || remove_run_folder(&*os, &folder, volume_of));
                let removed = removing.await.map_err(io::Error::from).and_then(|removed| removed);
                removed.map_err(|error| error.to_string())
            };
            if let Err(why) = removed {
                self.0.sandbox.log.warn(COMPONENT, &why);
            }
        }
    }
}

/// One try as a user of its own.
struct UserExecution {
    executor: SandboxUserExecutor,
    user: PerTaskUser,
    folder: PathBuf,
    script: String,
    /// Another run can have the slot once the user is gone, so it is removed only once.
    is_removed: Mutex<bool>,
    /// Tells a sweep that the user is in use.
    _owner: FileLock,
}

impl UserExecution {
    fn shell(&self, script: String) -> Command {
        Command {
            input: Some(Secret::new(script.into_bytes())),
            ..Provisioner::shell(&self.user)
        }
    }

    async fn remove(&self) -> Result<(), String> {
        let mut is_removed = self.is_removed.lock().await;
        if !*is_removed {
            self.executor.remove_user(&self.user).await?;
            *is_removed = true;
        }
        self.executor.remove_folder(self.folder.clone()).await
    }
}

#[async_trait]
impl files::Guest for UserExecution {
    async fn ask(&self, script: String, limit: usize) -> Result<String, String> {
        let command = Command {
            timeout: COPYING,
            output_limit: Some(limit),
            ..self.shell(UserRun::as_user(&self.user, script))
        };
        let result = self
            .executor
            .0
            .machine
            .commands
            .run(&command, &CancellationToken::new())
            .await;
        let failed = |why: String| format!("reading artifacts from the sandbox user failed: {why}");
        let result = result.map_err(|error| failed(error.to_string()))?;
        if result.exit_code == 0 {
            return Ok(result.stdout);
        }
        let redactor = &self.executor.0.sandbox.redactor;
        Err(failed(kinhin_core::command::failure_excerpt(&result, redactor)))
    }
}

#[async_trait]
impl Execution for UserExecution {
    /// kinhin may not end what root started. So a stop has root remove the user, which ends every process of the run, and
    /// `sudo` with the last of them.
    async fn run(&self, cancel: &CancellationToken, on_text: &mut OnText<'_>) -> Result<i32, LostError> {
        let command = Command {
            timeout: NO_LIMIT,
            retained_output: Some(RETAINED),
            ..self.shell(self.script.clone())
        };
        let (is_over, is_stuck) = (CancellationToken::new(), CancellationToken::new());
        let commands = &self.executor.0.sandbox.commands;
        let running = async {
            let never = CancellationToken::new();
            let ended = is_stuck
                .run_until_cancelled(stream(&**commands, &command, &never, on_text))
                .await;
            is_over.cancel();
            ended
        };
        let stopping = async {
            is_over.run_until_cancelled(cancel.cancelled()).await?;
            let removed = self.remove().await;
            if removed.is_err() {
                // It may never end then.
                is_stuck.cancel();
            }
            Some(removed)
        };
        match tokio::join!(running, stopping) {
            (_, Some(Ok(()))) => Err(LostError::Cancelled),
            (_, Some(Err(why))) => Err(LostError::Lost(why)),
            (ended, None) => ended.unwrap_or(Err(LostError::Cancelled)),
        }
    }

    async fn collect(&self, patterns: &[String], destination: &Path) -> Result<Vec<String>, String> {
        let sandbox = &self.executor.0.sandbox;
        let host = (&sandbox.os, &sandbox.log, HostOs::MacOs);
        files::collect(self, &UserRun::work(&self.user), host, patterns, destination).await
    }

    async fn destroy(&self) -> Result<(), String> {
        self.remove().await
    }
}
