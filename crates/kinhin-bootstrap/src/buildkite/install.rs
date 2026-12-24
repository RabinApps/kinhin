//! Putting Buildkite's agent into a Linux container image.

use kinhin_domain::LinuxPlatform;

use crate::RunnerVersion;
use crate::container::{digest_from_list, prerequisites, verified_download};
use crate::template::render;

const INSTALL: &str = include_str!("../scripts/buildkite/install.sh");
const RELEASES: &str = "https://github.com/buildkite/agent/releases/download";

/// The script that puts Buildkite's agent into a Linux container image, as root. The download is checked against the
/// digest in the list that Buildkite publishes with the release.
#[must_use]
pub fn buildkite_agent_install_script(version: &RunnerVersion, platform: LinuxPlatform) -> String {
    let version = version.as_str();
    let archive = format!(
        "buildkite-agent-linux-{}-{version}.tar.gz",
        platform.buildkite_agent_arch()
    );
    let digests = format!("{RELEASES}/v{version}/buildkite-agent-{version}.SHA256SUMS");
    let url = format!("{RELEASES}/v{version}/{archive}");
    let download = verified_download(&url, "agent.tar.gz", &digest_from_list(&digests, &archive));
    render(
        INSTALL,
        &[
            (
                "prerequisites",
                &prerequisites(&[("curl", "curl"), ("git", "git")], &[]),
            ),
            ("download", &download.replace('\n', "\n  ")),
            ("version", version),
        ],
    )
}
