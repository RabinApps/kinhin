//! Instances whose runner stays on this machine, in a sandbox of its own, and gets a new container for each step.
//! `DockerRuntime+OutsideRunner.swift`.

use kinhin_domain::{HostOs, InstanceId, InstanceSize, RepoRoute, RuntimeError, StepEnvironmentKind};
use tokio_util::sync::CancellationToken;

use super::{COMMAND_TIMEOUT, DockerRuntime};
use crate::outside::{Outside, OutsidePlan, OutsideSteps, outside_runner};

const UNSERVED: &str = "kinhin runs strict Bitbucket steps in Docker containers only once that has passed a live run \
                        against Bitbucket";
const NOT_LINUX: &str = "strict Bitbucket steps run in Docker containers only on a Linux host: elsewhere every container \
                         shares one VM";

impl DockerRuntime {
    /// With runners that stay outside the containers. Without them there are none.
    #[must_use]
    pub fn with_outside(self, outside: OutsideSteps) -> Self {
        Self {
            outside: Outside::new(outside),
            ..self
        }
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
        let outside = self.outside.served().ok_or_else(|| unavailable(UNSERVED))?;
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
        let InstanceSize { cpus, memory_gb } = self.settings.size_for(route);
        let plan = OutsidePlan {
            environment: StepEnvironmentKind::Docker,
            image: image.to_owned(),
            cpus,
            memory_gb,
            disk_gb: outside.disk_gb,
            reserve_disk_gb: outside.reserve_disk_gb,
            boot_timeout: route.boot_timeout,
            tool: tool.program().to_owned(),
            tart_home: None,
            platform: Some(self.settings.platform),
            sandbox: self.settings.sandbox,
        };
        outside.runners.prepare(id, &plan).await
    }
}
