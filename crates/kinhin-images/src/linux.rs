//! What goes into an image for containers. For Linux it is the same whether Docker or Apple's `container` makes it. Ported
//! from `LinuxImageBaker.swift`.

use std::collections::BTreeSet;

use kinhin_bootstrap::container::{image_docker_script, image_prerequisites_script};
use kinhin_bootstrap::toolchains::{ToolchainsInstall, helper_install_script};
use kinhin_core::log::Log;
use kinhin_domain::{ForgeId, ToolchainsConfig};

use crate::agents::{Guest, has_agent, install_scripts};
use crate::script::ProvisionScript;
use crate::{DockerBake, ImageError, Workbench, windows};

/// What the error of a step that installs toolchains begins with.
pub(crate) const TOOLCHAINS_FAILED: &str = "managed toolchain install failed: ";
/// The same for the user's script.
pub(crate) const PROVISION_FAILED: &str = "user provision script failed: ";

/// Who asks for the scripts.
pub(crate) struct Maker<'a> {
    /// Its component in the log.
    pub(crate) component: &'static str,
    /// Whether the jobs get a Docker of their own in the container.
    pub(crate) with_docker: bool,
    pub(crate) log: &'a Log,
}

/// The steps of a bake, in turn.
pub(crate) struct Scripts {
    /// What every image gets.
    pub(crate) install: String,
    pub(crate) toolchains: Option<ToolchainsInstall>,
    pub(crate) provision: Option<ProvisionScript>,
}

impl Scripts {
    /// Only `toolchains`, for an image that has the rest.
    pub(crate) fn only(toolchains: &ToolchainsConfig) -> Self {
        Self {
            install: String::new(),
            toolchains: Some(ToolchainsInstall::new(toolchains)),
            provision: None,
        }
    }

    /// The scripts for `order`, with the runner agents of `forges`. A wrong path comes up here, and not after half an hour.
    pub(crate) async fn gather(
        order: &DockerBake,
        maker: Maker<'_>,
        forges: &BTreeSet<ForgeId>,
        bench: &Workbench,
    ) -> Result<Self, ImageError> {
        let Maker {
            component,
            with_docker,
            log,
        } = maker;
        if !has_agent(forges) {
            return Err(ImageError::NoCredentials);
        }
        let provision = bench.script(order.provision_script.clone()).await?;
        let Some(platform) = order.platform.linux() else {
            let install = windows::install_script(order, component, forges, bench, log).await?;
            return Ok(Self {
                install,
                toolchains: None,
                provision,
            });
        };
        let guest = Guest::Container(platform);
        let agents = install_scripts(forges, guest, component, &bench.feeds, log).await;
        let mut install = vec![image_prerequisites_script()];
        install.extend(with_docker.then(image_docker_script));
        install.extend(agents);
        install.push(helper_install_script());
        Ok(Self {
            install: install.join("\n\n"),
            toolchains: order.toolchains.as_ref().map(ToolchainsInstall::new),
            provision,
        })
    }
}

/// What the log says before toolchains are installed.
pub(crate) fn toolchains_notice(install: &ToolchainsInstall) -> String {
    let skipped = install.skipped.len();
    format!("installing managed toolchains ({skipped} macOS-only entries skipped)")
}
