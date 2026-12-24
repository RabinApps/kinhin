//! The outside runners of this machine, as the runtimes know them. `LiveOutsideRunners.swift`.

use std::fs;
use std::io;
use std::path::PathBuf;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_domain::{InstanceId, RuntimeError, Secret, StepEnvironmentKind};
use kinhin_runtimes::{ContainerSandbox, OutsidePlan, OutsideRunning};
use tokio_util::sync::CancellationToken;

use super::confine;
use super::control::OutsideRunners;
use super::host::blocking;
use crate::Error;
use crate::prerequisite::{Find, Machine, missing};
use crate::program::JAVA;
use crate::spec::Spec;

/// Where FUSE has its settings.
const FUSE_SETTINGS: &str = "/etc/fuse.conf";

/// The outside runners with what an instance needs of this machine.
pub struct InstalledRunners {
    /// Looks after the instances.
    pub runners: OutsideRunners,
    /// Finds the programs of this machine.
    pub find: Arc<Find>,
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

impl InstalledRunners {
    fn spec(&self, id: &InstanceId, plan: &OutsidePlan) -> Spec {
        Spec {
            id: id.as_str().to_owned(),
            image: plan.image.clone(),
            cpu: plan.cpus,
            memory_mb: plan.memory_gb.saturating_mul(1024),
            disk_gb: plan.disk_gb,
            reserve_disk_gb: Some(plan.reserve_disk_gb),
            boot_timeout: u32::try_from(plan.boot_timeout.as_secs()).unwrap_or(u32::MAX),
            program: self.program.to_string_lossy().into_owned(),
            environment: Some(StepEnvironmentKind::Docker),
            container_path: Some(plan.docker.to_string_lossy().into_owned()),
            platform: Some(plan.platform.as_str().to_owned()),
            container_runtime: plan.sandbox.map(ContainerSandbox::runtime_name).map(str::to_owned),
        }
    }
}

#[async_trait]
impl OutsideRunning for InstalledRunners {
    async fn missing_prerequisite(&self) -> Option<String> {
        let (find, java) = (Arc::clone(&self.find), self.program.join(JAVA));
        let look = move || {
            missing(&Machine {
                find: &*find,
                fuse_settings: fs::read_to_string(FUSE_SETTINGS).ok(),
                has_landlock: confine::is_available(),
                has_runner: java.is_file(),
            })
        };
        // It has no error of its own. If the look broke down, the start says what is wrong.
        blocking(move || Ok(look())).await.unwrap_or_default()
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
        let runners = self.runners.clone();
        let found = blocking(move || runners.existing().map_err(Error::from));
        found.await.map_err(told)
    }

    fn owns(&self, id: &InstanceId) -> bool {
        self.runners.owns(id)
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
