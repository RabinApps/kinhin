//! What goes into an image for Windows containers, as scripts for Windows PowerShell 5.1 that an administrator runs.
//!
//! Each program is the one its publisher released, checked against the digest it publishes. A script leaves out what the
//! image has already. A registration in an image without the runner installs it the same way.

use kinhin_domain::ForgeId;

use crate::RunnerVersion;
use crate::template::render;

/// What every script begins with: how a release is downloaded and checked.
pub(crate) const COMMON: &str = include_str!("scripts/windows/common.ps1").trim_ascii_end();
/// Always the newest one, whatever is asked for: GitHub refuses an old one.
pub(crate) const GITHUB_AGENT: &str = include_str!("scripts/windows/github-agent.ps1").trim_ascii_end();
/// For a publisher that has a list of its digests.
const LISTED_AGENT: &str = include_str!("scripts/windows/listed-agent.ps1");
const AZURE_AGENT: &str = include_str!("scripts/windows/azure-agent.ps1");
const TOOLS: &str = include_str!("scripts/windows/tools.ps1").trim_ascii_end();

/// The script that installs Git and Node.js, for the steps of jobs.
#[must_use]
pub fn tools_script() -> String {
    format!("{COMMON}\n\n{TOOLS}")
}

/// The script that installs GitHub's runner, always the newest one.
#[must_use]
pub fn github_agent_script() -> String {
    format!("{COMMON}\n\n{GITHUB_AGENT}")
}

/// The script that installs the runner of `forge` in this version. `None` for Bitbucket: nobody publishes a digest of its
/// runner for Windows.
#[must_use]
pub fn agent_script(forge: ForgeId, version: &RunnerVersion) -> Option<String> {
    let agent = match forge {
        ForgeId::GitHub | ForgeId::KinhinRelay => GITHUB_AGENT.to_owned(),
        ForgeId::Gitea | ForgeId::Forgejo => gitea_agent(version),
        ForgeId::GitLab => gitlab_agent(version),
        ForgeId::Buildkite => buildkite_agent(version),
        ForgeId::AzureDevOps => azure_agent(version),
        ForgeId::Bitbucket => return None,
    };
    Some(format!("{COMMON}\n\n{agent}"))
}

/// A runner whose release has a list of digests.
struct Listed<'a> {
    folder: &'a str,
    program: &'a str,
    /// How an error calls it.
    what: &'a str,
    /// The address of the release.
    release: String,
    list: &'a str,
    asset: &'a str,
    /// Whether the asset is the program itself, and not an archive with it.
    is_program: bool,
}

impl Listed<'_> {
    fn script(&self) -> String {
        let path = if self.is_program {
            format!("(Join-Path $agent '{}')", self.program)
        } else {
            "$agent".to_owned()
        };
        render(
            LISTED_AGENT,
            &[
                ("folder", self.folder),
                ("program", self.program),
                ("what", self.what),
                ("release", &self.release),
                ("list", self.list),
                ("asset", self.asset),
                ("path", &path),
            ],
        )
    }
}

pub(crate) fn gitea_agent(version: &RunnerVersion) -> String {
    let version = version.as_str();
    Listed {
        folder: r"C:\gitea-runner",
        program: "gitea-runner.exe",
        what: &format!("the Gitea runner {version}"),
        release: format!("https://gitea.com/gitea/runner/releases/download/v{version}"),
        list: "checksums.txt",
        asset: &format!("gitea-runner-{version}-windows-amd64.exe"),
        is_program: true,
    }
    .script()
}

pub(crate) fn gitlab_agent(version: &RunnerVersion) -> String {
    let version = version.as_str();
    Listed {
        folder: r"C:\gitlab-runner",
        program: "gitlab-runner.exe",
        what: &format!("the GitLab runner {version}"),
        release: format!("{}/v{version}", crate::GITLAB_RUNNER_RELEASES),
        list: "release.sha256",
        asset: "binaries/gitlab-runner-windows-amd64.exe",
        is_program: true,
    }
    .script()
}

pub(crate) fn buildkite_agent(version: &RunnerVersion) -> String {
    let version = version.as_str();
    Listed {
        folder: r"C:\buildkite-agent",
        program: "buildkite-agent.exe",
        what: &format!("the Buildkite agent {version}"),
        release: format!("https://github.com/buildkite/agent/releases/download/v{version}"),
        list: &format!("buildkite-agent-{version}.SHA256SUMS"),
        asset: &format!("buildkite-agent-windows-amd64-{version}.zip"),
        is_program: false,
    }
    .script()
}

pub(crate) fn azure_agent(version: &RunnerVersion) -> String {
    let values = [("folder", r"C:\azure-agent"), ("version", version.as_str())];
    render(AZURE_AGENT, &values)
}
