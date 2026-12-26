//! Runners that stay outside their containers, on this machine, with a credential that is good for more than one job. Each
//! of their steps gets a container of its own. `OutsideRunning.swift`.
//!
//! `kinhin-outside` looks after them. It uses this crate for the containers of the steps, so this crate only knows it by
//! this trait.

use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_bootstrap::BITBUCKET_STEP_FINISHED;
use kinhin_domain::{DockerPlatform, InstanceId, RuntimeError, Secret};
use tokio_util::sync::CancellationToken;

use crate::ContainerSandbox;

/// Whether `line` of the log of Atlassian's runner says that a step is over. What a step prints has the name of its log
/// after the time, but a step can print a line of its own that looks like this one. It ends only itself with that.
#[must_use]
pub fn ends_step(line: &str) -> bool {
    let message = line.strip_prefix('[').and_then(|line| line.split_once(']'));
    message.is_some_and(|(_, message)| {
        let message = message.strip_prefix(' ');
        message.is_some_and(|message| message.starts_with(BITBUCKET_STEP_FINISHED))
    })
}

/// What the steps of an instance run in. No secret.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct OutsidePlan {
    /// The image of every step.
    pub image: String,
    /// The CPUs of a step.
    pub cpus: u32,
    /// The memory of a step, in GB.
    pub memory_gb: u32,
    /// `docker.disk_gb`: what a step may write to its folders on this machine; `None` for the default.
    pub disk_gb: Option<u32>,
    /// `reserve.disk_gb`: what has to stay free on this machine.
    pub reserve_disk_gb: u32,
    /// How long a step's container may take to start.
    pub boot_timeout: Duration,
    /// The `docker` command.
    pub docker: PathBuf,
    /// The system and architecture of the containers.
    pub platform: DockerPlatform,
    /// `docker.runtime_sandbox`: the kernel that the steps run on.
    pub sandbox: Option<ContainerSandbox>,
}

/// The runners outside their guests, and the process that looks after each. Whether an instance is one is read from its
/// folder on the disk, so that outlives a restart of the daemon and the loss of its records.
#[async_trait]
pub trait OutsideRunning: Send + Sync {
    /// What this machine lacks to start one, with the command that helps; `None` when all is there.
    async fn missing_prerequisite(&self) -> Option<String>;

    /// Makes the folder of `id`, for steps that `plan` describes. Safe to repeat.
    async fn prepare(&self, id: &InstanceId, plan: &OutsidePlan) -> Result<(), RuntimeError>;

    /// Starts the runner called `name` with its credential `bundle`, and returns once it is up. Nothing of it runs after a
    /// failure or once `cancel` was cancelled.
    async fn start(
        &self,
        id: &InstanceId,
        name: &str,
        bundle: &Secret<String>,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError>;

    /// Whether the runner of `id` runs.
    async fn is_running(&self, id: &InstanceId) -> bool;

    /// Ends all processes of `id`. The container of its step and its folder stay.
    async fn stop(&self, id: &InstanceId);

    /// The instances that there are. Fails when that cannot be told: nobody may take a running one for gone.
    async fn existing(&self) -> Result<Vec<InstanceId>, RuntimeError>;

    /// Whether `id` is one of these: one short look at the disk.
    fn owns(&self, id: &InstanceId) -> bool;

    /// The log of the runner called `name`, oldest line first; `None` when it has none yet. Its times are in UTC.
    async fn log(&self, id: &InstanceId, name: &str) -> Result<Option<Vec<u8>>, RuntimeError>;

    /// Deletes the folder of `id`, with its disk.
    async fn remove_folder(&self, id: &InstanceId) -> Result<(), RuntimeError>;
}

/// The runners outside the containers of a [`DockerRuntime`](crate::DockerRuntime).
#[derive(Clone)]
pub struct OutsideSteps {
    /// Looks after them.
    pub runners: Arc<dyn OutsideRunning>,
    /// Whether `isolation: strict` may start one. Those that are there are looked after in any case.
    pub is_served: bool,
    /// `docker.disk_gb`.
    pub disk_gb: Option<u32>,
    /// `reserve.disk_gb`.
    pub reserve_disk_gb: u32,
}
