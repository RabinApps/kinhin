//! Putting GitLab's runner into a Linux container image.

use kinhin_domain::LinuxPlatform;

use crate::RunnerVersion;
use crate::container::{digest_from_list, prerequisites, verified_download};
use crate::template::render;

const INSTALL: &str = include_str!("../scripts/gitlab/install.sh");
const RELEASES: &str = "https://gitlab-runner-downloads.s3.amazonaws.com";

/// The script that puts GitLab's runner into a Linux container image, as root. The download is checked against the
/// digest in the list that GitLab publishes with the release.
#[must_use]
pub fn gitlab_runner_install_script(version: &RunnerVersion, platform: LinuxPlatform) -> String {
    let program = format!("binaries/gitlab-runner-linux-{}", platform.gitlab_runner_arch());
    render(
        INSTALL,
        &[
            ("prerequisites", &prerequisites(&[("curl", "curl")], &[])),
            ("download", &download(version, &program).replace('\n', "\n  ")),
            ("version", version.as_str()),
        ],
    )
}

/// Downloads `program`, as [`gitlab_runner_asset`](super::gitlab_runner_asset) names it, to `gitlab-runner`, and checks it.
pub(crate) fn download(version: &RunnerVersion, program: &str) -> String {
    let release = format!("{RELEASES}/v{}", version.as_str());
    let digest = digest_from_list(&format!("{release}/release.sha256"), program);
    verified_download(&format!("{release}/{program}"), "gitlab-runner", &digest)
}
