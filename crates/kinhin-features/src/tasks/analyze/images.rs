//! What the config says about the images that a task can run in. `TaskImageFacts.swift`.

use std::collections::BTreeSet;

use kinhin_config::{Config, TaskRuntime};
use kinhin_domain::{HostOs, ToolchainsConfig};

/// What a task can run in here.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Images {
    /// The VM of a Mac, and the Docker container of every other host.
    main: Place,
    /// The Apple container, if the config has one.
    container: Option<Place>,
}

/// One of them.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Place {
    pub(super) runtime: TaskRuntime,
    /// `image` for a task, or `None` for the usual one.
    pub(super) image: Option<String>,
    /// The tools that it has, without their versions. `None` when nobody knows.
    pub(super) baked: Option<BTreeSet<String>>,
}

impl Images {
    /// The images of `config`, or without a config those that a host with `host` has anyway.
    #[must_use]
    pub fn new(config: Option<&Config>, host: HostOs) -> Self {
        match host {
            HostOs::MacOs => Self {
                main: Place {
                    runtime: TaskRuntime::Tart,
                    image: None,
                    baked: config.map(|config| baked(config.image.toolchains.as_ref())),
                },
                container: config.and_then(apple_container),
            },
            HostOs::Linux | HostOs::Windows => {
                let docker = config.and_then(|config| config.docker.as_ref());
                Self {
                    main: Place {
                        runtime: TaskRuntime::Docker,
                        image: docker.map(|docker| docker.image.clone()),
                        baked: config.map(|_| baked(docker.and_then(|docker| docker.toolchains.as_ref()))),
                    },
                    container: None,
                }
            }
        }
    }

    /// Where a task goes. What needs Xcode, and what has no isolation, cannot go into a container of a Mac.
    pub(super) fn place(&self, needs_xcode: bool, is_isolated: bool) -> &Place {
        let container = self.container.as_ref().filter(|_| is_isolated && !needs_xcode);
        container.unwrap_or(&self.main)
    }
}

fn apple_container(config: &Config) -> Option<Place> {
    let container = config
        .container
        .as_ref()
        .filter(|container| container.section.enabled)?;
    let pool = container.default_pool();
    Some(Place {
        runtime: TaskRuntime::Container,
        image: Some(pool.image.clone()),
        baked: Some(baked(pool.toolchains.as_ref())),
    })
}

fn baked(toolchains: Option<&ToolchainsConfig>) -> BTreeSet<String> {
    let specs = toolchains.and_then(|toolchains| toolchains.specs.as_deref());
    specs
        .unwrap_or_default()
        .iter()
        .map(|spec| root(spec).to_owned())
        .collect()
}

/// The tool of a spec, such as `node` of `node@22`.
pub(super) fn root(spec: &str) -> &str {
    spec.split('@').next().unwrap_or(spec)
}
