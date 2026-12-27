//! Runners that stay outside their guests, on this machine, with a credential that is good for more than one job. Each of
//! their steps gets a guest of its own: a container or a VM. `OutsideRunning.swift` and `OutsideRunnerHost.swift`.
//!
//! `kinhin-outside` looks after them. It uses this crate for the guests of the steps, so this crate only knows it by the
//! trait [`OutsideRunning`]. The process that looks after a runner makes and deletes its guests. So between two steps the
//! tool of a runtime knows nothing of the instance, and whether it lives is the answer of that process.

use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_bootstrap::BITBUCKET_STEP_FINISHED;
use kinhin_domain::{
    DockerPlatform, InstanceId, InstanceState, IsolationMode, IsolationPolicy, JobOrigin, RegistrationRequest,
    RepoRoute, RuntimeError, Secret, ShellResult, StepEnvironmentKind,
};
use tokio_util::sync::CancellationToken;

use crate::host_mode::{HOST_GUEST_JOBS, step_log};
use crate::{ContainerSandbox, Error};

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
    /// What each step runs in.
    pub environment: StepEnvironmentKind,
    /// The image of every step.
    pub image: String,
    /// The CPUs of a step.
    pub cpus: u32,
    /// The memory of a step, in GB.
    pub memory_gb: u32,
    /// What a step may write to its folders on this machine, and the least size of the disk of its VM, in GB; `None` for
    /// the default.
    pub disk_gb: Option<u32>,
    /// `reserve.disk_gb`: what has to stay free on this machine.
    pub reserve_disk_gb: u32,
    /// How long a step's guest may take to start.
    pub boot_timeout: Duration,
    /// The command that makes the guests: `tart`, `container` or `docker`.
    pub tool: PathBuf,
    /// Where Tart keeps its VMs, when that is not the usual place (`tart_home`).
    pub tart_home: Option<PathBuf>,
    /// The system and architecture of the containers; `None` for VMs, which have those of their image.
    pub platform: Option<DockerPlatform>,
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

    /// Ends all processes of `id`. The guest of its step and its folder stay.
    async fn stop(&self, id: &InstanceId);

    /// The instances that there are, whose steps run in guests of this kind. Fails when that cannot be told: nobody may take a running one for gone.
    async fn existing(&self) -> Result<Vec<InstanceId>, RuntimeError>;

    /// Whether `id` is one of these: one short look at the disk.
    fn owns(&self, id: &InstanceId) -> bool;

    /// The log of the runner called `name`, oldest line first; `None` when it has none yet. Its times are in UTC.
    async fn log(&self, id: &InstanceId, name: &str) -> Result<Option<Vec<u8>>, RuntimeError>;

    /// Deletes the folder of `id`, with its disk.
    async fn remove_folder(&self, id: &InstanceId) -> Result<(), RuntimeError>;
}

/// The runners outside the guests of a runtime.
#[derive(Clone)]
pub struct OutsideSteps {
    /// Looks after them.
    pub runners: Arc<dyn OutsideRunning>,
    /// Whether `isolation: strict` may start one. Those that are there are looked after in any case.
    pub is_served: bool,
    /// What a step may write to its folders on this machine, in GB; `None` for the default.
    pub disk_gb: Option<u32>,
    /// `reserve.disk_gb`.
    pub reserve_disk_gb: u32,
}

const NO_SCRIPT: &str = "no script can run in it";

/// Why the instance `id`, which keeps its runner outside, does not start.
pub(crate) fn outside_runner(id: &InstanceId, reason: &str) -> RuntimeError {
    let (instance, reason) = (id.clone(), reason.to_owned());
    Error::OutsideRunner { instance, reason }.into()
}

/// The route of a step's guest: exactly the limits and the firewall of a `strict` runner.
pub(crate) fn step_route(image: &str) -> RepoRoute {
    RepoRoute {
        isolation: IsolationPolicy::new(IsolationMode::Strict, true, JobOrigin::Trusted),
        ..RepoRoute::new("", image, true, Duration::ZERO)
    }
}

