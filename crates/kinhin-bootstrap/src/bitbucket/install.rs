//! Putting Bitbucket's runner into a Linux container image.

use kinhin_domain::LinuxPlatform;

use super::launcher;
use super::release::{BITBUCKET_RUNNER_DIGEST, BITBUCKET_RUNNER_DOWNLOADS, JDK_RELEASE, JDK_SUFFIX, runner_archive};
use crate::RunnerVersion;
use crate::container::{prerequisites, verified_download};
use crate::quote::shell_quote;
use crate::template::render;

const INSTALL: &str = include_str!("../scripts/bitbucket/install.sh");

/// The script that puts Bitbucket's runner and its JDK into a Linux container image, as root. The runner is the same for
/// every platform. The JDK is checked against the digest that Temurin publishes beside it.
#[must_use]
pub fn bitbucket_runner_install_script(platform: LinuxPlatform) -> String {
    let system = match platform {
        LinuxPlatform::Arm64 => "aarch64_linux",
        LinuxPlatform::Amd64 => "x64_linux",
    };
    let tools = [("curl", "curl"), ("git", "git")];
    render(
        INSTALL,
        &[
            ("prerequisites", &prerequisites(&tools, &[])),
            ("download_runner", &download_runner().replace('\n', "\n  ")),
            ("download_jdk", &download_jdk(system).replace('\n', "\n  ")),
            ("launcher", &launcher("/opt/bitbucket-runner")),
            ("version", RunnerVersion::PINNED_BITBUCKET.as_str()),
        ],
    )
}

/// Downloads the runner to `runner.tar.gz`, and checks it.
pub(crate) fn download_runner() -> String {
    let url = format!("{BITBUCKET_RUNNER_DOWNLOADS}/{}", runner_archive());
    let digest = format!("echo {}", shell_quote(BITBUCKET_RUNNER_DIGEST));
    verified_download(&url, "runner.tar.gz", &digest)
}

/// Downloads the JDK for `system`, such as `aarch64_mac`, to `jdk.tar.gz`, and checks it.
pub(crate) fn download_jdk(system: &str) -> String {
    let url = format!("https://github.com/{JDK_RELEASE}/OpenJDK25U-jdk_{system}_{JDK_SUFFIX}");
    let digest = format!(
        "curl --proto-redir '=https' --tlsv1.2 -fsSL {} | awk '{{print $1}}' | head -1",
        shell_quote(&format!("{url}.sha256.txt"))
    );
    verified_download(&url, "jdk.tar.gz", &digest)
}
