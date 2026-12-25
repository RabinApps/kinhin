//! The task on Windows. Swift has no counterpart.
//!
//! It is a task that starts when the user logs on, and not a service of Windows: a service runs as another user, who sees
//! neither the tokens in the user's Credential Manager nor Docker Desktop. The daemon is a program for a terminal, so the task
//! runs a launcher beside it that hides its window, and starts it again when it failed.

use std::path::{Path, PathBuf};
use std::time::Duration;

use kinhin_core::Error as CoreError;
use kinhin_core::command::{CommandRunner, failure_excerpt};
use kinhin_core::os::Os;
use kinhin_core::private_file::write_private_file;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::ShellResult;
use kinhin_schema::rpc::{DoctorReplyCheck, RpcMethod};
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use super::scheduler::{OwnTask, Scheduler, TaskState};
use super::settings::{SUPPORT, TaskSettings, allowed, holds_a_credential};
use super::{InstalledDaemon, MAX_FILE_BYTES, ServiceError, task_xml};
use crate::doctor::check;
use crate::{DaemonLock, Error, lock_path};

/// The program that the task runs. It is beside kinhin's own.
const LAUNCHER: &str = "kinhin-background.exe";
/// How long the daemon may take to say that it will end.
const ASK_LIMIT: Duration = Duration::from_secs(10);
/// More than the daemon takes to let go of its instances.
const END_LIMIT: Duration = Duration::from_secs(30);
/// For the Task Scheduler, which ends a program without asking it.
const KILL_LIMIT: Duration = Duration::from_secs(10);
/// How long a new daemon may take to answer, unless it only waits for a forge.
const START_LIMIT: Duration = Duration::from_secs(30);
const POLL: Duration = Duration::from_millis(500);

/// The settings of the task, in the support folder.
pub(super) fn file(support: &Path) -> PathBuf {
    support.join("daemon-service.json")
}

impl InstalledDaemon {
    /// The settings of a task for `binary`, once nothing is in its way.
    pub(super) async fn task_settings(
        &self,
        binary: &str,
        cancel: &CancellationToken,
    ) -> Result<Vec<u8>, ServiceError> {
        let program = plain(binary).to_owned();
        let launcher = launcher(&program);
        if self.host.os.metadata(&launcher).is_err() {
            return Err(ServiceError::NoLauncher(launcher));
        }
        for path in [&launcher, &self.file] {
            require_usable(&path.to_string_lossy())?;
        }
        if !self.is_installed() && self.host.daemon.is_alive().await {
            return Err(ServiceError::OtherDaemon);
        }
        // Without the user nothing could be registered, or taken back.
        self.own_task(cancel).await?;
        let environment = self.task_environment();
        Ok(TaskSettings { program, environment }.text())
    }

    /// The variables of the settings that are there, as the user may have added some, and over them those of this process.
    fn task_environment(&self) -> super::ServiceVariables {
        // Without settings that can be read there is nothing to keep.
        let mut environment = self.settings().map(|settings| settings.environment).unwrap_or_default();
        for (name, value) in allowed(self.host.environment.clone()) {
            if holds_a_credential(&*self.host.redactor, &value) {
                let text = format!("{name} holds a credential, so the daemon does not get it");
                self.log().warn("daemon", &text);
            } else if name == SUPPORT {
                // It can be relative, and the task runs in another folder.
                environment.insert(name, self.host.paths.support().to_string_lossy().into_owned());
            } else {
                environment.insert(name, value);
            }
        }
        environment
    }

    fn settings(&self) -> Result<TaskSettings, CoreError> {
        let text = read_bounded(&*self.host.os, &self.file, MAX_FILE_BYTES)?;
        TaskSettings::parse(&text).map_err(|error| CoreError::Os(error.into()))
    }

    /// Registers the task of the settings and starts it. A daemon of an earlier install ends first.
    pub(super) async fn load_task(&self, cancel: &CancellationToken) -> Result<(), ServiceError> {
        self.renew_task(cancel).await?;
        self.wait_for_start(cancel).await
    }

    /// Does the same after a failed install, as far as it works, and does not wait for the daemon.
    pub(super) async fn reload_task(&self, cancel: &CancellationToken) {
        if let Err(error) = self.renew_task(cancel).await {
            let text = format!("the old daemon could not be started again: {error}");
            self.log().warn("daemon", &text);
        }
    }

    async fn renew_task(&self, cancel: &CancellationToken) -> Result<(), ServiceError> {
        self.stop_task(cancel).await?;
        let task = self.own_task(cancel).await?;
        self.register(&task, cancel).await?;
        self.start_task(cancel).await
    }

    /// Ends the daemon. The task stays.
    pub(super) async fn stop_task(&self, cancel: &CancellationToken) -> Result<(), ServiceError> {
        let task = self.own_task(cancel).await?;
        self.end_daemon(&task, cancel).await
    }

