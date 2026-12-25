//! The test of a workflow file: which file may be read, and which containers its jobs get.

use std::path::Path;
use std::sync::Arc;

use kinhin_config::{Config, Task, TaskIsolation};
use kinhin_domain::IsolationMode;
use kinhin_features::tasks::{DockerPlace, DockerSource, RuntimeProblem, StartError};
use kinhin_features::workflow::{Reader, WorkflowError, WorkflowSource, WorkflowTester};

use super::config::{place, refused};
use super::{IMAGE, docker_executor};
use crate::Workshop;
use crate::workshop::SetupError;

impl Workshop {
    /// Runs workflow files in Docker, as the config says that it is by then.
    #[must_use]
    pub fn workflow_tester(&self) -> WorkflowTester {
        let docker = docker_executor(self, Arc::new(WorkflowPlaces(self.clone())));
        WorkflowTester { docker }
    }

    /// Reads the workflow file at `path`. With `only_own` it and the folder of its project have to belong to the user of
    /// this process, for whoever asks from another one.
    ///
    /// # Errors
    ///
    /// When it is no workflow, or none that may run.
    pub fn read_workflow(&self, path: &Path, only_own: bool) -> Result<WorkflowSource, WorkflowError> {
        let reader = Reader {
            os: &*self.os,
            home: &self.home,
            only_own,
        };
        reader.read(path)
    }
}

/// The containers for the jobs of workflows. The kernel is only shared with others when no runner of the config is `strict`:
/// what a workflow of a project may reach here is never more than what it may reach in CI.
struct WorkflowPlaces(Workshop);

impl WorkflowPlaces {
    /// The config as it is now, or the usual one when there is none yet.
    fn config(&self) -> Result<Config, String> {
        let Self(workshop) = self;
        let text = match workshop.config_bytes() {
            Err(SetupError::NoConfig(_)) => Ok(format!("docker: {{image: {IMAGE}}}")),
            bytes => bytes.and_then(|bytes| workshop.config_text(bytes)),
        };
        let loaded = text.and_then(|text| Ok(workshop.load(&text)?));
        let loaded = loaded.map_err(|why| workshop.without_secrets(&why.to_string(), None));
        loaded.map(|loaded| loaded.config)
    }
}

impl DockerSource for WorkflowPlaces {
    fn place(&self, task: &Task) -> Result<DockerPlace, StartError> {
        let config = self.config();
        let config = config.map_err(|detail| refused(RuntimeProblem::ConfigUnreadable { detail }))?;
        let isolation = if has_strict_runner(&config) {
            TaskIsolation::Strict
        } else {
            TaskIsolation::Shared
        };
        let task = Task {
            isolation,
            ..task.clone()
        };
        place(&self.0, &config, &task)
    }
}

/// Whether the fleet or one of its accounts is `strict`, which is what counts when nothing is said.
fn has_strict_runner(config: &Config) -> bool {
    let fleet = config.fleet.isolation.unwrap_or(IsolationMode::Strict);
    let accounts = config.accounts.iter().map(|account| config.required_isolation(account));
    accounts.chain([fleet]).any(|mode| mode == IsolationMode::Strict)
}
