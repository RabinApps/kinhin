//! Putting GitHub's runner into a Linux container image.

use kinhin_domain::LinuxPlatform;

use crate::RunnerVersion;
use crate::container::{prerequisites, verified_download, verified_download_of};
use crate::quote::shell_quote;
use crate::template::render;

const INSTALL: &str = include_str!("../scripts/github/install.sh");

/// The script that puts GitHub's runner into a Linux container image, as root, with a copy for each runner of an
/// instance that has several. The download is checked against the digest in the release's notes.
#[must_use]
pub fn github_runner_install_script(version: &RunnerVersion, platform: LinuxPlatform) -> String {
    let platform = format!("linux-{}", platform.github_runner_arch());
    let tools = [("curl", "curl"), ("tar", "tar"), ("gzip", "gzip")];
    render(
        INSTALL,
        &[
            ("prerequisites", &prerequisites(&tools, &[])),
            ("download", &download(version, &platform).replace('\n', "\n  ")),
            ("version", version.as_str()),
        ],
    )
}

/// Downloads the archive for `platform`, as [`github_runner_platform`](super::github_runner_platform) names it, to
/// `runner.tar.gz`, and checks it.
pub(crate) fn download(version: &RunnerVersion, platform: &str) -> String {
    let version = version.as_str();
    let url = format!(
        "https://github.com/actions/runner/releases/download/v{version}/actions-runner-{platform}-{version}.tar.gz"
    );
    let notes = format!("https://api.github.com/repos/actions/runner/releases/tags/v{version}");
    let digest = format!(
        "curl --proto-redir '=https' --tlsv1.2 -fsSL {} | grep -o {} | head -1 | sed 's/.*-->//'",
        shell_quote(&notes),
        shell_quote(&format!("BEGIN SHA {platform} -->[0-9a-f]*"))
    );
    verified_download(&url, "runner.tar.gz", &digest)
}

/// The same for the release and the platform that a script has in `kinhin_release`, `kinhin_version` and `kinhin_platform`.
pub(super) fn download_newest() -> String {
    let url = "\"https://github.com/actions/runner/releases/download/v$kinhin_version/\
               actions-runner-$kinhin_platform-$kinhin_version.tar.gz\"";
    let digest = "printf '%s\\n' \"$kinhin_release\" | grep -o \"BEGIN SHA $kinhin_platform -->[0-9a-f]*\" | head -1 | \
                  sed 's/.*-->//'";
    verified_download_of(url, "runner.tar.gz", digest)
}
