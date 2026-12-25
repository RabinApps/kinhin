//! Runs a task in a Docker container of its own, which is removed afterwards. The Docker part of `VMTaskExecutor.swift`.
//!
//! The container is always as closed as that of a `strict` runner: it has no kernel of its own to fall back on. What the
//! task is given goes in on the standard input of its shell, and nothing of the host is shared with it.

pub(super) mod files;
pub(crate) mod script;

use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_config::Task;
use kinhin_core::clock::Clock;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{
    HostOs, InstanceId, InstanceNaming, IsolationMode, IsolationPolicy, JobOrigin, RepoRoute, Runtime, RuntimeError,
    RuntimeId, Secret, ShellResult, Timestamp,
};
use kinhin_runtimes::{InstanceLedger, Lease, Occupant, SlotLimits, firewall_image};
use tokio::task::spawn_blocking;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::host::{COPYING, NO_LIMIT, RETAINED};
use super::store::COMPONENT;
use super::{Attempt, Execution, Executor, LostError, Note, RuntimeProblem, StartError, TaskProblem};

/// How often a task that waits for room looks again.
const LOOK_AGAIN: Duration = Duration::from_secs(5);
/// How long Docker may take to name its containers.
const LISTING: Duration = Duration::from_mins(2);
/// What a run says while it waits for the first build.
const BUILDS_FIREWALL: &str = "Building the firewall for containers. This happens once on this machine and can take a few \
                               minutes.";
/// How many characters of an error are told.
const EXCERPT: usize = 500;
/// How many seconds the record of a dead run is kept when its container is not there: Docker may still pull the image for
/// it, and then start it.
const RECORD_KEPT: f64 = 24.0 * 60.0 * 60.0;

/// The containers for one task, as the config has them now.
#[derive(Clone)]
pub struct DockerPlace {
    /// Makes and removes them. It has to give a `strict` route what a runner gets, and know the names of tasks
    /// ([`InstanceNaming::tasks`]).
    pub runtime: Arc<dyn Runtime>,
    /// The `docker` command.
    pub program: PathBuf,
    /// The image they start from.
    pub image: String,
    /// How long one may take to start.
    pub boot_timeout: Duration,
    /// How many instances of this size fit on the host, those of the fleet included.
    pub total: usize,
}

/// Where the settings for the containers come from.
pub trait DockerSource: Send + Sync {
    /// The containers for `task`. It blocks.
    ///
    /// # Errors
    ///
    /// When there cannot be one, such as when the config cannot be read or nothing fits on the host.
    fn place(&self, task: &Task) -> Result<DockerPlace, StartError>;
}

/// Runs tasks in Docker.
#[derive(Clone)]
pub struct DockerExecutor {
    /// The settings.
    pub source: Arc<dyn DockerSource>,
    /// Finds and removes what dead processes left.
    pub leftovers: Arc<dyn Runtime>,
    /// Runs `docker`.
    pub commands: Arc<dyn CommandRunner>,
    /// Which instances there are, shared with other processes.
    pub ledger: Arc<InstanceLedger>,
    /// Tells the instances of the fleet from other containers.
    pub fleet: InstanceNaming,
    /// The machine.
    pub os: Arc<dyn Os>,
    /// Its system.
    pub system: HostOs,
    /// The time.
    pub clock: Arc<dyn Clock>,
    /// Masks what the containers say.
    pub redactor: Arc<LogRedactor>,
    /// kinhin's own log.
    pub log: Log,
}

/// Starts an image as a `docker` argument, or says that it is none.
///
/// # Errors
///
/// When `docker` would read it as something else.
pub fn image_reference(image: &str) -> Result<&str, StartError> {
    if image.is_empty() || image.starts_with('-') || image.contains(char::is_whitespace) {
        let image = image.to_owned();
        return Err(refused(RuntimeProblem::InvalidImageReference { image }));
    }
    Ok(image)
}

const fn refused(problem: RuntimeProblem) -> StartError {
    StartError::Refused(TaskProblem::Runtime { problem })
}

fn failed(error: &RuntimeError) -> StartError {
    match error {
        RuntimeError::Cancelled => StartError::Cancelled,
        error => StartError::Failed(error.to_string()),
    }
}

