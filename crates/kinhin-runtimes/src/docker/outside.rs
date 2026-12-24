//! Instances whose runner stays on this machine, in a sandbox of its own, and gets a new container for each step.
//! `DockerRuntime+OutsideRunner.swift` and `OutsideRunnerHost.swift`.
//!
//! The process that looks after the runner makes and deletes those containers. So between two steps Docker knows nothing of
//! the instance, and whether it lives is the answer of that process.

use kinhin_domain::{
    HostOs, InstanceId, InstanceState, RegistrationRequest, RepoRoute, RuntimeError, Secret, ShellResult,
};
use tokio_util::sync::CancellationToken;

use super::{COMMAND_TIMEOUT, DockerRuntime, outside_runner};
use crate::host_mode::{HOST_GUEST_JOBS, step_log};
use crate::outside::{OutsidePlan, OutsideRunning, OutsideSteps};

const UNSERVED: &str = "kinhin runs strict Bitbucket steps in Docker containers only once that has passed a live run \
                        against Bitbucket";
const NOT_LINUX: &str = "strict Bitbucket steps run in Docker containers only on a Linux host: elsewhere every container \
                         shares one VM";
const NO_SCRIPT: &str = "no script can run in it";

impl DockerRuntime {
    /// With runners that stay outside the containers. Without them there are none.
    #[must_use]
    pub fn with_outside(self, outside: OutsideSteps) -> Self {
        Self {
            outside: Some(outside),
            ..self
        }
    }

    /// What looks after `id`, if its runner is outside.
    pub(super) fn outside_of(&self, id: &InstanceId) -> Option<&dyn OutsideRunning> {
        let runners = self.outside.as_ref().map(|outside| &*outside.runners);
        runners.filter(|runners| runners.owns(id))
    }

    /// Checks what a runner outside needs, and writes down what its steps are to run in. No container starts here.
    pub(super) async fn provision_outside(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let unavailable = |reason: &str| outside_runner(id, reason);
        if self.host.os != HostOs::Linux {
            return Err(unavailable(NOT_LINUX));
        }
        let served = self.outside.as_ref().filter(|outside| outside.is_served);
        let outside = served.ok_or_else(|| unavailable(UNSERVED))?;
        self.require_strict_support()?;
        let tool = self.tool()?;
        if let Some(missing) = outside.runners.missing_prerequisite().await {
            return Err(unavailable(&missing));
        }
        // Else the first step would find out, and fail.
        let image = self.image();
        let ask = tool.command(["image", "inspect", "--format", "{{.Id}}", image], COMMAND_TIMEOUT);
        if !tool.run(&ask, cancel).await?.succeeded() {
            let reason = format!("there is no Docker image '{image}': kinhin image prepare --docker");
            return Err(unavailable(&reason));
        }
        let plan = OutsidePlan {
            image: image.to_owned(),
            cpus: self.settings.cpus,
            memory_gb: self.settings.memory_gb,
            disk_gb: outside.disk_gb,
            reserve_disk_gb: outside.reserve_disk_gb,
            boot_timeout: route.boot_timeout,
            docker: tool.program().to_owned(),
            platform: self.settings.platform,
            sandbox: self.settings.sandbox,
        };
        outside.runners.prepare(id, &plan).await
    }

    /// In place of a registration script: the runner, and the credential that only its helper gets, a line each.
    pub(super) fn outside_registration(request: &RegistrationRequest<'_>) -> Result<Secret<String>, RuntimeError> {
        let mut runners = request.runner_tokens.iter();
        match (runners.next(), runners.next()) {
            (Some((name, bundle)), None) => Ok(Secret::new(format!("{name}\n{}\n", bundle.expose()))),
            _ => Err(outside_runner(
                request.instance,
                "it needs the credential of one runner",
            )),
        }
    }

    /// Does what [`outside_registration`](Self::outside_registration) says, or reads what the runner logged about its jobs
    /// for [`HOST_GUEST_JOBS`]. Nothing else runs outside.
    pub(super) async fn exec_outside(
        runners: &dyn OutsideRunning,
        id: &InstanceId,
        script: &Secret<String>,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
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

    /// The helper first, since it would start another container; then the container of its step; then the folder, so that
    /// a removal that fails before is found and repeated.
    pub(super) async fn teardown_outside(
        &self,
        runners: &dyn OutsideRunning,
        id: &InstanceId,
    ) -> Result<(), RuntimeError> {
        runners.stop(id).await;
        self.remove_container(id).await?;
        runners.remove_folder(id).await
    }

    /// The instances with a runner outside.
    pub(super) async fn outside_instances(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        match &self.outside {
            Some(outside) => outside.runners.existing().await,
            None => Ok(Vec::new()),
        }
    }
}

pub(super) async fn outside_state(runners: &dyn OutsideRunning, id: &InstanceId) -> InstanceState {
    if runners.is_running(id).await {
        InstanceState::Running
    } else {
        InstanceState::Stopped
    }
}
