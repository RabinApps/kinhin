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
    let version = version.as_str();
    let program = format!("binaries/gitlab-runner-linux-{}", platform.gitlab_runner_arch());
    let digests = format!("{RELEASES}/v{version}/release.sha256");
    let url = format!("{RELEASES}/v{version}/{program}");
    render(
        INSTALL,
        &[
            ("prerequisites", &prerequisites(&[("curl", "curl")], &[])),
            (
                "download",
                &verified_download(&url, "gitlab-runner", &digest_from_list(&digests, &program)).replace('\n', "\n  "),
            ),
            ("version", version),
        ],
    )
}
