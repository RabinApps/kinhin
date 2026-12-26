//! The CPU architecture of Linux runner containers.

use crate::HostArch;
use crate::text::trim_spaces;

raw_enum! {
    /// The CPU architecture of Linux runner containers. The host's own architecture is native; the other is an explicit
    /// opt-in that runs under emulation: Rosetta for Linux on Apple `container` (`container.platform`), or whatever the
    /// Docker provider offers (`docker.platform`).
    pub enum LinuxPlatform {
        /// 64-bit ARM.
        Arm64 = "linux/arm64",
        /// 64-bit x86.
        Amd64 = "linux/amd64",
    }
}

impl LinuxPlatform {
    /// Shown wherever `linux/amd64` is chosen (CLI, doctor, checklist, app, docs), so the trade-off is never a surprise.
    pub const EMULATION_NOTICE: &str = "linux/amd64 runs under emulation on Apple Silicon (Rosetta if enabled in \
        Docker Desktop, otherwise QEMU). Expect slower jobs (QEMU can be several times slower), and some software fails \
        under emulation: JITs, certain Go/Java/.NET builds, and anything using unsupported CPU instructions. Prefer \
        linux/arm64 unless a job needs x86_64. Emulation is provided by your Docker provider; kinhin does not configure \
        it.";

    /// The Apple `container` counterpart of [`LinuxPlatform::EMULATION_NOTICE`]: amd64 containers run their `x86_64` code
    /// under Rosetta for Linux, which macOS provides to the container VMs.
    pub const CONTAINER_EMULATION_NOTICE: &str = "linux/amd64 runs under Rosetta for Linux on Apple Silicon: slower \
        than arm64, and some software fails under it (JITs, certain Go/Java/.NET builds, and anything using CPU \
        instructions Rosetta does not translate, such as AVX-512). Prefer linux/arm64 unless a job needs x86_64.";

    /// Parses a config or flag value, accepting the bare architecture too.
    #[must_use]
    pub fn from_config_value(value: &str) -> Option<Self> {
        match trim_spaces(value).to_lowercase().as_str() {
            "linux/arm64" | "arm64" | "aarch64" => Some(Self::Arm64),
            "linux/amd64" | "amd64" | "x86_64" | "x64" => Some(Self::Amd64),
            _ => None,
        }
    }

    /// The container platform that runs without emulation on a host.
    #[must_use]
    pub const fn native(arch: HostArch) -> Self {
        match arch {
            HostArch::Arm64 => Self::Arm64,
            HostArch::X86_64 => Self::Amd64,
        }
    }

    /// Whether this platform runs under emulation on a host.
    #[must_use]
    pub fn is_emulated(self, arch: HostArch) -> bool {
        self != Self::native(arch)
    }

    /// The name in the GitHub Actions runner release asset (`actions-runner-linux-<arch>-<version>.tar.gz`).
    #[must_use]
    pub const fn github_runner_arch(self) -> &'static str {
        self.pick("arm64", "x64")
    }

    /// The name in the Gitea runner release asset (`gitea-runner-<version>-linux-<arch>.xz`).
    #[must_use]
    pub const fn gitea_runner_arch(self) -> &'static str {
        self.pick("arm64", "amd64")
    }

    /// The gitlab-runner binary's suffix (`linux-arm64`, `linux-amd64`).
    #[must_use]
    pub const fn gitlab_runner_arch(self) -> &'static str {
        self.pick("arm64", "amd64")
    }

    /// The name in the Buildkite agent release asset (`buildkite-agent-linux-<arch>-<version>.tar.gz`).
    #[must_use]
    pub const fn buildkite_agent_arch(self) -> &'static str {
        self.pick("arm64", "amd64")
    }

    /// The platform in the Azure Pipelines agent release asset (`vsts-agent-<platform>-<version>.tar.gz`).
    #[must_use]
    pub const fn azure_agent_platform(self) -> &'static str {
        self.pick("linux-arm64", "linux-x64")
    }

    /// The architecture label runners register with, replacing the fleet's default `arm64` label so jobs never land on
    /// the wrong architecture.
    #[must_use]
    pub const fn runner_label(self) -> &'static str {
        self.pick("arm64", "x64")
    }

    /// What `docker image inspect --format {{.Architecture}}` prints for this platform.
    #[must_use]
    pub const fn docker_architecture(self) -> &'static str {
        self.pick("arm64", "amd64")
    }

    const fn pick(self, arm64: &'static str, amd64: &'static str) -> &'static str {
        match self {
            Self::Arm64 => arm64,
            Self::Amd64 => amd64,
        }
    }
}

/// What the containers of the Docker provider are (`docker.platform`). Everything but Docker on a Windows host only has
/// Linux ones.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DockerPlatform {
    /// Linux containers.
    Linux(LinuxPlatform),
    /// Windows containers, each in a small VM of its own (Hyper-V isolation). Microsoft's images are for `x86_64` only.
    WindowsAmd64,
}

impl From<LinuxPlatform> for DockerPlatform {
    fn from(platform: LinuxPlatform) -> Self {
        Self::Linux(platform)
    }
}

