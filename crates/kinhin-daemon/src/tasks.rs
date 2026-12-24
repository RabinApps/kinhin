//! The tasks of `tasks:`, which run beside the fleet and need none. `TaskService.swift`.
//!
//! What runs when is decided in [`kinhin_features::tasks`]. Here is what it needs of this daemon: the config, the stored
//! secrets, Docker and the folders.

mod answers;
mod config;
mod room;

use std::sync::{Arc, OnceLock};
use std::time::Duration;

use kinhin_config::Docker;
use kinhin_core::clock::Clock;
use kinhin_core::credentials::{self, Account};
use kinhin_core::host;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{LinuxPlatform, Secret};
use kinhin_features::alerts::Situation;
use kinhin_features::tasks::{
    DockerExecutor, HostExecutor, PlacedExecutor, Scheduler, TaskRunner, TaskSecrets, TaskStore,
};
use kinhin_runtimes::InstanceLedger;
use tokio::task::JoinHandle;
use tokio_util::sync::CancellationToken;

use crate::Workshop;
use crate::workshop::stored;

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
        let config = self.config.last_good()?;
        let problems = self.scheduler.alerts().borrow().clone();
        Some(Situation {
            alerts: config.alerts.clone(),
            is_running: true,
            problems,
        })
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
    let state = workshop.paths.state();
    let folder = state.join("tasks");
    let commands = outside.task_commands();
    let ledger = InstanceLedger::new(state.join("instances"), Arc::clone(os), log.clone());
    let docker = DockerExecutor {
        source: config,
        // Only finds and removes containers, whose size and image are no matter then.
        leftovers: outside.task_runtime(&usual_docker(), false),
        commands: Arc::clone(&commands),
        ledger: Arc::new(ledger),
        fleet: workshop.naming.clone(),
        os: Arc::clone(os),
        system: host::OS,
        clock: Arc::clone(clock),
        redactor: Arc::clone(redactor),
        log: log.clone(),
    };
    let host = HostExecutor {
        commands,
        os: Arc::clone(os),
        system: host::OS,
        work: folder.join("work"),
        home: workshop.home.clone(),
        log: log.clone(),
    };
    TaskRunner {
        executor: Arc::new(PlacedExecutor {
            os: host::OS,
            host: Arc::new(host),
            docker: Arc::new(docker),
        }),
        secrets: Arc::new(StoredSecrets(workshop.credentials.clone())),
        store: TaskStore::new(folder, Arc::clone(os), Arc::clone(clock), log.clone()),
        os: Arc::clone(os),
        clock: Arc::clone(clock),
        redactor: Arc::clone(redactor),
        log: log.clone(),
    }
}

/// `docker:` of a config that has none.
fn usual_docker() -> Docker {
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
