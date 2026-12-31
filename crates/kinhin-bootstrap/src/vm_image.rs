//! What goes into the image of a Tart VM. `GuestOS.swift`, `RunnerBootstrap+SSHHardening`, `+TartLinux` and the macOS
//! halves of the other files.
//!
//! The user of the image runs all of it, over SSH, and may use `sudo` without a password. The agents go into that user's
//! home directory, where the registration of a VM looks for them. An image that comes with an agent keeps its own.
//!
//! Two things are not as in Swift. Gitea's runner is the program that a release also has uncompressed, so no guest needs
//! a tool to unpack it. And the script of GitHub's runner that installs libraries runs with `sudo` on Linux and not at
//! all on macOS: without `sudo` it does nothing but fail.

use kinhin_domain::ForgeId;

use crate::RunnerVersion;
use crate::bitbucket;
use crate::container::{IMAGE_LIBRARIES, prerequisites_with_sudo};
use crate::quote::shell_quote;
use crate::template::render;
use crate::toolchains::helper_install_script;
use crate::vm::LOGIN_PATH;
use crate::{azure, buildkite, gitea, github, gitlab};

/// Lets SSH take keys only, and fails when `sshd` does not do so then. The images on which others are based have a user
/// with a password that everybody knows.
pub const HARDEN_SSH: &str = include_str!("scripts/vm-image/harden-ssh.sh").trim_ascii_end();

const PREPARE_MACOS: &str = include_str!("scripts/vm-image/prepare-macos.sh");
const AGENT: &str = include_str!("scripts/vm-image/agent.sh");
const BITBUCKET_JDK: &str = include_str!("scripts/vm-image/bitbucket-jdk.sh");
const INSTALL_KEY: &str = include_str!("scripts/vm-image/install-key.sh");
const USER_SCRIPT: &str = include_str!("scripts/vm-image/user-script.sh");
const HELPER: &str = include_str!("scripts/vm-image/helper.sh");

/// What jobs need and no runner's installer brings, as in a container image.
const TOOLS: [(&str, &str); 4] = [("git", "git"), ("jq", "jq"), ("sudo", "sudo"), ("unzip", "unzip")];

/// The system in a VM, which is always one for Apple silicon.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum VmSystem {
    /// macOS.
    MacOs,
    /// A Linux with `apt-get`.
    Linux,
}

impl VmSystem {
    /// The system that `uname -s` names, if it is one of these.
    #[must_use]
    pub fn from_uname(answer: &str) -> Option<Self> {
        match answer.trim().to_ascii_lowercase().as_str() {
            "darwin" => Some(Self::MacOs),
            "linux" => Some(Self::Linux),
            _ => None,
        }
    }

    const fn pick<T: Copy>(self, macos: T, linux: T) -> T {
        match self {
            Self::MacOs => macos,
            Self::Linux => linux,
        }
    }
}

/// The first script of an image: [`HARDEN_SSH`], no sleep on macOS, and on Linux the packages that every job needs.
#[must_use]
pub fn prepare_script(system: VmSystem) -> String {
    match system {
        VmSystem::MacOs => render(PREPARE_MACOS, &[("harden_ssh", HARDEN_SSH)]),
        VmSystem::Linux => {
            let packages = prerequisites_with_sudo(&TOOLS, &IMAGE_LIBRARIES);
            format!("set -euo pipefail\n{HARDEN_SSH}\n{packages}")
        }
    }
}

/// Lets the holder of `public_key` log in as `user`. Both must be checked: the user is a plain name.
#[must_use]
pub fn trust_key_script(user: &str, public_key: &str) -> String {
    render(INSTALL_KEY, &[("user", user), ("key", &shell_quote(public_key))])
}

/// Puts the `kinhin-toolchain` command in a Linux image.
#[must_use]
pub fn toolchain_helper_script() -> String {
    render(HELPER, &[("install", &helper_install_script())])
}

/// Runs the user's own script `text` as it is, from a file that only that user can read and that is gone afterwards. It
/// finds what a login finds, such as Homebrew.
#[must_use]
pub fn user_script(text: &str) -> String {
    format!("{LOGIN_PATH}{}", render(USER_SCRIPT, &[("text", &shell_quote(text))]))
}

/// How one agent gets into an image.
struct Agent {
    /// Its folder in the home directory.
    directory: &'static str,
    /// What is there once it is installed.
    program: &'static str,
    /// The commands it needs on Linux besides `curl`, each with its package.
    tools: &'static [(&'static str, &'static str)],
    download: String,
    /// What makes the program of the download.
    install: String,
    /// What follows also when the image had the agent.
    after: String,
}

