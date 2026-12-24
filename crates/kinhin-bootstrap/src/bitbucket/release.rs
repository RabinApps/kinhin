//! Where the parts of Bitbucket's runner come from.

use kinhin_domain::{HostArch, HostOs};

use crate::{BootstrapError, RunnerVersion};

/// Where Atlassian has its runner.
pub const BITBUCKET_RUNNER_DOWNLOADS: &str = "https://product-downloads.atlassian.com/software/bitbucket/pipelines";
/// The SHA-256 of the archive of its runner. Atlassian publishes neither a list of releases that a program could read nor
/// any digest, so this one is pinned with [`RunnerVersion::PINNED_BITBUCKET`] and changes together with it. Swift has the
/// same one.
pub const BITBUCKET_RUNNER_DIGEST: &str = "2628a0787492fe3bd9ca7d3d26a32c11dfc92f3c28c8270381e7c4726e2edd26";
/// The release of Eclipse Temurin with the JDK that this runner asks for, on GitHub, and what its archives end with.
pub(super) const JDK_RELEASE: &str = "adoptium/temurin25-binaries/releases/download/jdk-25.0.4.1+1";
pub(super) const JDK_SUFFIX: &str = "hotspot_25.0.4.1_1.tar.gz";

/// What to download for a runner on the machine itself.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BitbucketRunnerParts {
    /// The archive of the runner, at [`BITBUCKET_RUNNER_DOWNLOADS`]. It has to have [`BITBUCKET_RUNNER_DIGEST`].
    pub runner: String,
    /// The archive of the JDK. The file with its SHA-256 has the same name and `.sha256.txt`.
    pub jdk: String,
    /// The folder of that archive on GitHub.
    pub jdk_release: &'static str,
}

pub(super) fn runner_archive() -> String {
    let version = RunnerVersion::PINNED_BITBUCKET;
    format!("atlassian-bitbucket-pipelines-runner-{}.tar.gz", version.as_str())
}

/// The parts for a machine with `os` and `arch`.
///
/// # Errors
/// [`BootstrapError::UncheckedBitbucketRunner`] for Windows: its runner is another archive, and nobody says what that one
/// has to be.
pub fn bitbucket_runner_parts(os: HostOs, arch: HostArch) -> Result<BitbucketRunnerParts, BootstrapError> {
    let system = match os {
        HostOs::MacOs => "mac",
        HostOs::Linux => "linux",
        HostOs::Windows => return Err(BootstrapError::UncheckedBitbucketRunner),
    };
    let arch = match arch {
        HostArch::Arm64 => "aarch64",
        HostArch::X86_64 => "x64",
    };
    Ok(BitbucketRunnerParts {
        runner: runner_archive(),
        jdk: format!("OpenJDK25U-jdk_{arch}_{system}_{JDK_SUFFIX}"),
        jdk_release: JDK_RELEASE,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    // `RunnerBootstrap.temurinPlatform`
    #[test]
    fn each_machine_gets_the_jdk_it_can_run() {
        for (os, arch, jdk) in [
            (HostOs::MacOs, HostArch::Arm64, "aarch64_mac"),
            (HostOs::MacOs, HostArch::X86_64, "x64_mac"),
            (HostOs::Linux, HostArch::Arm64, "aarch64_linux"),
            (HostOs::Linux, HostArch::X86_64, "x64_linux"),
        ] {
            let parts = bitbucket_runner_parts(os, arch).unwrap();
            assert_eq!(parts.jdk, format!("OpenJDK25U-jdk_{jdk}_hotspot_25.0.4.1_1.tar.gz"));
            assert_eq!(parts.runner, "atlassian-bitbucket-pipelines-runner-6.0.8.tar.gz");
        }
        let refusal = bitbucket_runner_parts(HostOs::Windows, HostArch::X86_64);
        assert_eq!(refusal, Err(BootstrapError::UncheckedBitbucketRunner));
    }
}
