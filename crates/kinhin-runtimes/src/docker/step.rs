//! The container of one step, for a runner that stays outside it with its credential. The part of
//! `DockerStepEnvironment.swift` that is about containers; `kinhin-outside` does the rest.

use std::time::Duration;

use kinhin_domain::{InstanceId, IsolationMode, IsolationPolicy, JobOrigin, RepoRoute, RuntimeError};
use tokio_util::sync::CancellationToken;

use super::provision::run_arguments;
use super::{COMMAND_TIMEOUT, DockerRuntime};

impl DockerRuntime {
    /// The image that containers start from.
    #[must_use]
    pub fn image(&self) -> &str {
        &self.settings.image
    }

    /// Starts a new container under the name of `id` with exactly the limits and the firewall of a `strict` runner, and
    /// with `mounts`, each what follows `--mount`. One that is there already is an error: nothing of a step may be left
    /// for the next. It is refused where a strict runner is.
    ///
    /// # Errors
    /// There is no such container then, also when its firewall does not hold.
    pub async fn provision_step(
        &self,
        id: &InstanceId,
        mounts: &[String],
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.require_strict_support()?;
        let tool = self.tool()?;
        let route = RepoRoute {
            isolation: IsolationPolicy::new(IsolationMode::Strict, true, JobOrigin::Trusted),
            ..RepoRoute::new("", "", true, Duration::ZERO)
        };
        let run = run_arguments(&self.settings, id, &route, mounts);
        let result = tool.run(&tool.command(run, COMMAND_TIMEOUT), cancel).await?;
        tool.require(
            result,
            format!("docker: starting a step's container from {}", self.image()),
        )?;
        self.enforce_firewall(&tool, id, cancel).await
    }
}
