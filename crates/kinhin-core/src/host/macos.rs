//! What macOS says about the machine, through Foundation as in Swift.

use std::process::Command;

use kinhin_domain::OsVersion;
use objc2_foundation::NSProcessInfo;
use rustix::system::uname;

pub(super) fn logical_cores() -> u32 {
    u32::try_from(NSProcessInfo::processInfo().activeProcessorCount()).unwrap_or(u32::MAX)
}

/// In bytes.
pub(super) fn memory() -> u64 {
    NSProcessInfo::processInfo().physicalMemory()
}

pub(super) fn version() -> OsVersion {
    let version = NSProcessInfo::processInfo().operatingSystemVersion();
    let [major, minor, patch] = [version.majorVersion, version.minorVersion, version.patchVersion]
        .map(|number| u32::try_from(number).unwrap_or_default());
    OsVersion { major, minor, patch }
}

/// Not `NSProcessInfo.hostName`, which asks the network and can take seconds.
pub(super) fn name() -> String {
    uname().nodename().to_string_lossy().into_owned()
}

/// Asks the tool: the call behind it needs unsafe code. Takes a few milliseconds.
pub(super) fn boot_id() -> Option<String> {
    let mut sysctl = Command::new("/usr/sbin/sysctl");
    let answer = sysctl.args(["-n", "kern.bootsessionuuid"]).output().ok();
    let id = answer.map(|answer| String::from_utf8_lossy(&answer.stdout).trim().to_owned());
    id.filter(|id| !id.is_empty())
}
