//! The daemon as a service of the user's, which runs at login and is started again when it ends: a `LaunchAgent` of launchd on
//! macOS (`Daemon+LaunchAgent.swift`), a user unit of systemd on Linux (`Daemon+Systemd.swift`), a task of the Task Scheduler
//! on Windows, which Swift does not have.
//!
//! It has the names that the Swift command gives it, so installing one kinhin puts it in the place of the other: only one
//! daemon can look after a host.

mod binary;
mod error;
mod launch_agent;
mod restart;
mod scheduler;
mod settings;
mod systemd;
mod task;
mod task_xml;

use std::collections::BTreeMap;
use std::ffi::{OsStr, OsString};
use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::Error;
use kinhin_core::clock::Clock;
use kinhin_core::command::{Command, CommandError, CommandRunner};
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::paths::{Paths, Platform};
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::redact::LogRedactor;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{HostOs, ShellResult};
use tokio_util::sync::CancellationToken;

use crate::Client;
pub use crate::handoff::HandoffError;
pub use binary::service_binary;
pub(crate) use binary::stable_path;
pub use error::ServiceError;
pub use launch_agent::TartHome;
pub use restart::{Patience, ProgramInUse};
pub use settings::{ServiceVariables, service_variables};
pub(crate) use task::{TaskPlace, task_check};

/// Far more than an agent or a unit takes.
const MAX_FILE_BYTES: u64 = 1024 * 1024;

/// What the service of this user is made with.
pub struct ServiceHost {
    /// Whose service it is. As a value, so that every system tests both.
    pub platform: Platform,
    /// Where kinhin's files are.
    pub paths: Paths,
    /// The user's home folder.
    pub home: PathBuf,
    /// `XDG_CONFIG_HOME`, for systemd. Ignored unless it is absolute.
    pub xdg_config_home: Option<OsString>,
    /// `KINHIN_LAUNCH_AGENTS_DIR`: the folder of the `LaunchAgents`, so that a test never touches the user's own.
    pub launch_agents: Option<OsString>,
    /// The value of `PATH`, where `systemctl` is.
    pub path: Option<OsString>,
    /// `SystemRoot`: the folder of Windows, where `schtasks` is.
    pub system_root: Option<OsString>,
    /// The variables of this process. The task on Windows passes a few of them on.
    pub environment: BTreeMap<String, String>,
    /// The name of the task on Windows in the place of the usual one, so that a test never touches the user's own.
    pub task: Option<String>,
    /// Reaches the daemon, which on Windows only ends in order when it is asked over the RPC.
    pub daemon: Client,
    /// The file system.
    pub os: Arc<dyn Os>,
    /// The date.
    pub clock: Arc<dyn Clock>,
    /// Runs `launchctl`, `systemctl` and `schtasks`.
    pub runner: Arc<dyn CommandRunner>,
    /// The log of the process.
    pub log: Log,
    /// Masks credentials.
    pub redactor: Arc<LogRedactor>,
}

/// Where the files are that describe a service of launchd or systemd.
#[derive(Clone, Copy)]
pub(crate) struct ServicePlace<'a> {
    /// The user's home folder.
    pub(crate) home: &'a Path,
    /// As in [`ServiceHost`].
    pub(crate) launch_agents: Option<&'a OsStr>,
    /// As in [`ServiceHost`].
    pub(crate) xdg_config_home: Option<&'a OsStr>,
}

impl ServiceHost {
    fn service_place(&self) -> ServicePlace<'_> {
        ServicePlace {
            home: &self.home,
            launch_agents: self.launch_agents.as_deref(),
            xdg_config_home: self.xdg_config_home.as_deref(),
        }
    }
}

/// The program that the installed service of launchd or systemd runs. `None` when none is installed or its file does not say.
/// The task of Windows has a check of its own, [`task_check`].
pub(crate) fn service_program(os: &dyn Os, system: HostOs, place: ServicePlace<'_>) -> Option<String> {
    let read = |file: PathBuf| read_bounded(os, &file, MAX_FILE_BYTES).ok();
    match system {
        HostOs::MacOs => launch_agent::program(&read(launch_agent::file(place))?),
        HostOs::Linux => systemd::program(&read(systemd::file(place))?),
        HostOs::Windows => None,
    }
}

/// Who runs services here.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Manager {
    Launchd,
    Systemd,
    TaskScheduler,
}

/// What was there before an install.
enum Before {
    Nothing,
    /// A service that this file describes.
    Service(Vec<u8>),
    Unreadable,
}

