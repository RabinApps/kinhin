//! What Windows says about the machine.

use std::thread;

use kinhin_domain::OsVersion;

pub(super) fn logical_cores() -> u32 {
    let available = thread::available_parallelism().map_or(1, usize::from);
    u32::try_from(available).unwrap_or(u32::MAX)
}

/// In bytes. It is what Windows can use, a little less than what is installed.
pub(super) fn memory() -> u64 {
    winsafe::GlobalMemoryStatusEx().map_or(0, |status| status.ullTotalPhys)
}

/// The patch version is the build, such as 10.0.26100 for Windows 11.
pub(super) fn version() -> OsVersion {
    let version = windows_version::OsVersion::current();
    OsVersion {
        major: version.major,
        minor: version.minor,
        patch: version.build,
    }
}

/// The short name that older networks use, at most 15 characters.
pub(super) fn name() -> String {
    winsafe::GetComputerName().unwrap_or_default()
}
