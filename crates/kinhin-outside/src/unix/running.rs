//! The outside runners of this machine, as the runtimes know them. `LiveOutsideRunners.swift`.

use std::io;
use std::path::PathBuf;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_domain::{InstanceId, RuntimeError, Secret, StepEnvironmentKind};
use kinhin_runtimes::{ContainerSandbox, OutsidePlan, OutsideRunning};
use tokio_util::sync::CancellationToken;

use super::control::OutsideRunners;
use super::host::blocking;
use crate::Error;
use crate::spec::Spec;

/// Looks what this machine misses, with the command that helps. Blocks.
pub type Lacks = dyn Fn() -> Option<String> + Send + Sync;

/// The outside runners whose steps run in guests of one kind, with what an instance needs of this machine.
pub struct InstalledRunners {
    /// Looks after the instances, also those of other kinds.
    pub runners: OutsideRunners,
    /// What the steps run in.
    pub kind: StepEnvironmentKind,
    /// What is missing for those.
    pub lacks: Arc<Lacks>,
    /// Where the Bitbucket runner and its JDK are installed.
    pub program: PathBuf,
}

/// `error` as the fleet knows it: one that was asked for is no failure.
fn told(error: Error) -> RuntimeError {
    match error {
        Error::Cancelled => RuntimeError::Cancelled,
        other => other.into(),
    }
}

/// Whether `id` is one of `runners` whose steps run in `kind`. One whose spec cannot be read is one of the kind that this
/// system has always had, so that somebody removes it.
fn is_of_kind(runners: &OutsideRunners, kind: StepEnvironmentKind, id: &InstanceId) -> bool {
    const USUAL: StepEnvironmentKind = if cfg!(target_os = "linux") {
        StepEnvironmentKind::Docker
    } else {
        StepEnvironmentKind::TartVm
    };
    runners.spec(id).map_or(USUAL, |spec| spec.environment()) == kind
}

impl InstalledRunners {
    fn spec(&self, id: &InstanceId, plan: &OutsidePlan) -> Spec {
        let tool = Some(plan.tool.to_string_lossy().into_owned());
        let is_tart = plan.environment == StepEnvironmentKind::TartVm;
        Spec {
            id: id.as_str().to_owned(),
            image: plan.image.clone(),
            cpu: plan.cpus,
            memory_mb: plan.memory_gb.saturating_mul(1024),
            disk_gb: plan.disk_gb,
            reserve_disk_gb: Some(plan.reserve_disk_gb),
            boot_timeout: u32::try_from(plan.boot_timeout.as_secs()).unwrap_or(u32::MAX),
            program: self.program.to_string_lossy().into_owned(),
            environment: Some(plan.environment),
            tart_path: tool.clone().filter(|_| is_tart),
            tart_home: plan.tart_home.as_ref().map(|home| home.to_string_lossy().into_owned()),
            container_path: tool.filter(|_| !is_tart),
            platform: plan.platform.map(|platform| platform.as_str().to_owned()),
            container_runtime: plan.sandbox.map(ContainerSandbox::runtime_name).map(str::to_owned),
        }
    }
}

#[async_trait]
impl OutsideRunning for InstalledRunners {
    async fn missing_prerequisite(&self) -> Option<String> {
        let lacks = Arc::clone(&self.lacks);
        // It has no error of its own. If the look broke down, the start says what is wrong.
        let missing = blocking(move || Ok(lacks())).await.unwrap_or_default();
        match missing {
            None => self.runners.reaper.missing().await,
            missing => missing,
        }
    }

    async fn prepare(&self, id: &InstanceId, plan: &OutsidePlan) -> Result<(), RuntimeError> {
        let (runners, id, spec) = (self.runners.clone(), id.clone(), self.spec(id, plan));
        blocking(move || runners.prepare(&id, &spec)).await.map_err(told)
    }

    async fn start(
        &self,
        id: &InstanceId,
        name: &str,
        bundle: &Secret<String>,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.runners.start(id, name, bundle, cancel).await.map_err(told)
    }

    async fn is_running(&self, id: &InstanceId) -> bool {
        let (runners, id) = (self.runners.clone(), id.clone());
        blocking(move || Ok(runners.is_running(&id))).await.unwrap_or_default()
    }

    async fn stop(&self, id: &InstanceId) {
        self.runners.stop(id).await;
    }

    async fn existing(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        let (runners, kind) = (self.runners.clone(), self.kind);
        let found = blocking(move || {
            let mut found = runners.existing()?;
            found.retain(|id| is_of_kind(&runners, kind, id));
            Ok(found)
        });
        found.await.map_err(told)
    }

    fn owns(&self, id: &InstanceId) -> bool {
        self.runners.owns(id) && is_of_kind(&self.runners, self.kind, id)
    }

    async fn log(&self, id: &InstanceId, name: &str) -> Result<Option<Vec<u8>>, RuntimeError> {
        let (runners, id, name) = (self.runners.clone(), id.clone(), name.to_owned());
        let read = move || runners.runner_log(&id, &name).map_err(|error: io::Error| error.into());
        blocking(read).await.map_err(told)
    }

    async fn remove_folder(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        self.runners.remove_folder(id).await.map_err(told)
    }
}
