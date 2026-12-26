//! What goes into an image for Windows containers.

use std::collections::BTreeSet;

use kinhin_bootstrap::windows_image::tools_script;
use kinhin_core::log::Log;
use kinhin_domain::ForgeId;

use crate::agents::{Guest, install_scripts};
use crate::{DockerBake, ImageError, Workbench};

/// The script for Windows PowerShell that installs what every image gets, with the runner agents of `forges`.
pub(crate) async fn install_script(
    order: &DockerBake,
    component: &str,
    forges: &BTreeSet<ForgeId>,
    bench: &Workbench,
    log: &Log,
) -> Result<String, ImageError> {
    if order.toolchains.is_some() {
        return Err(ImageError::Windows(order.target.clone()));
    }
    let agents = install_scripts(forges, Guest::WindowsContainer, component, &bench.feeds, log).await;
    Ok([vec![tools_script()], agents].concat().join("\n\n"))
}
