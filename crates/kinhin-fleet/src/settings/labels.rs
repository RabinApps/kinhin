//! The labels of the Docker pool. `RuntimePool.labelsFor` in `RuntimeRouting.swift`.

use kinhin_config::Docker;
use kinhin_domain::LinuxPlatform;

/// The label that names this pool, for a workflow that wants a container.
const MARKER: &str = "kinhin-docker";

/// The labels its runners register with: those of the fleet, without what a Linux container is not.
pub(super) fn of_docker(fleet: &[String], docker: &Docker) -> Vec<String> {
    let own = docker.platform.runner_label();
    let inherited = fleet.iter().filter(|label| !label.eq_ignore_ascii_case("macos"));
    let mut labels: Vec<String> = if docker.fleet_labels {
        inherited.cloned().collect()
    } else {
        vec![own.to_owned()]
    };
    if !labels.iter().any(|label| label == MARKER) {
        labels.push(MARKER.to_owned());
    }
    // The fleet's `arm64` is that of a Mac.
    if docker.platform == LinuxPlatform::Amd64 {
        labels.retain(|label| !label.eq_ignore_ascii_case(LinuxPlatform::Arm64.runner_label()));
        if !labels.iter().any(|label| label.eq_ignore_ascii_case(own)) {
            labels.push(own.to_owned());
        }
    }
    labels
}
