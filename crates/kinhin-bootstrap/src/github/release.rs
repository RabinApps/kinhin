//! The published archives of GitHub's runner, for the machine itself.

use kinhin_domain::{HostArch, HostOs};

use crate::RunnerVersion;

/// Where GitHub publishes the releases of its runner.
pub const GITHUB_RELEASES: &str = "https://github.com";
/// Where it says which one is the newest, and what is in it.
pub const GITHUB_API: &str = "https://api.github.com";

/// GitHub's name for a system. There is a runner for each that kinhin runs on.
#[must_use]
pub const fn github_runner_platform(os: HostOs, arch: HostArch) -> &'static str {
    match (os, arch) {
        (HostOs::MacOs, HostArch::Arm64) => "osx-arm64",
        (HostOs::MacOs, HostArch::X86_64) => "osx-x64",
        (HostOs::Linux, HostArch::Arm64) => "linux-arm64",
        (HostOs::Linux, HostArch::X86_64) => "linux-x64",
        (HostOs::Windows, HostArch::Arm64) => "win-arm64",
        (HostOs::Windows, HostArch::X86_64) => "win-x64",
    }
}

/// The archive for a [platform](github_runner_platform), as its release names it: `.zip` for Windows, else `.tar.gz`.
#[must_use]
pub fn github_runner_asset(version: &RunnerVersion, platform: &str) -> String {
    let kind = if platform.starts_with("win-") { "zip" } else { "tar.gz" };
    format!("actions-runner-{platform}-{}.{kind}", version.as_str())
}

/// The SHA-256 of the archive for `platform` in `notes`, the text of its release. The runner's own release job writes it
/// there as `<!-- BEGIN SHA linux-x64 --><hex><!-- END SHA linux-x64 -->`. `None` when it is not there as a whole.
#[must_use]
pub fn github_runner_digest(notes: &str, platform: &str) -> Option<String> {
    let (_, rest) = notes.split_once(&format!("<!-- BEGIN SHA {platform} -->"))?;
    let (digest, _) = rest.split_once("<!--")?;
    let is_digest = digest.len() == 64 && digest.bytes().all(|byte| byte.is_ascii_hexdigit());
    is_digest.then(|| digest.to_ascii_lowercase())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The names in `releaseNote.md` of the runner 2.339.0.
    #[test]
    fn each_system_gets_its_own_archive() {
        let version = RunnerVersion::new("2.339.0").unwrap();
        for (os, arch, name) in [
            (
                HostOs::MacOs,
                HostArch::Arm64,
                "actions-runner-osx-arm64-2.339.0.tar.gz",
            ),
            (HostOs::MacOs, HostArch::X86_64, "actions-runner-osx-x64-2.339.0.tar.gz"),
            (
                HostOs::Linux,
                HostArch::Arm64,
                "actions-runner-linux-arm64-2.339.0.tar.gz",
            ),
            (
                HostOs::Linux,
                HostArch::X86_64,
                "actions-runner-linux-x64-2.339.0.tar.gz",
            ),
            (HostOs::Windows, HostArch::Arm64, "actions-runner-win-arm64-2.339.0.zip"),
            (HostOs::Windows, HostArch::X86_64, "actions-runner-win-x64-2.339.0.zip"),
        ] {
            assert_eq!(github_runner_asset(&version, github_runner_platform(os, arch)), name);
        }
    }

    #[test]
    fn only_a_whole_digest_of_this_archive_counts() {
        let digest = "0123456789abcdef".repeat(4);
        let line = |platform: &str, digest: &str| {
            format!("- x.zip <!-- BEGIN SHA {platform} -->{digest}<!-- END SHA {platform} -->\n")
        };
        for (notes, expected) in [
            (
                line("win-x64", &"f".repeat(64)) + &line("linux-x64", &digest),
                Some(&digest),
            ),
            (line("linux-x64", &digest.to_uppercase()), Some(&digest)),
            (line("linux-x64", &digest[1..]), None),
            (line("linux-x64", &format!("{}g", &digest[1..])), None),
            (line("linux-arm64", &digest), None),
            (format!("<!-- BEGIN SHA linux-x64 -->{digest}"), None),
        ] {
            assert_eq!(github_runner_digest(&notes, "linux-x64").as_ref(), expected, "{notes}");
        }
    }
}