impl DockerPlatform {
    const WINDOWS_AMD64: &str = "windows/amd64";

    /// Parses a config value. A bare architecture means Linux.
    #[must_use]
    pub fn from_config_value(value: &str) -> Option<Self> {
        if trim_spaces(value).eq_ignore_ascii_case(Self::WINDOWS_AMD64) {
            return Some(Self::WindowsAmd64);
        }
        LinuxPlatform::from_config_value(value).map(Self::Linux)
    }

    /// The value for `docker run --platform`.
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Linux(platform) => platform.as_str(),
            Self::WindowsAmd64 => Self::WINDOWS_AMD64,
        }
    }

    /// Whether these are Windows containers.
    #[must_use]
    pub const fn is_windows(self) -> bool {
        matches!(self, Self::WindowsAmd64)
    }

    /// The architecture of Linux containers; `None` for Windows ones.
    #[must_use]
    pub const fn linux(self) -> Option<LinuxPlatform> {
        match self {
            Self::Linux(platform) => Some(platform),
            Self::WindowsAmd64 => None,
        }
    }

    /// The processor, by which emulation, the runner's label and Docker's name for it go.
    #[must_use]
    pub const fn architecture(self) -> LinuxPlatform {
        match self {
            Self::Linux(platform) => platform,
            Self::WindowsAmd64 => LinuxPlatform::Amd64,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn docker_also_has_windows_containers() {
        let windows = DockerPlatform::WindowsAmd64;
        for value in ["windows/amd64", " Windows/AMD64\t"] {
            assert_eq!(DockerPlatform::from_config_value(value), Some(windows), "{value:?}");
        }
        for value in ["windows", "windows/arm64", ""] {
            assert_eq!(DockerPlatform::from_config_value(value), None, "{value:?}");
        }
        assert_eq!((windows.as_str(), windows.is_windows()), ("windows/amd64", true));
        assert_eq!((windows.linux(), windows.architecture()), (None, LinuxPlatform::Amd64));

        let arm = DockerPlatform::from(LinuxPlatform::Arm64);
        assert_eq!(DockerPlatform::from_config_value("arm64"), Some(arm));
        assert_eq!((arm.as_str(), arm.is_windows()), ("linux/arm64", false));
        assert_eq!(
            (arm.linux(), arm.architecture()),
            (Some(LinuxPlatform::Arm64), LinuxPlatform::Arm64)
        );
    }

    // DockerPlatformTests.testPlatformParsesAmd64AndBareArchitectures and testUnknownPlatformIsRejected
    #[test]
    fn config_values_accept_the_bare_architecture_in_any_case() {
        for value in ["linux/amd64", "amd64", "x86_64", "x64", " AMD64\t"] {
            assert_eq!(
                LinuxPlatform::from_config_value(value),
                Some(LinuxPlatform::Amd64),
                "{value:?}"
            );
        }
        for value in ["linux/arm64", "arm64", "aarch64"] {
            assert_eq!(
                LinuxPlatform::from_config_value(value),
                Some(LinuxPlatform::Arm64),
                "{value:?}"
            );
        }
        for value in ["linux/riscv64", "", "arm64\n"] {
            assert_eq!(LinuxPlatform::from_config_value(value), None, "{value:?}");
        }
    }

    // DockerPlatformTests.testPlatformDefaultsToTheNativeArchitecture
    #[test]
    fn the_hosts_own_architecture_is_not_emulated() {
        assert_eq!(LinuxPlatform::native(HostArch::Arm64), LinuxPlatform::Arm64);
        assert_eq!(LinuxPlatform::native(HostArch::X86_64), LinuxPlatform::Amd64);
        assert!(LinuxPlatform::Amd64.is_emulated(HostArch::Arm64));
        assert!(!LinuxPlatform::Amd64.is_emulated(HostArch::X86_64));
    }

    #[test]
    fn every_agent_has_its_own_name_for_the_architecture() {
        let names = |platform: LinuxPlatform| {
            [
                platform.github_runner_arch(),
                platform.gitea_runner_arch(),
                platform.gitlab_runner_arch(),
                platform.buildkite_agent_arch(),
                platform.azure_agent_platform(),
                platform.runner_label(),
                platform.docker_architecture(),
            ]
        };
        let arm = ["arm64", "arm64", "arm64", "arm64", "linux-arm64", "arm64", "arm64"];
        assert_eq!(names(LinuxPlatform::Arm64), arm);
        assert_eq!(
            names(LinuxPlatform::Amd64),
            ["x64", "amd64", "amd64", "amd64", "linux-x64", "x64", "amd64"]
        );
    }

    #[test]
    fn the_notices_read_as_one_line() {
        for notice in [
            LinuxPlatform::EMULATION_NOTICE,
            LinuxPlatform::CONTAINER_EMULATION_NOTICE,
        ] {
            assert!(
                notice.starts_with("linux/amd64 runs under ") && notice.ends_with('.'),
                "{notice}"
            );
            assert!(!notice.contains("  ") && !notice.contains('\n'), "{notice}");
        }
    }
}
