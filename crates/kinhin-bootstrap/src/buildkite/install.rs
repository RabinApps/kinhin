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
    let platform = format!("linux-{}", platform.buildkite_agent_arch());
    render(
        INSTALL,
        &[
            (
                "prerequisites",
                &prerequisites(&[("curl", "curl"), ("git", "git")], &[]),
            ),
            ("download", &download(version, &platform).replace('\n', "\n  ")),
            ("version", version.as_str()),
        ],
    )
}

/// Downloads the archive for `platform`, such as `darwin-arm64`, to `agent.tar.gz`, and checks it.
pub(crate) fn download(version: &RunnerVersion, platform: &str) -> String {
    let version = version.as_str();
    let archive = format!("buildkite-agent-{platform}-{version}.tar.gz");
    let release = format!("{RELEASES}/v{version}");
    let digest = digest_from_list(&format!("{release}/buildkite-agent-{version}.SHA256SUMS"), &archive);
    verified_download(&format!("{release}/{archive}"), "agent.tar.gz", &digest)
}
