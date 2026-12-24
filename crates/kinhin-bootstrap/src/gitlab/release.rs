//! The published programs of `gitlab-runner`, for the machine itself.

use kinhin_domain::{HostArch, HostOs};

/// Where GitLab publishes the releases of its runner, each in a folder with the name of its tag. The list with the
/// digests, `release.sha256`, is in there too.
pub const GITLAB_RUNNER_RELEASES: &str = "https://gitlab-runner-downloads.s3.amazonaws.com";
/// Where it says which one is the newest.
pub const GITLAB_API: &str = "https://gitlab.com/api/v4";

/// The program for a system, as a release and its list of digests name it.
#[must_use]
pub const fn gitlab_runner_asset(os: HostOs, arch: HostArch) -> &'static str {
    match (os, arch) {
        (HostOs::MacOs, HostArch::Arm64) => "binaries/gitlab-runner-darwin-arm64",
        (HostOs::MacOs, HostArch::X86_64) => "binaries/gitlab-runner-darwin-amd64",
        (HostOs::Linux, HostArch::Arm64) => "binaries/gitlab-runner-linux-arm64",
        (HostOs::Linux, HostArch::X86_64) => "binaries/gitlab-runner-linux-amd64",
        (HostOs::Windows, HostArch::Arm64) => "binaries/gitlab-runner-windows-arm64.exe",
        (HostOs::Windows, HostArch::X86_64) => "binaries/gitlab-runner-windows-amd64.exe",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The names in `release.sha256` of 19.4.1.
    #[test]
    fn each_system_gets_its_own_program() {
        let names = [HostOs::MacOs, HostOs::Linux, HostOs::Windows]
            .map(|os| [HostArch::Arm64, HostArch::X86_64].map(|arch| gitlab_runner_asset(os, arch)));
        let expected = [
            [
                "binaries/gitlab-runner-darwin-arm64",
                "binaries/gitlab-runner-darwin-amd64",
            ],
            [
                "binaries/gitlab-runner-linux-arm64",
                "binaries/gitlab-runner-linux-amd64",
            ],
            [
                "binaries/gitlab-runner-windows-arm64.exe",
                "binaries/gitlab-runner-windows-amd64.exe",
            ],
        ];
        assert_eq!(names, expected);
    }
}
