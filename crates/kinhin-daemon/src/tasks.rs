//! The tasks of `tasks:`, which run beside the fleet and need none. `TaskService.swift`.
//!
//! What runs when is decided in [`kinhin_features::tasks`]. Here is what it needs of this daemon: the config, the stored
//! secrets, Docker and the folders.

mod answers;
mod check;
mod config;
mod edit;
mod room;
mod users;
mod videos;
mod workflows;

use std::ffi::OsString;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};
use std::time::Duration;

use kinhin_config::{Docker, Machine};
use kinhin_core::clock::Clock;
use kinhin_core::credentials::{self, Account};
use kinhin_core::os::Os;
use kinhin_core::redact::LogRedactor;
use kinhin_core::{executable, host};
use kinhin_domain::{LinuxPlatform, Secret};
use kinhin_features::alerts::Situation;
use kinhin_features::sandbox::{
    HelperProcess, LaunchdKeeper, Locate, MacParts, OWN_USER_FILE, Sandbox, SandboxPolicy, exposed_variables,
};
use kinhin_features::tasks::{
    DockerExecutor, DockerSource, HostExecutor, PlacedExecutor, SandboxExecutor, Scheduler, TaskRunner, TaskSecrets,
    TaskStore,
};
use kinhin_runtimes::InstanceLedger;
use tokio::task::JoinHandle;
use tokio_util::sync::CancellationToken;

use crate::Workshop;
use crate::workshop::stored;

pub(crate) use answers::{named, on_the_wire};
pub(crate) use config::ConfigFile;

/// How long `cancel_tasks` waits for the runs to end. Whoever restarts the daemon goes on after that.
/// `TaskScheduler.cancelRuns`.
const CANCEL: Duration = Duration::from_secs(15);

/// The image of a config without `docker:`.
const IMAGE: &str = "kinhin-ci-linux";

/// The tasks of this daemon.
#[derive(Clone)]
pub(crate) struct Tasks {
    pub(crate) scheduler: Scheduler,
    config: Arc<ConfigFile>,
    store: TaskStore,
    secrets: Arc<dyn TaskSecrets>,
    clock: Arc<dyn Clock>,
    redactor: Arc<LogRedactor>,
    /// Looked for once: there are hundreds, in as many files.
    time_zones: Arc<OnceLock<Vec<String>>>,
}

impl Tasks {
    /// Runs the tasks until `cancel` is cancelled. The work that is returned is over once the last run is recorded.
    pub(crate) fn start(workshop: &Workshop, cancel: CancellationToken) -> (Self, JoinHandle<()>) {
        let config = Arc::new(ConfigFile::new(workshop.clone()));
        let runner = runner(workshop, Arc::clone(&config));
        let (store, secrets) = (runner.store.clone(), Arc::clone(&runner.secrets));
        let (scheduler, schedule) = Scheduler::new(runner, config.clone());
        let tasks = Self {
            scheduler,
            config,
            store,
            secrets,
            clock: Arc::clone(&workshop.clock),
            redactor: Arc::clone(&workshop.redactor),
            time_zones: Arc::default(),
        };
        (tasks, tokio::spawn(schedule.run(cancel)))
    }

    /// How many runs go on.
    pub(crate) fn running(&self) -> usize {
        self.scheduler.running()
    }

    /// Stops every run.
    pub(crate) async fn cancel_all(&self) {
        self.scheduler.cancel_all(CANCEL).await;
    }

    /// The tasks for the webhooks, unless no config was ever good.
    pub(crate) fn situation(&self) -> Option<Situation> {
        let config = self.config.last_good()?.config;
        let problems = self.scheduler.alerts().borrow().clone();
        Some(Situation {
            alerts: config.alerts.clone(),
            is_running: true,
            problems,
        })
    }
}

/// Finds programs in the folders of `path`.
fn locate(os: Arc<dyn Os>, path: Option<OsString>) -> Locate {
    Arc::new(move |name| executable::find(&*os, name, None, path.as_deref(), &[]))
}

