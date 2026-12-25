//! Putting the Azure Pipelines agent into a Linux container image.

use kinhin_domain::LinuxPlatform;

use crate::RunnerVersion;
use crate::container::{prerequisites, verified_download};
use crate::quote::shell_quote;
use crate::template::render;

const INSTALL: &str = include_str!("../scripts/azure/install.sh");
const DOWNLOADS: &str = "https://download.agent.dev.azure.com/agent";
const RELEASES: &str = "https://api.github.com/repos/microsoft/azure-pipelines-agent/releases/tags";

/// The script that puts the Azure Pipelines agent and the libraries it needs into a Linux container image, as root. The
/// download is checked against the digest in the table that Microsoft publishes with the release.
#[must_use]
pub fn azure_agent_install_script(version: &RunnerVersion, platform: LinuxPlatform) -> String {
    let tools = [("curl", "curl"), ("git", "git")];
    render(
        INSTALL,
        &[
            ("prerequisites", &prerequisites(&tools, &[])),
            (
                "download",
                &download(version, platform.azure_agent_platform()).replace('\n', "\n  "),
            ),
            ("version", version.as_str()),
        ],
    )
}

/// Downloads the archive for `platform`, such as `osx-arm64`, to `agent.tar.gz`, and checks it.
pub(crate) fn download(version: &RunnerVersion, platform: &str) -> String {
    let version = version.as_str();
    let archive = format!("vsts-agent-{platform}-{version}.tar.gz");
    let digest = format!(
        "curl --proto-redir '=https' --tlsv1.2 -fsSL {} | grep -o {} | head -1 | awk '{{print $NF}}'",
        shell_quote(&format!("{RELEASES}/v{version}")),
        shell_quote(&format!(r"{archive}) | [0-9a-f]\{{64\}}"))
    );
    verified_download(&format!("{DOWNLOADS}/{version}/{archive}"), "agent.tar.gz", &digest)
}