    /// Starts the daemon after [`stop_task`](Self::stop_task).
    pub(super) async fn start_task(&self, cancel: &CancellationToken) -> Result<(), ServiceError> {
        let task = self.own_task(cancel).await?;
        let started = self.scheduler().schtasks(&["/Run", "/TN", &task.name], cancel).await?;
        self.require(&started, "/Run")
    }

    pub(super) async fn uninstall_task(&self, cancel: &CancellationToken) -> Result<(), ServiceError> {
        let task = self.own_task(cancel).await?;
        self.end_daemon(&task, cancel).await?;
        let scheduler = self.scheduler();
        let deleted = scheduler
            .schtasks(&["/Delete", "/TN", &task.name, "/F"], cancel)
            .await?;
        // It also fails when there is none.
        if !deleted.succeeded() && scheduler.state(&task, cancel).await? != TaskState::Missing {
            return Err(ServiceError::TaskNotRemoved(self.excerpt(&deleted)));
        }
        self.remove_file()
    }

    fn scheduler(&self) -> Scheduler<'_> {
        Scheduler {
            runner: &*self.host.runner,
            system_root: self.host.system_root.as_deref(),
        }
    }

    async fn own_task(&self, cancel: &CancellationToken) -> Result<OwnTask, ServiceError> {
        let task = self.scheduler().own_task(self.host.task.as_deref(), cancel).await?;
        task.ok_or(ServiceError::UnknownUser)
    }

    /// Hands the task to the Task Scheduler, in the place of the one it has.
    async fn register(&self, task: &OwnTask, cancel: &CancellationToken) -> Result<(), ServiceError> {
        let settings = self.settings().map_err(|source| self.unchanged(source))?;
        let launcher = launcher(&settings.program);
        let text = task_xml::file(task, &launcher.to_string_lossy(), &self.file.to_string_lossy());
        let (os, path) = (&*self.host.os, self.file.with_file_name("daemon-task.xml"));
        if let Err(source) = write_private_file(os, &text, &path) {
            return Err(ServiceError::File { path, source });
        }
        let file = path.to_string_lossy();
        let arguments = ["/Create", "/TN", &task.name, "/XML", &file, "/F"];
        let created = self.scheduler().schtasks(&arguments, cancel).await;
        if let Err(error) = os.remove_file(&path) {
            let text = format!("could not remove {}: {error}", path.display());
            self.log().warn("daemon", &text);
        }
        self.require(&created?, "/Create")
    }

    /// Asks the daemon of the service to end and waits for that. The task is only ended when that takes too long, or nobody
    /// answers: Windows then kills the daemon.
    async fn end_daemon(&self, task: &OwnTask, cancel: &CancellationToken) -> Result<(), ServiceError> {
        if self.is_asked_to_end().await {
            if self.has_ended(task, END_LIMIT, cancel).await? {
                return Ok(());
            }
            let text = format!("the daemon did not end within {END_LIMIT:?}, so its task is ended");
            self.log().warn("daemon", &text);
        }
        // It fails when the task does not run or is not there. What counts is whether it runs afterwards.
        let ended = self.scheduler().schtasks(&["/End", "/TN", &task.name], cancel).await?;
        if self.has_ended(task, KILL_LIMIT, cancel).await? {
            return Ok(());
        }
        Err(ServiceError::RestartFailed {
            step: "schtasks /End",
            why: format!("the old daemon still runs. {}", self.excerpt(&ended)),
        })
    }

    /// Whether a daemon says that it will end. One in a terminal, without a service, is not ours to end.
    async fn is_asked_to_end(&self) -> bool {
        if !self.is_installed() {
            return false;
        }
        let why = match self.host.daemon.send(RpcMethod::Shutdown, None, ASK_LIMIT).await {
            Ok(answer) if answer.ok => return true,
            Err(Error::ConnectionFailed { .. }) => return false,
            Ok(answer) => answer.error.unwrap_or_default(),
            Err(error) => error.to_string(),
        };
        let text = format!("the daemon could not be asked to end: {why}");
        self.log().warn("daemon", &text);
        false
    }

    /// Waits until the task does not run any more, which is when its daemon is gone. `false` when that takes longer than `limit`.
    async fn has_ended(
        &self,
        task: &OwnTask,
        limit: Duration,
        cancel: &CancellationToken,
    ) -> Result<bool, ServiceError> {
        let deadline = Instant::now() + limit;
        while self.scheduler().state(task, cancel).await? == TaskState::Running {
            if Instant::now() >= deadline {
                return Ok(false);
            }
            sleep(POLL).await;
        }
        Ok(true)
    }

    /// Waits until the new daemon answers. One that has its lock but does not answer yet waits for a forge, and is fine.
    async fn wait_for_start(&self, cancel: &CancellationToken) -> Result<(), ServiceError> {
        let is_there = async {
            let deadline = Instant::now() + START_LIMIT;
            while self.host.daemon.ping().await.is_err() {
                if Instant::now() >= deadline {
                    return false;
                }
                sleep(POLL).await;
            }
            true
        };
        let is_there = cancel.run_until_cancelled(is_there).await;
        if is_there.ok_or(ServiceError::Cancelled)? {
            return Ok(());
        }
        let lock = DaemonLock::acquire(&*self.host.os, &lock_path(&self.host.paths));
        if let Err(Error::AlreadyRunning) = lock {
            let text = "the daemon runs, but does not answer yet; `kinhin logs` may say why";
            self.log().warn("daemon", text);
            return Ok(());
        }
        let last = self.last_logged_error();
        let last = last.map(|error| format!(". The last daemon error: {error}"));
        let text = format!(
            "the task was started, but no daemon answers{}",
            last.unwrap_or_default()
        );
        Err(ServiceError::TaskFailed(text))
    }

    /// Fails when `schtasks` did in this step.
    fn require(&self, result: &ShellResult, step: &str) -> Result<(), ServiceError> {
        if result.succeeded() {
            return Ok(());
        }
        let why = self.excerpt(result);
        Err(ServiceError::TaskFailed(format!("schtasks {step}: {why}")))
    }

    fn excerpt(&self, result: &ShellResult) -> String {
        failure_excerpt(result, &self.host.redactor)
    }
}

