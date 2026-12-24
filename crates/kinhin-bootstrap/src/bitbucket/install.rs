//! Putting Bitbucket's runner into a Linux container image.

use kinhin_domain::LinuxPlatform;

use super::release::{BITBUCKET_RUNNER_DIGEST, BITBUCKET_RUNNER_DOWNLOADS, JDK_RELEASE, JDK_SUFFIX, runner_archive};
use super::{TEMPLATE, launcher};
use crate::RunnerVersion;
use crate::container::{prerequisites, verified_download};
use crate::quote::shell_quote;
use crate::template::render;

const INSTALL: &str = include_str!("../scripts/bitbucket/install.sh");

/// The script that puts Bitbucket's runner and its JDK into a Linux container image, as root. The runner is the same for
/// every platform. The JDK is checked against the digest that Temurin publishes beside it.
#[must_use]
pub fn bitbucket_runner_install_script(platform: LinuxPlatform) -> String {
    let runner = format!("{BITBUCKET_RUNNER_DOWNLOADS}/{}", runner_archive());
    let runner = verified_download(
        &runner,
        "runner.tar.gz",
        &format!("echo {}", shell_quote(BITBUCKET_RUNNER_DIGEST)),
    );
    let arch = match platform {
        LinuxPlatform::Arm64 => "aarch64",
        LinuxPlatform::Amd64 => "x64",
    };
    let jdk = format!("https://github.com/{JDK_RELEASE}/OpenJDK25U-jdk_{arch}_linux_{JDK_SUFFIX}");
    let digest = format!(
        "curl --proto-redir '=https' --tlsv1.2 -fsSL {} | awk '{{print $1}}' | head -1",
        shell_quote(&format!("{jdk}.sha256.txt"))
    );
    let jdk = verified_download(&jdk, "jdk.tar.gz", &digest);
    let tools = [("curl", "curl"), ("git", "git")];
    render(
        INSTALL,
        &[
            ("prerequisites", &prerequisites(&tools, &[])),
            ("download_runner", &runner.replace('\n', "\n  ")),
            ("download_jdk", &jdk.replace('\n', "\n  ")),
            ("launcher", &launcher(TEMPLATE.path)),
            ("version", RunnerVersion::PINNED_BITBUCKET.as_str()),
        ],
    )
}
