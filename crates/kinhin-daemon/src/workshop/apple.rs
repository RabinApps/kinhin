//! Apple's `container` on this machine, for the engine and the doctor. It is only there on a Mac.
//!
//! What the machine is comes as a value, so that the tests on every system see what a Mac does.

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::Arc;

use kinhin_config::{Config, Container, LINUX_IMAGE, Pool};
use kinhin_domain::{HostFacts, HostOs, LinuxPlatform, Runtime, RuntimeHealth};
use kinhin_images::{AppleImages, BakedImages};
use kinhin_runtimes::{AppleContainerRuntime, ApplePool, AppleSettings, ContainerTool};

use super::ThisMachine;
use super::machine::size;
use crate::healing::used_container;
use crate::tasks::usual_docker;
use crate::tools::container_blocked;

/// Apple's `container` on a Mac.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ContainerFindings {
    /// Its command, if it is installed.
    pub program: Option<PathBuf>,
    /// Whether it works.
    pub health: RuntimeHealth,
    /// Why it cannot run on this Mac, if it cannot.
    pub blocked: Option<String>,
    /// Whether it has a Linux kernel, without which nothing starts.
    pub has_kernel: bool,
    /// The images of the runners that are not there, or why nobody knows. `None` when it does not work.
    pub missing_images: Option<Result<Vec<String>, String>>,
}

/// The images of the pools that take jobs, each once, in the order of the config.
pub(crate) fn images(container: &Container) -> Vec<&str> {
    let mut images = Vec::new();
    for pool in container.enabled_pools() {
        if !images.contains(&pool.image.as_str()) {
            images.push(pool.image.as_str());
        }
    }
    images
}

impl ThisMachine {
    pub(super) fn apple(&self, config: Option<&Config>) -> AppleContainerRuntime {
        let root = config.and_then(|config| config.storage.container_app_root.as_ref());
        let settings = AppleSettings {
            app_root: root.map(PathBuf::from),
            ..settings(&of(config))
        };
        AppleContainerRuntime::new(settings, self.naming.clone(), self.host(), self.services())
    }

    /// Runs the containers that `config` describes, or the usual ones, on a machine with `os`. `None` when that is no Mac.
    #[must_use]
    pub fn containers_on(&self, os: HostOs, config: Option<&Config>) -> Option<Arc<dyn Runtime>> {
        (os == HostOs::MacOs)
            .then(|| -> Arc<dyn Runtime> { Arc::new(self.apple_with_outside(self.apple(config), config)) })
    }

    /// The command line tools that have containers and are installed, on a machine with `os`.
    #[must_use]
    pub fn container_tools_on(&self, os: HostOs) -> Vec<ContainerTool> {
        let docker = self.docker_runtime(&usual_docker()).tool();
        let apple = (os == HostOs::MacOs).then(|| self.apple(None).tool());
        // The only error is that it is not installed.
        let docker = docker.ok().map(ContainerTool::docker);
        let apple = apple.and_then(Result::ok).map(ContainerTool::apple);
        docker.into_iter().chain(apple).collect()
    }

    /// The images of those containers, on a machine that `self.facts` describes. `None` when that is no Mac.
    pub(super) fn container_images(&self, config: Option<&Config>, baked: BakedImages) -> Option<AppleImages> {
        (self.facts.os == HostOs::MacOs).then(|| {
            let runtime = Arc::new(self.apple(config));
            // The folder of `Paths::state`.
            let state = self.support.join("state");
            AppleImages::new(runtime, self.services(), self.workbench(baked), state)
        })
    }

    /// Looks at those of `config` that are `wanted`, on a machine with `facts`. `None` when that is no Mac, or there are none.
    pub async fn container_findings(
        &self,
        facts: &HostFacts,
        config: Option<&Config>,
        wanted: WantedContainers,
    ) -> Option<ContainerFindings> {
        let is_unused = wanted == WantedContainers::Used && config.and_then(used_container).is_none();
        if facts.os != HostOs::MacOs || is_unused {
            return None;
        }
        let runtime = self.apple(config);
        let health = runtime.health().await;
        let missing_images = if health.is_ready() {
            let container = of(config);
            let missing = runtime.missing_images(&images(&container)).await;
            let missing = missing.map(|images| images.into_iter().map(str::to_owned).collect());
            Some(missing.map_err(|error| error.to_string()))
        } else {
            None
        };
        Some(ContainerFindings {
            program: runtime.binary(),
            health,
            blocked: container_blocked(facts),
            has_kernel: runtime.has_kernel(),
            missing_images,
        })
    }
}

/// Which containers somebody asks about.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum WantedContainers {
    /// Those that take jobs.
    Used,
    /// Those of `container:`, whether they take jobs or not, and without that section the usual ones.
    Any,
}

/// What `container:` is when the config does not say it. The runtime then finds what an earlier config left.
pub(crate) fn usual() -> Container {
    Container::new(LINUX_IMAGE.to_owned(), LinuxPlatform::Arm64)
}

/// `container:` of `config`, or the usual one.
pub(crate) fn of(config: Option<&Config>) -> Container {
    let section = config.and_then(|config| config.container.clone());
    section.unwrap_or_else(usual)
}

fn settings(container: &Container) -> AppleSettings {
    let named = container
        .named_pools
        .iter()
        .filter_map(|named| named.name.clone().zip(Some(pool(named))));
    AppleSettings {
        named_pools: named.collect::<BTreeMap<_, _>>(),
        ..AppleSettings::new(pool(container.default_pool()))
    }
}

fn pool(pool: &Pool) -> ApplePool {
    ApplePool {
        cpus: size(pool.cpus),
        memory_gb: size(pool.memory_gb),
        docker: pool.docker.is_some(),
        flags: pool.flags.clone(),
        ..ApplePool::new(&pool.image, pool.platform)
    }
}
