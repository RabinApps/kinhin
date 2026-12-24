//! What the tasks take from the config file, read again whenever it changed: a new task needs no `reload_config`.
//! `TaskService.ConfigSource`.

use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use kinhin_config::{Config, Docker, Task, TaskIsolation};
use kinhin_features::tasks::{
    DockerPlace, DockerSource, RuntimeProblem, StartError, TaskProblem, TaskSource, image_reference,
};

use super::room::room;
use super::usual_docker;
use crate::Workshop;

/// The config file, for the tasks.
pub(crate) struct ConfigFile {
    workshop: Workshop,
    /// The last look at it. A leaf lock.
    seen: Mutex<Seen>,
}

#[derive(Default)]
struct Seen {
    /// The file that the rest is about.
    revision: Option<String>,
    /// Why it is of no use.
    problem: Option<String>,
    /// The last config that was.
    good: Option<Arc<Config>>,
}

impl ConfigFile {
    pub(crate) fn new(workshop: Workshop) -> Self {
        let seen = Mutex::default();
        Self { workshop, seen }
    }

    fn seen(&self) -> MutexGuard<'_, Seen> {
        self.seen.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// The config as it is now. It reads the file, but only loads one that changed.
    ///
    /// Its warnings are logged by the engine, not here.
    pub(crate) fn current(&self) -> Result<Arc<Config>, String> {
        let workshop = &self.workshop;
        let revision = workshop.config_revision();
        if self.seen().revision.as_ref() != Some(&revision) {
            let text = workshop.config_bytes().and_then(|bytes| workshop.config_text(bytes));
            let loaded = text.and_then(|text| Ok(workshop.load(&text)?));
            let mut seen = self.seen();
            seen.revision = Some(revision);
            seen.problem = None;
            match loaded {
                Ok(loaded) => seen.good = Some(Arc::new(loaded.config)),
                Err(why) => seen.problem = Some(workshop.without_secrets(&why.to_string(), None)),
            }
        }
        let seen = self.seen();
        let problem = seen.problem.clone();
        seen.good
            .clone()
            .filter(|_| problem.is_none())
            .ok_or(problem.unwrap_or_default())
    }

    /// The last config that was good, if any was.
    pub(crate) fn last_good(&self) -> Option<Arc<Config>> {
        self.seen().good.clone()
    }
}

impl TaskSource for ConfigFile {
    fn load(&self) -> Result<Vec<Task>, String> {
        self.current().map(|config| config.tasks.clone())
    }
}

impl DockerSource for ConfigFile {
    fn place(&self, task: &Task) -> Result<DockerPlace, StartError> {
        let refused = |problem| StartError::Refused(TaskProblem::Runtime { problem });
        let config = self
            .current()
            .map_err(|detail| refused(RuntimeProblem::ConfigUnreadable { detail }))?;
        let docker = config.docker.clone().unwrap_or_else(usual_docker);
        let image = image_reference(task.image.as_ref().unwrap_or(&docker.image))?.to_owned();
        let docker = Docker { image, ..docker };
        let outside = &self.workshop.outside;
        let total = room(&config, &docker, &outside.resources());
        let total = total.map_err(|binding_constraint| refused(RuntimeProblem::NoRoom { binding_constraint }))?;
        // It may be installed until the next try.
        let missing = || StartError::Failed("Docker is not installed (docker was not found).".to_owned());
        let program = outside.programs().docker.ok_or_else(missing)?;
        let boot_timeout = u64::try_from(config.guest.boot_timeout).unwrap_or(0);
        Ok(DockerPlace {
            runtime: outside.task_runtime(&docker, task.isolation == TaskIsolation::Shared),
            program,
            image: docker.image,
            boot_timeout: Duration::from_secs(boot_timeout),
            total,
        })
    }
}
