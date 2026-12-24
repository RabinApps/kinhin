//! Putting Bitbucket's runner into a Linux container image.

use kinhin_domain::LinuxPlatform;

use super::{TEMPLATE, launcher};
use crate::container::{prerequisites, verified_download};
use crate::quote::shell_quote;
use crate::template::render;

const INSTALL: &str = include_str!("../scripts/bitbucket/install.sh");
const RUNNERS: &str = "https://product-downloads.atlassian.com/software/bitbucket/pipelines";
/// Atlassian publishes neither a list of releases that a program could read nor any digest, so both are pinned here and
/// change together.
const VERSION: &str = "6.0.8";
const DIGEST: &str = "2628a0787492fe3bd9ca7d3d26a32c11dfc92f3c28c8270381e7c4726e2edd26";
/// Where Eclipse Temurin has the JDK that this runner asks for, and what its archives end with.
const JDKS: &str = "https://github.com/adoptium/temurin25-binaries/releases/download/jdk-25.0.4.1+1";
const JDK_SUFFIX: &str = "linux_hotspot_25.0.4.1_1.tar.gz";

/// The script that puts Bitbucket's runner and its JDK into a Linux container image, as root. The runner is the same for
/// every platform. The JDK is checked against the digest that Temurin publishes beside it.
#[must_use]
pub fn bitbucket_runner_install_script(platform: LinuxPlatform) -> String {
    let runner = format!("{RUNNERS}/atlassian-bitbucket-pipelines-runner-{VERSION}.tar.gz");
    let runner = verified_download(&runner, "runner.tar.gz", &format!("echo {}", shell_quote(DIGEST)));
    let arch = match platform {
        LinuxPlatform::Arm64 => "aarch64",
        LinuxPlatform::Amd64 => "x64",
    };
    let jdk = format!("{JDKS}/OpenJDK25U-jdk_{arch}_{JDK_SUFFIX}");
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
            ("version", VERSION),
        ],
    )
}