/// In place of a registration script: the runner, and the credential that only its helper gets, a line each.
pub(crate) fn outside_registration(request: &RegistrationRequest<'_>) -> Result<Secret<String>, RuntimeError> {
    let mut runners = request.runner_tokens.iter();
    match (runners.next(), runners.next()) {
        (Some((name, bundle)), None) => Ok(Secret::new(format!("{name}\n{}\n", bundle.expose()))),
        _ => Err(outside_runner(
            request.instance,
            "it needs the credential of one runner",
        )),
    }
}

/// The runners outside of one runtime, if it has any.
pub(crate) struct Outside(Option<OutsideSteps>);

impl Outside {
    pub(crate) const fn none() -> Self {
        Self(None)
    }

    pub(crate) const fn new(steps: OutsideSteps) -> Self {
        Self(Some(steps))
    }

    /// What looks after `id`, if its runner is outside.
    pub(crate) fn of(&self, id: &InstanceId) -> Option<OutsideInstance<'_>> {
        let runners = self.0.as_ref().map(|outside| &*outside.runners);
        let runners = runners.filter(|runners| runners.owns(id))?;
        let id = id.clone();
        Some(OutsideInstance { runners, id })
    }

    /// The runners, where `isolation: strict` may start one.
    pub(crate) fn served(&self) -> Option<&OutsideSteps> {
        self.0.as_ref().filter(|outside| outside.is_served)
    }

    /// The instances with a runner outside.
    pub(crate) async fn instances(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        match &self.0 {
            Some(outside) => outside.runners.existing().await,
            None => Ok(Vec::new()),
        }
    }

    /// `guests`, and the instances with a runner outside. Those have a guest only while a step runs.
    pub(crate) async fn and(&self, guests: Vec<InstanceId>) -> Result<Vec<InstanceId>, RuntimeError> {
        let outside = self.instances().await?;
        let others = guests.into_iter().filter(|id| !outside.contains(id));
        Ok(others.chain(outside.iter().cloned()).collect())
    }
}

/// One instance whose runner is outside.
pub(crate) struct OutsideInstance<'a> {
    runners: &'a dyn OutsideRunning,
    id: InstanceId,
}

impl OutsideInstance<'_> {
    /// Does what [`outside_registration`] says, or reads what the runner logged about its jobs for [`HOST_GUEST_JOBS`].
    /// Nothing else runs outside.
    pub(crate) async fn exec(
        &self,
        script: &Secret<String>,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let Self { runners, id } = self;
        if script.expose() == HOST_GUEST_JOBS {
            // An instance has one runner, with its name.
            let log = runners.log(id, id.as_str()).await?;
            let stdout = step_log(log.as_deref());
            return Ok(ShellResult {
                stdout,
                ..ShellResult::default()
            });
        }
        let lines: Vec<_> = script.expose().lines().collect();
        let [name, bundle] = lines.as_slice() else {
            return Err(outside_runner(id, NO_SCRIPT));
        };
        // A repeated registration made a new runner: the old helper holds a credential that is gone.
        if runners.is_running(id).await {
            runners.stop(id).await;
        }
        let bundle = Secret::new((*bundle).to_owned());
        runners.start(id, name, &bundle, cancel).await?;
        Ok(ShellResult::default())
    }

    pub(crate) async fn state(&self) -> InstanceState {
        if self.runners.is_running(&self.id).await {
            InstanceState::Running
        } else {
            InstanceState::Stopped
        }
    }

    /// The helper first, since it would start another guest; then the guest of its step, with `remove_guest`; then the
    /// folder, so that a removal that fails before is found and repeated.
    pub(crate) async fn teardown(
        &self,
        remove_guest: impl Future<Output = Result<(), RuntimeError>> + Send,
    ) -> Result<(), RuntimeError> {
        self.runners.stop(&self.id).await;
        remove_guest.await?;
        self.runners.remove_folder(&self.id).await
    }
}
