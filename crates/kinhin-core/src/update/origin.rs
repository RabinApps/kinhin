//! How this copy of kinhin was installed, which decides who can update it. `InstallSource.swift`.
//!
//! Each package has a file `install-method` beside the program with one word (`scripts/app-package/`). Homebrew is known by
//! its path.

use std::path::Path;

use kinhin_domain::HostArch;

use super::ReleaseVersion;
use crate::os::Os;
use crate::state_file::read_bounded;

const FILE: &str = "install-method";
/// More than a word has.
const MAX_BYTES: u64 = 64;

/// Who installed this copy.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Origin {
    /// apt or dpkg.
    Deb,
    /// dnf, zypper or rpm.
    Rpm,
    /// Someone unpacked the archive.
    Tar,
    /// Windows Installer.
    Msi,
    /// It is part of the app for macOS, which updates itself.
    App,
    /// Homebrew's `kinhin-cli`.
    Formula,
    /// Nobody knows, or it was built from source.
    Unmanaged,
}

impl Origin {
    /// The origin of `program`, whose path has no symbolic links left.
    #[must_use]
    pub fn detect(os: &dyn Os, program: &Path) -> Self {
        let path = program.to_string_lossy();
        if path.contains("/Cellar/kinhin-cli/") {
            return Self::Formula;
        }
        let word = read_bounded(os, &program.with_file_name(FILE), MAX_BYTES).unwrap_or_default();
        match word.trim_ascii() {
            b"deb" => Self::Deb,
            b"rpm" => Self::Rpm,
            b"tar" => Self::Tar,
            b"msi" => Self::Msi,
            b"app" => Self::App,
            _ if path.contains(".app/Contents/") => Self::App,
            _ => Self::Unmanaged,
        }
    }

    /// What `kinhin update --check --json` calls it.
    #[must_use]
    pub const fn source(self) -> &'static str {
        match self {
            Self::Deb => "deb",
            Self::Rpm => "rpm",
            Self::Tar => "managed",
            Self::Msi => "msi",
            Self::App => "app",
            Self::Formula => "formula",
            Self::Unmanaged => "unmanaged",
        }
    }

    /// The file of a release that updates such a copy. The names are those that `scripts/app-package/` makes.
    pub(super) fn asset(self, version: &ReleaseVersion, arch: HostArch) -> Option<String> {
        // What `uname -m` says on Linux, and the names of Debian and Windows.
        let (machine, debian, windows) = match arch {
            HostArch::X86_64 => ("x86_64", "amd64", "x64"),
            HostArch::Arm64 => ("aarch64", "arm64", "arm64"),
        };
        match self {
            Self::Deb => Some(format!("kinhin_{version}_{debian}.deb")),
            Self::Rpm => Some(format!("kinhin-{version}.{machine}.rpm")),
            Self::Tar => Some(format!("kinhin-app-{version}-linux-{machine}.tar.gz")),
            Self::Msi => Some(format!("kinhin-app-{version}-windows-{windows}.msi")),
            Self::App | Self::Formula | Self::Unmanaged => None,
        }
    }

    /// What the user types, where a package manager has to do it.
    pub(super) fn command(self, asset: Option<&str>) -> Option<String> {
        match (self, asset) {
            (Self::Deb, Some(asset)) => Some(format!("sudo apt install ./{asset}")),
            (Self::Rpm, Some(asset)) => Some(format!("sudo dnf install ./{asset}")),
            (Self::Formula, _) => Some("brew upgrade kinhin-cli".to_owned()),
            _ => None,
        }
    }
}
