//! Why a script could not be built.

use std::path::PathBuf;

use kinhin_domain::{CategorizedError, ErrorCategory, ForgeId, RegistrationGuest};

/// A script that was not built.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum BootstrapError {
    /// The Rust engine has no script for this forge in this kind of guest yet; the Swift engine does.
    #[error("registering a {} runner {} is not ported to the Rust engine yet", .forge.display_name(), guest_name(*.guest))]
    NotPorted {
        /// The forge asked for.
        forge: ForgeId,
        /// The kind of guest asked for.
        guest: RegistrationGuest,
    },
    /// A runner release that is not a plain dotted version. It would become part of a script and a download URL.
    #[error("'{0}' is not a runner version, such as 3.5.0")]
    InvalidVersion(String),
    /// GitLab: `isolation: strict` revokes the token of the instance's one runner before its job. Nothing does that for
    /// several runners, or for one in a sandbox.
    #[error("a strict GitLab instance runs one unsandboxed runner")]
    StrictGitLabShares,
    /// GitLab: the forge made no token for the runner with this name.
    #[error("no GitLab runner token for {0}")]
    MissingRunnerToken(String),
    /// GitHub: the scale set gave no config for the runner with this name.
    #[error("forge returned incomplete JIT configs: none for {0}")]
    MissingJitConfig(String),
    /// Kinhin Relay: the runners of Gitea and GitLab have no sandbox here, which the fleet tells Relay before it sends one.
    #[error("runner_sandbox does not cover the Gitea and GitLab jobs of Kinhin Relay")]
    SandboxedRelayRunner,
    /// Buildkite: the token is good for the job with this id only, and there are several agents.
    #[error("a token for job {0} registers one runner, not several")]
    SharedBuildkiteJob(String),
    /// Azure DevOps: `isolation: strict` holds the job of the instance's one agent. Nothing does that for several agents, or
    /// for one in a sandbox.
    #[error("a strict Azure DevOps instance runs one unsandboxed runner")]
    StrictAzureShares,
    /// Runners that share a guest with Windows, or one in a sandbox. Nothing there keeps them apart.
    #[error("a Windows container or VM runs one runner, without runner_sandbox")]
    WindowsGuestShares,
    /// Bitbucket: every process of the guest can read the runner's secret, so `isolation: strict` keeps the runner outside.
    #[error("a strict Bitbucket runner stays outside its guest")]
    StrictBitbucket,
    /// Bitbucket: the forge made no credential for the runner with this name.
    #[error("no Bitbucket credential bundle for {0}")]
    MissingBitbucketBundle(String),
    /// A folder whose name is not text, which no setting of an agent can hold.
    #[error("{} has a name that is not text, so the runner cannot use it", .0.display())]
    UnreadablePath(PathBuf),
    /// Gitea has no runner for Windows on ARM, and nothing else may take its place.
    #[error("Gitea publishes no runner for Windows on ARM, so host mode does not work on this PC. Use docker instead")]
    NotPublished,
    /// Bitbucket's runner for Windows is an archive of its own, whose digest nobody publishes and Swift does not pin.
    #[error(
        "Atlassian publishes no checksum for its Bitbucket runner for Windows, so kinhin cannot check the download and \
         host mode does not work for Bitbucket on this PC. Use docker instead"
    )]
    UncheckedBitbucketRunner,
}

impl CategorizedError for BootstrapError {
    fn category(&self) -> ErrorCategory {
        ErrorCategory::Runtime
    }
}

const fn guest_name(guest: RegistrationGuest) -> &'static str {
    match guest {
        RegistrationGuest::TartVm => "in a Tart VM",
        RegistrationGuest::LinuxContainer => "in a Linux container",
        RegistrationGuest::WindowsContainer => "in a Windows container",
        RegistrationGuest::HyperVVm => "in a Hyper-V VM",
        RegistrationGuest::Host => "on the host itself",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_error_names_what_is_missing() {
        let not_ported = |forge, guest| BootstrapError::NotPorted { forge, guest };
        for (error, message) in [
            (
                not_ported(ForgeId::Gitea, RegistrationGuest::TartVm),
                "registering a Gitea runner in a Tart VM is not ported to the Rust engine yet",
            ),
            (
                not_ported(ForgeId::GitHub, RegistrationGuest::LinuxContainer),
                "registering a GitHub runner in a Linux container is not ported to the Rust engine yet",
            ),
            (
                not_ported(ForgeId::Buildkite, RegistrationGuest::Host),
                "registering a Buildkite runner on the host itself is not ported to the Rust engine yet",
            ),
            (
                not_ported(ForgeId::Gitea, RegistrationGuest::WindowsContainer),
                "registering a Gitea runner in a Windows container is not ported to the Rust engine yet",
            ),
            (
                not_ported(ForgeId::GitLab, RegistrationGuest::HyperVVm),
                "registering a GitLab runner in a Hyper-V VM is not ported to the Rust engine yet",
            ),
            (
                BootstrapError::WindowsGuestShares,
                "a Windows container or VM runs one runner, without runner_sandbox",
            ),
            (
                BootstrapError::InvalidVersion("3".to_owned()),
                "'3' is not a runner version, such as 3.5.0",
            ),
            (
                BootstrapError::StrictGitLabShares,
                "a strict GitLab instance runs one unsandboxed runner",
            ),
            (
                BootstrapError::MissingRunnerToken("kinhin-1-r2".to_owned()),
                "no GitLab runner token for kinhin-1-r2",
            ),
            (
                BootstrapError::MissingJitConfig("kinhin-1".to_owned()),
                "forge returned incomplete JIT configs: none for kinhin-1",
            ),
            (
                BootstrapError::SharedBuildkiteJob("j-1".to_owned()),
                "a token for job j-1 registers one runner, not several",
            ),
            (
                BootstrapError::StrictAzureShares,
                "a strict Azure DevOps instance runs one unsandboxed runner",
            ),
            (
                BootstrapError::StrictBitbucket,
                "a strict Bitbucket runner stays outside its guest",
            ),
            (
                BootstrapError::MissingBitbucketBundle("kinhin-1".to_owned()),
                "no Bitbucket credential bundle for kinhin-1",
            ),
            (
                BootstrapError::UnreadablePath("runs".into()),
                "runs has a name that is not text, so the runner cannot use it",
            ),
            (
                BootstrapError::NotPublished,
                "Gitea publishes no runner for Windows on ARM, so host mode does not work on this PC. Use docker instead",
            ),
            (
                BootstrapError::UncheckedBitbucketRunner,
                "Atlassian publishes no checksum for its Bitbucket runner for Windows, so kinhin cannot check the \
                 download and host mode does not work for Bitbucket on this PC. Use docker instead",
            ),
        ] {
            assert_eq!(error.to_string(), message);
            assert_eq!(error.category(), ErrorCategory::Runtime, "{message}");
        }
    }
}