impl DockerExecutor {
    /// Runs `script` in a container, with a login shell.
    fn exec(place: &DockerPlace, id: &InstanceId, script: String, timeout: Duration) -> Command {
        Command {
            input: Some(Secret::new(script.into_bytes())),
            timeout,
            ..Command::new(&place.program, ["exec", "-i", id.as_str(), "/bin/bash", "-ls"])
        }
    }

    /// Why a command failed, masked and short.
    fn excerpt(&self, result: &ShellResult) -> String {
        let text = if result.stderr.trim().is_empty() {
            &result.stdout
        } else {
            &result.stderr
        };
        let text = self.redactor.tail(text, EXCERPT);
        format!("exit {}: {}", result.exit_code, text.trim())
    }

    /// The instances that take room now. Docker runs databases and services of the user too, which do not count.
    async fn running(&self, place: &DockerPlace, cancel: &CancellationToken) -> Result<Vec<Occupant>, StartError> {
        let mut list = Command::new(&place.program, ["ps", "--format", "{{.Names}}"]);
        list.timeout = LISTING;
        let result = match self.commands.run(&list, cancel).await {
            Ok(result) if result.exit_code == 0 => result,
            Ok(result) => {
                let text = format!("docker: listing containers failed: {}", self.excerpt(&result));
                return Err(StartError::Failed(text));
            }
            Err(CommandError::Cancelled) => return Err(StartError::Cancelled),
            Err(error) => return Err(StartError::Failed(error.to_string())),
        };
        let tasks = InstanceNaming::tasks();
        let names = result
            .output_lines()
            .filter(|name| tasks.is_ours(name) || self.fleet.is_ours(name));
        let occupant = |name: &str| Occupant {
            name: name.to_owned(),
            is_mac_os: false,
        };
        Ok(names.map(occupant).collect())
    }

    /// Waits until the instance fits, and records it. That comes before there is one: whenever this process dies, the
    /// next one finds it.
    async fn admit(
        &self,
        place: &DockerPlace,
        id: &InstanceId,
        attempt: &Attempt,
        cancel: &CancellationToken,
    ) -> Result<(), StartError> {
        let longest = Duration::from_secs(u64::try_from(attempt.task.timeout).unwrap_or(0));
        let start = self.clock.elapsed();
        let since = self.clock.wall().into();
        loop {
            let listed = self.running(place, cancel).await?;
            let limits = SlotLimits {
                total: place.total,
                is_mac_os: false,
                total_only_with_tasks: false,
            };
            let lease = Lease {
                name: id.to_string(),
                runtime: RuntimeId::Docker,
                is_mac_os: false,
                since,
            };
            let ledger = Arc::clone(&self.ledger);
            let asking = spawn_blocking(move || {
                let admitted = ledger.admit(&lease, limits, &listed, Some(&lease.name));
                admitted.map_err(|error| error.to_string())
            });
            // It fails only when the process ends.
            let asked = asking.await.unwrap_or(Err(String::new()));
            let Some(blockage) = asked.map_err(StartError::Failed)? else {
                attempt.tell(Note::Goes);
                return Ok(());
            };
            let why = blockage.explanation(self.system);
            if self.clock.elapsed().saturating_sub(start) >= longest {
                return Err(StartError::Failed(format!("no free instance slot: {why}")));
            }
            attempt.tell(Note::Waits(why));
            if cancel.run_until_cancelled(sleep(LOOK_AGAIN)).await.is_none() {
                return Err(StartError::Cancelled);
            }
        }
    }

    /// The first container on a machine waits until its firewall is built, which takes minutes. The log of the run would be
    /// empty all that time.
    async fn announce_build(&self, place: &DockerPlace, attempt: &Attempt, cancel: &CancellationToken) {
        let mut look = Command::new(&place.program, ["image", "inspect", &firewall_image()]);
        look.timeout = LISTING;
        // The start of the container tells what is wrong with Docker, if anything is.
        if let Ok(result) = self.commands.run(&look, cancel).await
            && result.exit_code != 0
        {
            attempt.tell(Note::Says(BUILDS_FIREWALL.to_owned()));
        }
    }

