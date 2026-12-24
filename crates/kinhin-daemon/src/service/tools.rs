//! What runs jobs on this machine, for the setup wizard and the page about the runtimes.

use std::sync::Arc;

use kinhin_config::{Docker, LINUX_IMAGE};
use kinhin_core::host;
use kinhin_domain::{HostFacts, LinuxPlatform};
use kinhin_fleet::{container_labels, docker_labels};
use tokio::task::{JoinError, spawn_blocking};

use super::Service;
use crate::tools::{ContainerSurvey, Survey};
use crate::workshop::usual_container;
use crate::{Answer, Refusal, Workshop};

impl Service {
    pub(super) async fn setup_status(&self) -> Result<Answer, Refusal> {
        Answer::with(&self.workshop.survey().await?.setup())
    }

    pub(super) async fn runtimes_status(&self) -> Result<Answer, Refusal> {
        Answer::with(&self.workshop.survey().await?.runtimes())
    }
}

impl Workshop {
    /// Looks at the tools. A setup has no config that loads yet, so what is missing in it counts as the usual.
    async fn survey(&self) -> Result<Survey, JoinError> {
        let workshop = self.clone();
        let look = spawn_blocking(move || {
            let resources = workshop.outside.resources();
            let host = HostFacts {
                arch: resources.arch,
                memory_gb: resources.memory_gb,
                ..host::facts()
            };
            (host, workshop.outside.programs(), workshop.outline())
        });
        let (host, programs, config) = look.await?;
        let usual = || Docker::new(LINUX_IMAGE.to_owned(), LinuxPlatform::native(host.arch));
        let docker = config.as_ref().and_then(|config| config.docker.clone());
        let docker = docker.unwrap_or_else(usual);
        let container = config.as_ref().and_then(|config| config.container.clone());
        let container = container.unwrap_or_else(usual_container);
        let container_labels = config.as_ref().map(|config| container_labels(config, &container));
        let container_labels = container_labels.unwrap_or_default();
        let examined = self.outside.examine_container(Some(&container)).await;
        let labels = config.map(|config| docker_labels(&config.fleet.labels, &docker));
        let found = Arc::clone(&self.outside).examine_docker(Some(&docker)).await;
        Ok(Survey {
            host,
            programs,
            docker,
            labels: labels.unwrap_or_default(),
            found,
            container: examined.map(|found| ContainerSurvey::new(&container, container_labels, found)),
        })
    }
}
