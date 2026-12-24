//! Facts about the machine kinhin runs on. `kinhin-core` measures them.

use std::fmt;

/// The operating system a host runs. It decides which runtimes the host can run.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum HostOs {
    /// macOS.
    MacOs,
    /// Linux.
    Linux,
    /// Windows.
    Windows,
}

impl HostOs {
    /// This host in a message: "on this Mac", "on this Linux host", "on this Windows PC".
    #[must_use]
    pub const fn noun(self) -> &'static str {
        match self {
            Self::MacOs => "Mac",
            Self::Linux => "Linux host",
            Self::Windows => "Windows PC",
        }
    }

    /// Where a job without isolation runs, in a message: "jobs run directly on your Mac".
    #[must_use]
    pub const fn machine(self) -> &'static str {
        match self {
            Self::MacOs => "your Mac",
            Self::Linux => "this Linux host",
            Self::Windows => "this Windows PC",
        }
    }

    /// What a job without isolation can do, as a sentence for whoever allows it. `None` on a Mac, whose Keychain keeps
    /// kinhin's tokens from other programs and where the texts are those of Swift.
    #[must_use]
    pub const fn host_job_rights(self) -> Option<&'static str> {
        match self {
            Self::MacOs => None,
            Self::Linux | Self::Windows => Some(
                "Such a job runs as the user that runs kinhin: it can read all files of that user, also kinhin's \
                 tokens, and use Docker if that user can",
            ),
        }
    }

    /// What runs a strict task on a host, in a message: "A runner VM cannot see…".
    #[must_use]
    pub const fn task_runner(self) -> &'static str {
        match self {
            Self::MacOs => "runner VM",
            Self::Linux | Self::Windows => "Docker container",
        }
    }
}

/// The CPU architecture of a host.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum HostArch {
    /// 64-bit ARM.
    Arm64,
    /// 64-bit x86.
    X86_64,
}

/// An operating system's version.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub struct OsVersion {
    /// The major version.
    pub major: u32,
    /// The minor version.
    pub minor: u32,
    /// The patch version.
    pub patch: u32,
}

/// `26.1`, or `26.1.2` when there is a patch version.
impl fmt::Display for OsVersion {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        let Self { major, minor, patch } = self;
        match patch {
            0 => write!(formatter, "{major}.{minor}"),
            _ => write!(formatter, "{major}.{minor}.{patch}"),
        }
    }
}

/// The host facts that decide what can run or be installed here.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct HostFacts {
    /// The operating system.
    pub os: HostOs,
    /// The CPU architecture.
    pub arch: HostArch,
    /// The memory in GB.
    pub memory_gb: u32,
    /// The operating system's version.
    pub os_version: OsVersion,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn messages_name_the_host() {
        assert_eq!(
            (HostOs::MacOs.noun(), HostOs::MacOs.task_runner()),
            ("Mac", "runner VM")
        );
        assert_eq!(
            (HostOs::Linux.noun(), HostOs::Linux.task_runner()),
            ("Linux host", "Docker container")
        );
        assert_eq!(
            (HostOs::Windows.noun(), HostOs::Windows.task_runner()),
            ("Windows PC", "Docker container")
        );
    }

    #[test]
    fn only_a_keychain_keeps_the_tokens_from_a_job() {
        assert_eq!(HostOs::MacOs.machine(), "your Mac");
        assert_eq!(HostOs::MacOs.host_job_rights(), None);
        for (os, machine) in [(HostOs::Linux, "this Linux host"), (HostOs::Windows, "this Windows PC")] {
            assert_eq!(os.machine(), machine);
            let rights = os.host_job_rights().unwrap();
            assert!(rights.contains("also kinhin's tokens, and use Docker"), "{rights}");
        }
    }

    #[test]
    fn a_version_shows_its_patch_only_when_it_has_one() {
        assert_eq!(
            OsVersion {
                major: 26,
                minor: 0,
                patch: 0
            }
            .to_string(),
            "26.0"
        );
        assert_eq!(
            OsVersion {
                major: 15,
                minor: 6,
                patch: 1
            }
            .to_string(),
            "15.6.1"
        );
    }
}