    async fn boot(&self, place: &DockerPlace, id: &InstanceId, cancel: &CancellationToken) -> Result<(), StartError> {
        let mut route = RepoRoute::new("", &place.image, true, place.boot_timeout);
        route.isolation = IsolationPolicy::new(IsolationMode::Strict, true, JobOrigin::Trusted);
        let runtime = &place.runtime;
        let started = runtime.provision(id, &route, cancel).await;
        started.map_err(|error| failed(&error))?;
        let ready = runtime.await_ready(id, place.boot_timeout, cancel).await;
        ready.map_err(|error| failed(&error))?;
        let prepare = Self::exec(place, id, script::PREPARE.to_owned(), place.boot_timeout);
        match self.commands.run(&prepare, cancel).await {
            Ok(result) if result.exit_code == 0 => Ok(()),
            Ok(result) => Err(refused(RuntimeProblem::GuestUnreachable {
                image: place.image.clone(),
                detail: self.excerpt(&result),
            })),
            Err(CommandError::Cancelled) => Err(StartError::Cancelled),
            Err(error) => Err(StartError::Failed(error.to_string())),
        }
    }

    /// Removes the container and frees its room. One that cannot be removed keeps its record, for a later sweep.
    async fn remove(&self, runtime: &dyn Runtime, id: &InstanceId) {
        let mut is_gone = false;
        for next in ["retrying", "a later sweep tries again"] {
            let removed = runtime.teardown(id).await;
            is_gone = removed.is_ok();
            let Err(error) = removed else { break };
            self.log
                .warn(COMPONENT, &format!("removing {id} failed, {next}: {error}"));
        }
        self.release(id.to_string(), !is_gone).await;
    }

    async fn release(&self, name: String, keeps_record: bool) {
        let ledger = Arc::clone(&self.ledger);
        let releasing = spawn_blocking(move || {
            if keeps_record {
                ledger.release_keeping_record(&name);
            } else {
                ledger.release(&name);
            }
        });
        // It fails only when the process ends.
        drop(releasing.await);
    }

    /// Removes the container that `lease` of a dead process stands for. Returns whether its record is still of use.
    async fn remove_leftover(&self, lease: &Lease) -> Result<bool, RuntimeError> {
        let existing = self.leftovers.existing_instance_ids().await?;
        let Some(id) = existing.iter().find(|id| id.as_str() == lease.name) else {
            let now: Timestamp = self.clock.wall().into();
            return Ok(now.seconds_since(lease.since) < RECORD_KEPT);
        };
        let text = format!("removing {id}, left behind by a run whose process ended");
        self.log.info(COMPONENT, &text);
        self.leftovers.teardown(id).await?;
        Ok(false)
    }
}

impl DockerExecutor {
    /// Starts the container of `attempt`, for whoever runs more than one command in it. It is there until
    /// [`close`](DockerExecution::close).
    pub(crate) async fn open(
        &self,
        attempt: Attempt,
        cancel: &CancellationToken,
    ) -> Result<DockerExecution, StartError> {
        if !attempt.task.network.is_empty() {
            let runtime = Some("docker".to_owned());
            return Err(refused(RuntimeProblem::NetworkUnsupported { runtime }));
        }
        let (source, task) = (Arc::clone(&self.source), attempt.task.clone());
        let looking = spawn_blocking(move || source.place(&task));
        // It fails only when the process ends.
        let place = looking.await.unwrap_or(Err(StartError::Cancelled))?;
        // What a dead process left takes room.
        self.sweep().await;
        let name = format!("{}{}-{}", InstanceNaming::tasks().prefix(), attempt.run, attempt.number);
        let id = InstanceNaming::tasks().instance_id(&name);
        let id = id.map_err(|error| StartError::NotPossible(error.to_string()))?;
        if let Err(error) = self.admit(&place, &id, &attempt, cancel).await {
            let (ledger, name) = (Arc::clone(&self.ledger), id.to_string());
            // It fails only when the process ends.
            drop(spawn_blocking(move || ledger.withdraw(&name)).await);
            return Err(error);
        }
        self.announce_build(&place, &attempt, cancel).await;
        let booted = self.boot(&place, &id, cancel).await;
        if booted.is_err() {
            self.remove(&*place.runtime, &id).await;
        }
        booted.map(|()| DockerExecution {
            executor: self.clone(),
            place,
            id,
            attempt,
        })
    }
}

