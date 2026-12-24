//! The published programs of `gitea-runner`, for the machine itself.

use kinhin_domain::{HostArch, HostOs};

use crate::{BootstrapError, RunnerVersion};

/// Where Gitea publishes the releases of its runner.
pub const GITEA_RUNNER_RELEASES: &str = "https://gitea.com";

/// The end of the name of the program that Gitea publishes for a system.
///
/// # Errors
/// [`BootstrapError::NotPublished`] for Windows on ARM: Gitea builds no runner for it.
pub const fn gitea_runner_platform(os: HostOs, arch: HostArch) -> Result<&'static str, BootstrapError> {
    match (os, arch) {
        (HostOs::MacOs, HostArch::Arm64) => Ok("darwin-arm64"),
        (HostOs::MacOs, HostArch::X86_64) => Ok("darwin-amd64"),
        (HostOs::Linux, HostArch::Arm64) => Ok("linux-arm64"),
        (HostOs::Linux, HostArch::X86_64) => Ok("linux-amd64"),
        (HostOs::Windows, HostArch::X86_64) => Ok("windows-amd64.exe"),
        (HostOs::Windows, HostArch::Arm64) => Err(BootstrapError::NotPublished),
    }
}

/// The program for a [platform](gitea_runner_platform), as its release names it. Releases also have it compressed, which
/// is what Swift takes; this one needs no tool to unpack it.
#[must_use]
pub fn gitea_runner_asset(version: &RunnerVersion, platform: &str) -> String {
    format!("gitea-runner-{}-{platform}", version.as_str())
}

/// The SHA-256 of `asset` in `checksums`, the `checksums.txt` of its release: a line `<hex>  <name>` for each file.
/// `None` when it has no such line, or no digest in it.
#[must_use]
pub fn published_digest(checksums: &str, asset: &str) -> Option<String> {
    let mut lines = checksums
        .lines()
        .filter_map(|line| line.split_once(char::is_whitespace));
    // `sha256sum` puts a `*` before the name of a file that it read as a binary one.
    let (digest, _) = lines.find(|(_, name)| name.trim_start().trim_start_matches('*').trim_end() == asset)?;
    let is_digest = digest.len() == 64 && digest.bytes().all(|byte| byte.is_ascii_hexdigit());
    is_digest.then(|| digest.to_ascii_lowercase())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The names that the runner's own release script (`.goreleaser.yaml` of 3.5.0) gives.
    #[test]
    fn each_system_gets_its_own_program() {
        let asset = |os, arch| {
            let platform = gitea_runner_platform(os, arch);
            platform.map(|platform| gitea_runner_asset(&RunnerVersion::PINNED_GITEA, platform))
        };
        for (os, arch, name) in [
            (HostOs::MacOs, HostArch::Arm64, "gitea-runner-3.5.0-darwin-arm64"),
            (HostOs::MacOs, HostArch::X86_64, "gitea-runner-3.5.0-darwin-amd64"),
            (HostOs::Linux, HostArch::Arm64, "gitea-runner-3.5.0-linux-arm64"),
            (HostOs::Linux, HostArch::X86_64, "gitea-runner-3.5.0-linux-amd64"),
            (
                HostOs::Windows,
                HostArch::X86_64,
                "gitea-runner-3.5.0-windows-amd64.exe",
            ),
        ] {
            assert_eq!(asset(os, arch).as_deref(), Ok(name));
        }
        assert_eq!(
            asset(HostOs::Windows, HostArch::Arm64),
            Err(BootstrapError::NotPublished)
        );
    }

    #[test]
    fn only_a_whole_digest_for_exactly_this_file_counts() {
        let digest = "0123456789abcdef".repeat(4);
        let other = "f".repeat(64);
        for (checksums, expected) in [
            (format!("{other}  runner.xz\n{digest}  runner\n"), Some(&digest)),
            (format!("{digest} *runner\r\n"), Some(&digest)),
            (format!("{}\trunner", digest.to_uppercase()), Some(&digest)),
            (format!("{other}  runner.xz\n{other}  a-runner\n"), None),
            (format!("{}  runner", &digest[1..]), None),
            (format!("{}g  runner", &digest[1..]), None),
            ("runner".to_owned(), None),
            (String::new(), None),
        ] {
            assert_eq!(published_digest(&checksums, "runner").as_ref(), expected, "{checksums}");
        }
    }
}
