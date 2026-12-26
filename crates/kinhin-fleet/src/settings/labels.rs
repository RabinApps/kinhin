//! The labels of each pool. `RuntimePool.labelsFor` in `RuntimeRouting.swift`.

use kinhin_config::{Config, Container, Docker, HyperV, Image, Pool, ToolchainPlatform, tool_labels};
use kinhin_domain::LinuxPlatform;

/// The label that names the Docker pool, for a workflow that wants a container.
pub(super) const DOCKER: &str = "kinhin-docker";
/// The one of the Hyper-V VMs.
pub(super) const HYPERV: &str = "kinhin-hyperv";
/// The one of the Apple containers.
pub(super) const APPLE: &str = "kinhin-container";
/// The one of the runners on the machine itself, as `kinhin_bootstrap::HOST_MARKER`, which adds it too.
pub(super) const HOST: &str = "kinhin-host";

/// The one of the runners in Windows containers and VMs, as GitHub names the system.
const WINDOWS: &str = "windows";

/// The labels of the runners on the machine itself.
pub(super) fn of_host(fleet: &[String]) -> Vec<String> {
    marked(fleet.to_vec(), HOST)
}

/// The label that names the Apple container pool `name` alone.
pub(super) fn of_pool(name: &str) -> String {
    format!("{APPLE}-{name}")
}

/// Those of the fleet that fit a Linux guest.
fn without_macos(fleet: &[String]) -> Vec<String> {
    let mut labels = fleet.to_vec();
    labels.retain(|label| !label.eq_ignore_ascii_case("macos"));
    labels
}

/// `labels` with `x64` where the guests are of that kind, instead of the `arm64` of the Mac.
fn fitting(mut labels: Vec<String>, platform: LinuxPlatform) -> Vec<String> {
    let own = platform.runner_label();
    if platform == LinuxPlatform::Amd64 {
        labels.retain(|label| !label.eq_ignore_ascii_case(LinuxPlatform::Arm64.runner_label()));
        if !labels.iter().any(|label| label.eq_ignore_ascii_case(own)) {
            labels.push(own.to_owned());
        }
    }
    labels
}

/// The labels the runners of an Apple container pool register with. It `inherits` those of the fleet or has only its own.
pub(super) fn of_apple(fleet: &[String], pool: &Pool, inherits: bool) -> Vec<String> {
    let mut labels = if inherits { without_macos(fleet) } else { Vec::new() };
    for label in pool.advertised_labels().iter().flatten() {
        labels = marked(labels, label);
    }
    let mut labels = fitting(marked(labels, APPLE), pool.platform);
    if let Some(name) = &pool.name {
        labels = marked(labels, &of_pool(name));
    }
    labels
}

/// The labels that the runners in the Apple containers of `config` register with, of its default pool.
#[must_use]
pub fn of_container(config: &Config, container: &Container) -> Vec<String> {
    let pool = container.default_pool();
    of_apple(&config.fleet.labels, pool, inherits(config, pool))
}

/// Whether the runners of `pool` also have the labels of the fleet. One runtime alone has them: `fleet_labels` is for
/// telling the runtimes of a fleet apart.
pub(super) const fn inherits(config: &Config, pool: &Pool) -> bool {
    pool.fleet_labels || config.runtimes.is_none()
}

/// The labels of the runners in the VMs of `image`: those of the fleet, without `macos` where the guests are Linux, and its
/// own. None names Tart, so a workflow asks for one of these.
#[must_use]
pub fn of_tart(fleet: &[String], image: &Image) -> Vec<String> {
    let labels = if image.is_linux() {
        without_macos(fleet)
    } else {
        fleet.to_vec()
    };
    let own = image.advertised_labels().unwrap_or_default();
    own.iter().fold(labels, |labels, label| marked(labels, label))
}

/// `labels` with `marker`, once.
fn marked(mut labels: Vec<String>, marker: &str) -> Vec<String> {
    if !labels.iter().any(|label| label == marker) {
        labels.push(marker.to_owned());
    }
    labels
}

/// `labels` of a guest that runs Windows.
fn on_windows(mut labels: Vec<String>) -> Vec<String> {
    labels.retain(|label| {
        !["linux", WINDOWS]
            .iter()
            .any(|system| label.eq_ignore_ascii_case(system))
    });
    labels.push(WINDOWS.to_owned());
    labels
}

/// The labels the runners in Hyper-V VMs register with: those of the fleet that fit Windows, and what the VMs are.
#[must_use]
pub fn of_hyperv(fleet: &[String], hyperv: &HyperV) -> Vec<String> {
    let labels = if hyperv.fleet_labels {
        without_macos(fleet)
    } else {
        Vec::new()
    };
    fitting(marked(on_windows(labels), HYPERV), LinuxPlatform::Amd64)
}

/// The labels the runners in Docker register with: those of the fleet, without what the containers are not, and those of
/// the toolchains in the image. Runners in Windows containers also have `windows`.
#[must_use]
pub fn of_docker(fleet: &[String], docker: &Docker) -> Vec<String> {
    let architecture = docker.platform.architecture();
    let mut labels = if docker.fleet_labels {
        without_macos(fleet)
    } else {
        vec![architecture.runner_label().to_owned()]
    };
    if docker.platform.is_windows() {
        labels = on_windows(labels);
    }
    let mut labels = fitting(marked(labels, DOCKER), architecture);
    let toolchains = docker.toolchains.iter();
    for label in toolchains.flat_map(|toolchains| tool_labels(toolchains, ToolchainPlatform::Linux)) {
        labels = marked(labels, &label);
    }
    labels
}