#[async_trait]
impl Executor for DockerExecutor {
    async fn start(&self, attempt: Attempt, cancel: &CancellationToken) -> Result<Box<dyn Execution>, StartError> {
        let opened = self.open(attempt, cancel).await;
        opened.map(|execution| -> Box<dyn Execution> { Box::new(execution) })
    }

    async fn sweep(&self) {
        let ledger = Arc::clone(&self.ledger);
        let is_ours =
            |lease: &Lease| lease.runtime == RuntimeId::Docker && InstanceNaming::tasks().is_ours(&lease.name);
        let looking = spawn_blocking(move || ledger.take_over_dead(is_ours).map_err(|error| error.to_string()));
        // It fails only when the process ends.
        let dead = looking.await.unwrap_or(Ok(Vec::new())).unwrap_or_else(|error| {
            let text = format!("looking for leftover task instances failed: {error}");
            self.log.warn(COMPONENT, &text);
            Vec::new()
        });
        for lease in dead {
            let keeps_record = self.remove_leftover(&lease).await.unwrap_or_else(|error| {
                let text = format!("removing leftover {} failed: {error}", lease.name);
                self.log.warn(COMPONENT, &text);
                true
            });
            self.release(lease.name, keeps_record).await;
        }
    }
}

/// One try in its container.
pub(crate) struct DockerExecution {
    executor: DockerExecutor,
    place: DockerPlace,
    id: InstanceId,
    attempt: Attempt,
}

impl DockerExecution {
    /// The name of the container.
    pub(crate) const fn id(&self) -> &InstanceId {
        &self.id
    }

    /// `docker` with these arguments.
    pub(crate) fn docker<A: Into<String>>(&self, arguments: impl IntoIterator<Item = A>) -> Command {
        Command::new(&self.place.program, arguments)
    }

    /// Runs `command`, which [`docker`](Self::docker) began.
    pub(crate) async fn stream(
        &self,
        command: &Command,
        cancel: &CancellationToken,
        on_text: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        self.executor.commands.stream(command, cancel, on_text).await
    }

    /// Why a command failed, masked and short.
    pub(crate) fn excerpt(&self, result: &ShellResult) -> String {
        self.executor.excerpt(result)
    }

    /// Removes the container with all that runs in it. One that cannot be removed is logged, and a later sweep tries again.
    pub(crate) async fn close(&self) {
        self.executor.remove(&*self.place.runtime, &self.id).await;
    }
}

#[async_trait]
impl files::Guest for DockerExecution {
    async fn ask(&self, script: String, limit: usize) -> Result<String, String> {
        let command = Command {
            output_limit: Some(limit),
            ..DockerExecutor::exec(&self.place, &self.id, script, COPYING)
        };
        let result = self.executor.commands.run(&command, &CancellationToken::new()).await;
        let result = result.map_err(|error| error.to_string())?;
        if result.exit_code == 0 {
            return Ok(result.stdout);
        }
        let detail = self.executor.excerpt(&result);
        Err(RuntimeProblem::GuestArtifactReadFailed { detail }.describe())
    }
}

#[async_trait]
impl Execution for DockerExecution {
    /// Cancelling ends only `docker exec`. The processes in the container go with it, in [`destroy`](Self::destroy).
    async fn run(&self, cancel: &CancellationToken, on_text: &mut OnText<'_>) -> Result<i32, LostError> {
        let command = Command {
            retained_output: Some(RETAINED),
            ..DockerExecutor::exec(&self.place, &self.id, script::of(&self.attempt), NO_LIMIT)
        };
        match self.executor.commands.stream(&command, cancel, on_text).await {
            Ok(result) => {
                // The errors of the task are in its output. These are of `docker`.
                if result.exit_code != 0 {
                    on_text(&result.stderr);
                }
                Ok(result.exit_code)
            }
            Err(CommandError::Cancelled) => Err(LostError::Cancelled),
            Err(error) => Err(LostError::Lost(error.to_string())),
        }
    }

    async fn collect(&self, patterns: &[String], destination: &Path) -> Result<Vec<String>, String> {
        let DockerExecutor { os, log, system, .. } = &self.executor;
        files::collect(self, script::WORK, (os, log, *system), patterns, destination).await
    }

    async fn destroy(&self) -> Result<(), String> {
        self.close().await;
        Ok(())
    }
}

#[cfg(test)]
mod tests;