/// The sandbox for tasks on this machine. Doctor and `isolation_status` ask the same one.
pub(crate) fn sandbox(workshop: &Workshop) -> Sandbox {
    let environment = &workshop.credentials.environment;
    let path = environment.value("PATH").map(OsString::from);
    let inherited = SandboxPolicy::ENVIRONMENT.into_iter().filter_map(|name| {
        let value = environment.value(name)?;
        Some((name.to_owned(), value.to_string_lossy().into_owned()))
    });
    let commands = workshop.outside.task_commands();
    let kinhin = workshop.outside.task_supervisor();
    Sandbox {
        mac: MacParts {
            helper: Arc::new(HelperProcess::beside(&kinhin, Arc::clone(&commands))),
            kinhin,
            launchd: LaunchdKeeper::new(
                Arc::clone(&commands),
                Arc::clone(&workshop.os),
                workshop.log.clone(),
                &workshop.home,
            ),
            own_user_file: PathBuf::from(OWN_USER_FILE),
            exposed: exposed_variables(environment.names()),
        },
        commands,
        os: Arc::clone(&workshop.os),
        system: host::OS,
        arch: host::ARCH,
        locate: locate(Arc::clone(&workshop.os), path),
        home: workshop.home.clone(),
        support: workshop.paths.support().to_owned(),
        work: work_folder(workshop),
        sockets: PathBuf::from("/tmp"),
        processes: PathBuf::from("/proc"),
        environment: inherited.collect(),
        probe: Arc::new(Machine),
        redactor: Arc::clone(&workshop.redactor),
        log: workshop.log.clone(),
    }
}

impl Workshop {
    /// The files of the tasks, which the daemon has too.
    #[must_use]
    pub fn task_store(&self) -> TaskStore {
        let (os, clock) = (Arc::clone(&self.os), Arc::clone(&self.clock));
        TaskStore::new(self.paths.state().join("tasks"), os, clock, self.log.clone())
    }

    /// Runs tasks as the daemon does, for a command that finds no daemon.
    #[must_use]
    pub fn task_runner(&self) -> TaskRunner {
        runner(self, Arc::new(ConfigFile::new(self.clone())))
    }
}

/// The folder with one folder for each run on this machine.
fn work_folder(workshop: &Workshop) -> PathBuf {
    workshop.paths.state().join("tasks").join("work")
}

/// Runs what needs a closed container, of the size and with the image that `source` says.
fn docker_executor(workshop: &Workshop, source: Arc<dyn DockerSource>) -> DockerExecutor {
    let Workshop { os, log, outside, .. } = workshop;
    let instances = workshop.paths.state().join("instances");
    DockerExecutor {
        source,
        // Only finds and removes containers, whose size and image are no matter then.
        leftovers: outside.task_runtime(&usual_docker(), false),
        commands: outside.task_commands(),
        ledger: Arc::new(InstanceLedger::new(instances, Arc::clone(os), log.clone())),
        fleet: workshop.naming.clone(),
        os: Arc::clone(os),
        system: host::OS,
        clock: Arc::clone(&workshop.clock),
        redactor: Arc::clone(&workshop.redactor),
        log: log.clone(),
    }
}

/// Runs tasks as `workshop` says.
fn runner(workshop: &Workshop, config: Arc<ConfigFile>) -> TaskRunner {
    let Workshop {
        os,
        clock,
        log,
        redactor,
        outside,
        ..
    } = workshop;
    let host = HostExecutor {
        commands: outside.task_commands(),
        os: Arc::clone(os),
        system: host::OS,
        work: work_folder(workshop),
        home: workshop.home.clone(),
        supervisor: outside.task_supervisor(),
        log: log.clone(),
    };
    TaskRunner {
        executor: Arc::new(PlacedExecutor {
            os: host::OS,
            host: Arc::new(host),
            sandbox: Arc::new(SandboxExecutor(sandbox(workshop))),
            sandbox_user: users::user_executor(workshop),
            docker: Arc::new(docker_executor(workshop, config)),
        }),
        secrets: Arc::new(StoredSecrets(workshop.credentials.clone())),
        store: workshop.task_store(),
        os: Arc::clone(os),
        clock: Arc::clone(clock),
        redactor: Arc::clone(redactor),
        log: log.clone(),
    }
}

/// `docker:` of a config that has none.
pub(crate) fn usual_docker() -> Docker {
    Docker::new(IMAGE.to_owned(), LinuxPlatform::native(host::ARCH))
}

/// The secrets of tasks among the stored tokens. Opened anew each time, so that a store that did not work once is tried
/// again.
struct StoredSecrets(credentials::Settings);

impl TaskSecrets for StoredSecrets {
    fn read(&self, item: &str) -> Result<Option<Secret<String>>, String> {
        stored(self.0.clone(), &Account::task(item))
    }
}

#[cfg(test)]
mod tests {
    use kinhin_core::os::SystemOs;

    use super::*;

    /// No sandbox looks for a program on Windows.
    #[test]
    fn a_program_is_found_in_the_path() {
        let program = std::env::current_exe().unwrap();
        let name = program.file_stem().unwrap().to_str().unwrap();
        let folder = program.parent().unwrap().as_os_str().to_owned();
        let found = locate(Arc::new(SystemOs), Some(folder));
        assert_eq!(found(name), Some(program.clone()));
        assert_eq!(found("kinhin-has-no-such-program"), None);
    }
}
