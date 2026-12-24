//! What Windows says about the machine.

use std::thread;

use kinhin_domain::OsVersion;
use winsafe::HKEY;
use winsafe::co::RRF;

use super::chip::in_registry;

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

pub(super) fn chip() -> String {
    let key = r"HARDWARE\DESCRIPTION\System\CentralProcessor\0";
    let value = HKEY::LOCAL_MACHINE.RegGetValue(Some(key), Some("ProcessorNameString"), RRF::RT_REG_SZ);
    in_registry(&value.map(|text| text.to_string()).unwrap_or_default())
}

/// Windows counts its boots here for its own prefetcher.
pub(super) fn boot_id() -> Option<String> {
    let key = r"SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management\PrefetchParameters";
    let value = HKEY::LOCAL_MACHINE.RegGetValue(Some(key), Some("BootId"), RRF::RT_REG_DWORD);
    value.ok().map(|number| number.to_string())
}