/// Installs the agent of `forge` in the version `version`. Every download is checked against the digest its vendor
/// publishes, or kinhin knows.
#[must_use]
pub fn agent_script(forge: ForgeId, version: &RunnerVersion, system: VmSystem) -> String {
    let agent = match forge {
        // The jobs of Relay are GitHub's, and so is their runner.
        ForgeId::GitHub | ForgeId::KinhinRelay => github_agent(version, system),
        ForgeId::Gitea | ForgeId::Forgejo => gitea_agent(version, system),
        ForgeId::GitLab => gitlab_agent(version, system),
        ForgeId::Buildkite => buildkite_agent(version, system),
        ForgeId::AzureDevOps => azure_agent(version, system),
        ForgeId::Bitbucket => bitbucket_agent(system),
    };
    let prerequisites = match system {
        VmSystem::MacOs => String::new(),
        VmSystem::Linux => {
            let tools: Vec<_> = [("curl", "curl")].iter().chain(agent.tools).copied().collect();
            prerequisites_with_sudo(&tools, &[]) + "\n"
        }
    };
    render(
        AGENT,
        &[
            ("prerequisites", &prerequisites),
            ("directory", agent.directory),
            ("program", agent.program),
            ("download", &indented(&agent.download)),
            ("install", &indented(&agent.install)),
            ("after", &agent.after),
            ("version", version.as_str()),
        ],
    )
}

fn github_agent(version: &RunnerVersion, system: VmSystem) -> Agent {
    let libraries = "\n$SUDO ./bin/installdependencies.sh || echo \"warning: installdependencies.sh reported issues\"";
    Agent {
        directory: "actions-runner",
        program: "config.sh",
        tools: &[("tar", "tar"), ("gzip", "gzip")],
        download: github::install::download(version, system.pick("osx-arm64", "linux-arm64")),
        install: format!("tar xzf runner.tar.gz\nrm runner.tar.gz{}", system.pick("", libraries)),
        after: String::new(),
    }
}

fn gitea_agent(version: &RunnerVersion, system: VmSystem) -> Agent {
    Agent {
        directory: "gitea-runner",
        program: "gitea-runner",
        tools: &[],
        download: gitea::install::download(version, system.pick("darwin-arm64", "linux-arm64")),
        install: "chmod +x gitea-runner\n./gitea-runner --version".to_owned(),
        after: String::new(),
    }
}

fn gitlab_agent(version: &RunnerVersion, system: VmSystem) -> Agent {
    let program = system.pick(
        "binaries/gitlab-runner-darwin-arm64",
        "binaries/gitlab-runner-linux-arm64",
    );
    Agent {
        directory: "gitlab-runner",
        program: "gitlab-runner",
        tools: &[],
        download: gitlab::install::download(version, program),
        install: "chmod +x gitlab-runner\n./gitlab-runner --version".to_owned(),
        after: String::new(),
    }
}

fn buildkite_agent(version: &RunnerVersion, system: VmSystem) -> Agent {
    Agent {
        directory: "buildkite-agent",
        program: "buildkite-agent",
        tools: &[("git", "git")],
        download: buildkite::install::download(version, system.pick("darwin-arm64", "linux-arm64")),
        install: "tar xzf agent.tar.gz\nrm agent.tar.gz\n./buildkite-agent --version".to_owned(),
        after: String::new(),
    }
}

fn azure_agent(version: &RunnerVersion, system: VmSystem) -> Agent {
    let libraries = "\n$SUDO ./bin/installdependencies.sh\n./bin/Agent.Listener --version";
    Agent {
        directory: "azure-agent",
        program: "config.sh",
        tools: &[("git", "git")],
        download: azure::install::download(version, system.pick("osx-arm64", "linux-arm64")),
        install: format!("tar xzf agent.tar.gz\nrm agent.tar.gz{}", system.pick("", libraries)),
        after: String::new(),
    }
}

/// The JDK of macOS has its files two folders deeper.
fn bitbucket_agent(system: VmSystem) -> Agent {
    let jdk = bitbucket::install::download_jdk(system.pick("aarch64_mac", "aarch64_linux"));
    let after = render(
        BITBUCKET_JDK,
        &[
            ("java_home", system.pick("jdk/Contents/Home", "jdk")),
            ("download", &indented(&jdk)),
            ("launcher", &bitbucket::launcher("\"$HOME/bitbucket-runner\"")),
        ],
    );
    Agent {
        directory: "bitbucket-runner",
        program: "bin/start.sh",
        tools: &[("git", "git"), ("zsh", "zsh"), ("rsync", "rsync")],
        download: bitbucket::install::download_runner(),
        install: "tar xzf runner.tar.gz\nrm runner.tar.gz".to_owned(),
        after: after + "\n",
    }
}

fn indented(script: &str) -> String {
    script.replace('\n', "\n  ")
}