/// `path` as a person writes it. Windows calls the real path of a program `\\?\C:\…`, which not every program understands.
fn plain(path: &str) -> &str {
    let on_a_drive = path.strip_prefix(r"\\?\").filter(|rest| rest.get(1..2) == Some(":"));
    on_a_drive.unwrap_or(path)
}

fn launcher(program: &str) -> PathBuf {
    Path::new(program).with_file_name(LAUNCHER)
}

/// Refuses what the Task Scheduler would replace by something else, `%NAME%` and `$(Arg0)`, and what ends the quotes.
fn require_usable(path: &str) -> Result<(), ServiceError> {
    let is_special = |character: char| character.is_control() || matches!(character, '"' | '%');
    if path.contains(is_special) || path.contains("$(") {
        return Err(ServiceError::UnusableTaskPath(path.to_owned()));
    }
    Ok(())
}

/// Where the doctor looks for the task.
pub(crate) struct TaskPlace<'a> {
    pub(crate) support: &'a Path,
    pub(crate) system_root: Option<&'a str>,
    pub(crate) os: &'a dyn Os,
    pub(crate) runner: &'a dyn CommandRunner,
}

/// The doctor's row about the task.
pub(crate) async fn task_check(place: TaskPlace<'_>) -> DoctorReplyCheck {
    let row = |ok, detail: &str| check("daemon-task", "Daemon starts when you log on", ok, detail, None);
    if place.os.metadata(&file(place.support)).is_err() {
        return row(true, "not installed — `kinhin daemon install` does it");
    }
    let scheduler = Scheduler {
        runner: place.runner,
        system_root: place.system_root.map(AsRef::as_ref),
    };
    let cancel = CancellationToken::new();
    let state = async {
        let task = scheduler.own_task(None, &cancel).await?;
        let task = task.ok_or(ServiceError::UnknownUser)?;
        scheduler.state(&task, &cancel).await.map_err(ServiceError::from)
    };
    match state.await {
        Ok(TaskState::Running) => row(true, "the scheduled task runs"),
        Ok(TaskState::Waiting(result)) => {
            let result = result
                .map(|result| format!(" (last result {result})"))
                .unwrap_or_default();
            let text = format!("the scheduled task does not run{result} — `kinhin daemon restart` starts it");
            row(false, &text)
        }
        Ok(TaskState::Disabled) => row(
            false,
            "the scheduled task is switched off — `kinhin daemon install` repairs it",
        ),
        Ok(TaskState::Missing) => row(
            false,
            "the scheduled task is gone — `kinhin daemon install` makes it again",
        ),
        Err(error) => row(false, &format!("could not ask the Task Scheduler: {error}")),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_real_path_is_written_as_a_person_does() {
        for (path, expected) in [
            (
                r"\\?\C:\Program Files\kinhin\kinhin.exe",
                r"C:\Program Files\kinhin\kinhin.exe",
            ),
            (r"\\?\UNC\server\share\kinhin.exe", r"\\?\UNC\server\share\kinhin.exe"),
            (r"C:\kinhin.exe", r"C:\kinhin.exe"),
        ] {
            assert_eq!(plain(path), expected);
        }
    }
}