/// The service, installed or not.
pub struct InstalledDaemon {
    host: ServiceHost,
    manager: Manager,
    /// The file that describes it.
    file: PathBuf,
}

impl InstalledDaemon {
    /// The service of this user. Nothing is read or changed yet.
    #[must_use]
    pub fn new(host: ServiceHost) -> Self {
        let (manager, file) = match host.platform {
            Platform::MacOs => (Manager::Launchd, launch_agent::file(host.service_place())),
            Platform::Linux => (Manager::Systemd, systemd::file(host.service_place())),
            Platform::Windows => (Manager::TaskScheduler, task::file(host.paths.support())),
        };
        Self { host, manager, file }
    }

    /// Whether the file that describes it is there.
    #[must_use]
    pub fn is_installed(&self) -> bool {
        self.host.os.metadata(&self.file).is_ok()
    }

    /// What it is called: `LaunchAgent (com.kinhin.daemon)`.
    pub(crate) const fn name(&self) -> &'static str {
        match self.manager {
            Manager::Launchd => "LaunchAgent (com.kinhin.daemon)",
            Manager::Systemd => "service (kinhin.service)",
            Manager::TaskScheduler => "scheduled task (kinhin-daemon)",
        }
    }

    /// Whether [`install`](Self::install) uses the `tart_home:` of the config: a `LaunchAgent` carries it.
    #[must_use]
    pub fn carries_tart_home(&self) -> bool {
        self.manager == Manager::Launchd
    }

    /// Writes the service for the program `binary`, which [`service_binary`] gave, and starts it. A daemon that runs is
    /// replaced, so installing again after an upgrade picks up the new program.
    ///
    /// An install that fails leaves the service as it was, so that nothing looks installed that does not run. Swift leaves
    /// the new file.
    ///
    /// # Errors
    /// [`ServiceError`] with the step that failed.
    pub async fn install(
        &self,
        binary: &str,
        tart_home: TartHome,
        cancel: &CancellationToken,
    ) -> Result<(), ServiceError> {
        let (text, name) = match self.manager {
            Manager::Launchd => (self.agent(binary, tart_home).into_bytes(), "launchagent"),
            Manager::Systemd => (systemd::unit(binary)?.into_bytes(), "systemd unit"),
            Manager::TaskScheduler => (
                self.task_settings(binary, cancel).await?,
                "settings of the scheduled task",
            ),
        };
        let before = self.before();
        self.write_file(&text)?;
        let written = format!("{name} written to {}", self.file.display());
        self.log().info("daemon", &written);
        let loaded = match self.manager {
            Manager::Launchd => self.load_agent(cancel).await,
            Manager::Systemd => self.load_unit(cancel).await,
            Manager::TaskScheduler => self.load_task(cancel).await,
        };
        if loaded.is_err() {
            self.undo(before).await;
        }
        loaded
    }

    /// The file as it is now.
    fn before(&self) -> Before {
        match read_bounded(&*self.host.os, &self.file, MAX_FILE_BYTES) {
            Ok(text) => Before::Service(text),
            Err(Error::Os(error)) if error.kind() == ErrorKind::NotFound => Before::Nothing,
            Err(_) => Before::Unreadable,
        }
    }

    /// Takes an install back. What goes wrong here is only logged: the user has to know why the install failed.
    async fn undo(&self, before: Before) {
        // The one of the install may be what ended it.
        let cancel = &CancellationToken::new();
        let undone = match before {
            Before::Nothing => self.uninstall(cancel).await,
            Before::Service(text) => match self.write_file(&text) {
                Ok(()) => {
                    match self.manager {
                        Manager::Launchd => self.reload_agent(cancel).await,
                        Manager::Systemd => self.reload_unit(cancel).await,
                        Manager::TaskScheduler => self.reload_task(cancel).await,
                    }
                    Ok(())
                }
                error => error,
            },
            Before::Unreadable => {
                let text = "the service that was there could not be read, so the new one stays";
                self.log().warn("daemon", text);
                return;
            }
        };
        let text = match undone {
            Ok(()) => "the install failed, and the service is as it was before".to_owned(),
            Err(error) => format!("the install failed and could not be taken back: {error}"),
        };
        self.log().warn("daemon", &text);
    }

    /// Stops the daemon and removes the service. Stopping is best effort, because it may not run; that the file goes is what
    /// matters. The instances and their jobs stay, for the next daemon.
    ///
    /// # Errors
    /// When the file or the task cannot be removed.
    pub async fn uninstall(&self, cancel: &CancellationToken) -> Result<(), ServiceError> {
        match self.manager {
            Manager::Launchd => self.uninstall_agent(cancel).await,
            Manager::Systemd => self.uninstall_unit(cancel).await,
            Manager::TaskScheduler => self.uninstall_task(cancel).await,
        }
    }

    fn log(&self) -> &Log {
        &self.host.log
    }

    async fn run(
        &self,
        program: &Path,
        arguments: &[&str],
        seconds: u64,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, CommandError> {
        let command = Command {
            timeout: Duration::from_secs(seconds),
            ..Command::new(program, arguments.iter().copied())
        };
        self.host.runner.run(&command, cancel).await
    }

    /// Logs that `what` did not run. A command that ran and failed is not worth a line: that is how one says that there was
    /// nothing to stop.
    fn note_failure(&self, what: &str, result: Result<ShellResult, CommandError>) {
        match result {
            Ok(_) | Err(CommandError::Cancelled) => {}
            Err(error) => self.log().warn("daemon", &format!("{what} failed: {error}")),
        }
    }

    /// Writes the file that describes the service.
    fn write_file(&self, text: &[u8]) -> Result<(), ServiceError> {
        let Self { host, file, .. } = self;
        let folder = file.parent().unwrap_or(file);
        create_private_directory(&*host.os, folder)
            .and_then(|()| write_private_file(&*host.os, text, file))
            .map_err(|source| self.unchanged(source))
    }

    fn remove_file(&self) -> Result<(), ServiceError> {
        if !self.is_installed() {
            return Ok(());
        }
        let removed = self.host.os.remove_file(&self.file);
        removed.map_err(|error| self.unchanged(error.into()))
    }

    fn unchanged(&self, source: kinhin_core::Error) -> ServiceError {
        ServiceError::File {
            path: self.file.clone(),
            source,
        }
    }
}

