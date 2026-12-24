//! The labels of each pool. `RuntimePool.labelsFor` in `RuntimeRouting.swift`.

use kinhin_config::{Docker, ToolchainPlatform, tool_labels};
use kinhin_domain::LinuxPlatform;

/// The label that names the Docker pool, for a workflow that wants a container.
pub(super) const DOCKER: &str = "kinhin-docker";
/// The one of the runners on the machine itself, as `kinhin_bootstrap::HOST_MARKER`, which adds it too.
pub(super) const HOST: &str = "kinhin-host";

/// The labels of the runners on the machine itself.
pub(super) fn of_host(fleet: &[String]) -> Vec<String> {
    marked(fleet.to_vec(), HOST)
}

/// `labels` with `marker`, once.
fn marked(mut labels: Vec<String>, marker: &str) -> Vec<String> {
    if !labels.iter().any(|label| label == marker) {
        labels.push(marker.to_owned());
    }
    labels
}

/// The labels the runners in Docker register with: those of the fleet, without what a Linux container is not, and those
/// of the toolchains in the image.
#[must_use]
pub fn of_docker(fleet: &[String], docker: &Docker) -> Vec<String> {
    let own = docker.platform.runner_label();
    let inherited = fleet.iter().filter(|label| !label.eq_ignore_ascii_case("macos"));
    let labels: Vec<String> = if docker.fleet_labels {
        inherited.cloned().collect()
    } else {
        vec![own.to_owned()]
    };
    let mut labels = marked(labels, DOCKER);
    // The fleet's `arm64` is that of a Mac.
    if docker.platform == LinuxPlatform::Amd64 {
        labels.retain(|label| !label.eq_ignore_ascii_case(LinuxPlatform::Arm64.runner_label()));
        if !labels.iter().any(|label| label.eq_ignore_ascii_case(own)) {
            labels.push(own.to_owned());
        }
    }
    let toolchains = docker.toolchains.iter();
    for label in toolchains.flat_map(|toolchains| tool_labels(toolchains, ToolchainPlatform::Linux)) {
        labels = marked(labels, &label);
    }
    labels
}
