//! Text of the runner and toolchain scripts.
//!
//! [`registration_script`] builds what turns a guest into a forge's runners; [`gitea_runner_install_script`],
//! [`github_runner_install_script`], [`gitlab_runner_install_script`], [`buildkite_agent_install_script`],
//! [`azure_agent_install_script`], [`bitbucket_runner_install_script`] and [`container`] build what goes into a Linux
//! container image, and what runs before a registration; [`vm_image`] what goes into the image of a Tart VM, and
//! [`vm`] has what runs before a registration in one. The text is the one the Swift engine sends, byte for byte: the
//! files in `src/scripts/`, with the values filled in.
//!
//! A Windows container takes scripts for PowerShell, which Swift does not have: those of [`registration_script`] too, and
//! [`windows_image`] for an image.
//!
//! The machine itself takes no script: [`host_registration`] gives the programs to run there, and [`gitea_runner_asset`]
//! names the one to install first.
//!
//! Ported so far: every forge in Linux containers and Tart VMs, and Gitea, Forgejo, GitHub, GitLab and Bitbucket on the
//! machine itself. Everything else is a
//! [`BootstrapError::NotPorted`].
//!
//! Nothing here runs a script or reads anything from outside.
#![forbid(unsafe_code)]

mod azure;
mod bitbucket;
mod buildkite;
pub mod container;
mod error;
mod gitea;
mod github;
mod gitlab;
mod guest;
mod host;
mod quote;
mod registration;
mod relay;
mod runner_user;
mod template;
pub mod toolchains;
mod user_agents;
mod version;
pub mod vm;
pub mod vm_image;
mod windows;
pub mod windows_image;

pub use azure::{AZURE_NOT_HELD_EXIT, AZURE_RELEASE_SCRIPT, azure_agent_install_script};
pub use bitbucket::{
    BITBUCKET_LOG_HEADER, BITBUCKET_RUNNER_DIGEST, BITBUCKET_RUNNER_DOWNLOADS, BITBUCKET_STEP_COMPLETED,
    BITBUCKET_STEP_FINISHED, BITBUCKET_STEP_LINES, BITBUCKET_STEP_STARTED, BitbucketRunnerParts,
    bitbucket_guest_platform, bitbucket_runner_install_script, bitbucket_runner_parts,
};
pub use buildkite::{buildkite_agent_install_script, buildkite_tags};
pub use error::BootstrapError;
pub use gitea::{
    GITEA_RUNNER_RELEASES, gitea_runner_asset, gitea_runner_install_script, gitea_runner_platform, published_digest,
};
pub use github::{
    GITHUB_API, GITHUB_RELEASES, github_runner_asset, github_runner_digest, github_runner_install_script,
    github_runner_platform, runner_process_from_output, runner_process_script,
};
pub use gitlab::{GITLAB_API, GITLAB_RUNNER_RELEASES, gitlab_runner_asset, gitlab_runner_install_script};
pub use host::{
    HOST_JOB_LOGS, HOST_MARKER, HostAgent, HostCommand, HostFile, HostRefusal, HostRegistration, HostRemoval,
    HostRunner, host_registration,
};
pub use quote::{shell_quote, shell_word};
pub use registration::registration_script;
pub use relay::{PushedForge, PushedRunner};
pub use version::{GITLAB_RUNNER_FEED, RunnerVersion};

/// Defines `stop_agent NAME ARGS…`, which stops the agent of an earlier registration.
const STOP_AGENT: &str = include_str!("scripts/stop-agent.sh").trim_ascii_end();