/// `text` in an XML file, also between quotes.
fn escaped(text: &str) -> String {
    text.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
        .replace('"', "&quot;")
        .replace('\'', "&apos;")
}

#[cfg(test)]
mod tests {
    use super::*;
    use kinhin_core::os::SystemOs;

    /// `testTheUnitNamesItsBinary`: each file is read as the install writes it.
    #[test]
    fn the_program_of_a_service_is_the_one_that_was_installed() {
        let folder = tempfile::tempdir().unwrap();
        let agents = folder.path().join("agents");
        let place = ServicePlace {
            home: folder.path(),
            launch_agents: Some(agents.as_os_str()),
            xdg_config_home: Some(folder.path().as_os_str()),
        };
        let look = |system| service_program(&SystemOs, system, place);
        for system in [HostOs::MacOs, HostOs::Linux, HostOs::Windows] {
            assert_eq!(look(system), None, "nothing is installed");
        }
        let write = |file: PathBuf, text: &str| {
            std::fs::create_dir_all(file.parent().unwrap()).unwrap();
            std::fs::write(file, text).unwrap();
        };
        let binary = "/opt/100% me & you/kinhin";
        let agent = launch_agent::plist(binary, Path::new("/logs"), &BTreeMap::new());
        write(launch_agent::file(place), &agent);
        write(systemd::file(place), &systemd::unit(binary).unwrap());
        for system in [HostOs::MacOs, HostOs::Linux] {
            assert_eq!(look(system).as_deref(), Some(binary));
        }
        assert_eq!(look(HostOs::Windows), None);
    }

    #[test]
    fn a_file_that_names_no_program_says_nothing() {
        for agent in [
            "no plist",
            "<plist version=\"1.0\"><array/></plist>",
            "<plist version=\"1.0\"><dict/></plist>",
            "<plist version=\"1.0\"><dict><key>ProgramArguments</key><true/></dict></plist>",
            "<plist version=\"1.0\"><dict><key>ProgramArguments</key><array/></dict></plist>",
            "<plist version=\"1.0\"><dict><key>ProgramArguments</key><array><true/></array></dict></plist>",
        ] {
            assert_eq!(launch_agent::program(agent.as_bytes()), None, "{agent}");
        }
        for unit in [
            &b"\xff"[..],
            b"[Service]",
            b"ExecStart=/bin/kinhin daemon",
            b"ExecStart=\"/bin/kinhin",
        ] {
            assert_eq!(systemd::program(unit), None);
        }
    }
}
