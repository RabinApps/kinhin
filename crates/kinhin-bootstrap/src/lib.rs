//! Text of the runner and toolchain scripts.
//!
//! [`registration_script`] builds what turns a guest into a forge's runners; [`gitea_runner_install_script`],
//! [`github_runner_install_script`], [`gitlab_runner_install_script`], [`buildkite_agent_install_script`] and
//! [`container`] build what goes into a Linux container image, and what runs before a registration. The text is the one the Swift engine sends, byte for byte: the
//! files in `src/scripts/`, with the values filled in.
//!
//! The machine itself takes no script: [`host_registration`] gives the programs to run there, and [`gitea_runner_asset`]
//! names the one to install first.
//!
//! Ported so far: GitHub, GitLab and Buildkite in Linux containers, and Gitea and Forgejo there and on the machine itself.
//! Everything else is a [`BootstrapError::NotPorted`].
//!
//! Nothing here runs a script or reads anything from outside.
#![forbid(unsafe_code)]

mod buildkite;
pub mod container;
mod error;
mod gitea;
mod github;
mod gitlab;
mod host;
mod quote;
mod registration;
mod runner_user;
mod template;
mod user_agents;
mod version;

pub use buildkite::buildkite_agent_install_script;
pub use error::BootstrapError;
pub use gitea::{
    GITEA_RUNNER_RELEASES, gitea_runner_asset, gitea_runner_install_script, gitea_runner_platform, published_digest,
};
pub use github::github_runner_install_script;
pub use gitlab::gitlab_runner_install_script;
pub use host::{HOST_JOB_LOGS, HOST_MARKER, HostFile, HostRegistration, HostRunner, host_registration};
pub use quote::shell_word;
pub use registration::registration_script;
pub use version::RunnerVersion;

/// Defines `stop_agent NAME ARGS…`, which stops the agent of an earlier registration.
const STOP_AGENT: &str = include_str!("scripts/stop-agent.sh").trim_ascii_end();
