//! Instances whose runner stays on this Mac, in a sandbox of its own, and gets a new container for each step.
//! `AppleContainerRuntime+OutsideRunner.swift`, and the part of `AppleContainerStepEnvironment.swift` that is about
//! containers; `kinhin-outside` does the rest.

use kinhin_domain::{InstanceId, InstanceSize, RepoRoute, RuntimeError, StepEnvironmentKind};
use tokio_util::sync::CancellationToken;

use super::{AppleContainerRuntime, strict_refusal};
use crate::Error;
use crate::outside::{Outside, OutsidePlan, OutsideSteps, outside_runner, step_route};

const UNSERVED: &str = "kinhin runs strict Bitbucket steps in Apple containers only once that has passed a live run \
                        against Bitbucket";

impl AppleContainerRuntime {
    /// With runners that stay outside the containers. Without them there are none.
    #[must_use]
    pub fn with_outside(self, outside: OutsideSteps) -> Self {
        Self {
            outside: Outside::new(outside),
            ..self
        }
    }

    /// The image of the default pool.
    #[must_use]
    pub fn image(&self) -> &str {
        &self.settings.default_pool.image
    }

    /// Checks what a runner outside needs, and writes down what its steps are to run in. No container starts here.
    pub(super) async fn provision_outside(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let unavailable = |reason: &str| outside_runner(id, reason);
        let outside = self.outside.served().ok_or_else(|| unavailable(UNSERVED))?;
        let pool = self.pool(route)?;
        // A step gets neither a Docker nor the flags of the pool, which would widen it.
        if let Some(reason) = strict_refusal(pool.docker, &pool.flags) {
            return Err(Error::StrictRefused(reason).into());
        }
        let tool = self.tool()?;
        self.require_root()?;
        if let Some(problem) = self.wrong_root(&tool, cancel).await {
            return Err(Error::Storage(problem).into());
        }
        if let Some(missing) = outside.runners.missing_prerequisite().await {
            return Err(unavailable(&missing));
        }
        // Else the first step would find out, and fail.
        if !self.missing_images(&[&pool.image]).await?.is_empty() {
            let reason = format!("there is no container image '{}': kinhin image prepare", pool.image);
            return Err(unavailable(&reason));
        }
        let InstanceSize { cpus, memory_gb } = route.size_or(pool.cpus, pool.memory_gb);
        let plan = OutsidePlan {
            environment: StepEnvironmentKind::AppleContainer,
            image: pool.image.clone(),
            cpus,
            memory_gb,
            disk_gb: outside.disk_gb,
            reserve_disk_gb: outside.reserve_disk_gb,
            boot_timeout: route.boot_timeout,
            tool: tool.program().to_owned(),
            tart_home: None,
            platform: Some(pool.platform.into()),
            sandbox: None,
        };
        outside.runners.prepare(id, &plan).await
    }

    /// Starts a new container of the default pool under the name of `id`, with exactly the limits, the firewall and the
    /// network of its own that a `strict` runner has, and with `volumes`, each what follows `--volume`. One that is there
    /// already is an error: nothing of a step may be left for the next.
    ///
    /// # Errors
    /// There is no such container then, also when its firewall does not hold.
    pub async fn provision_step(
        &self,
        id: &InstanceId,
        volumes: &[String],
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let pool = &self.settings.default_pool;
        if let Some(reason) = strict_refusal(pool.docker, &pool.flags) {
            return Err(Error::StrictRefused(reason).into());
        }
        let tool = self.tool()?;
        self.run_new(&tool, pool, id, &step_route(""), volumes, cancel).await?;
        self.check_firewall(&tool, id, cancel).await
    }
}
