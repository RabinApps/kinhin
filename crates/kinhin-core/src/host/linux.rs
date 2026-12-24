//! What Linux says about the machine.

use std::{fs, thread};

use kinhin_domain::OsVersion;
use rustix::system::{sysinfo, uname};

use super::chip::in_cpuinfo;
use super::{cores, release};

pub(super) fn logical_cores() -> u32 {
    let available = thread::available_parallelism().map_or(1, usize::from);
    cores::logical_cores(|path| fs::read_to_string(path).ok()).unwrap_or(u32::try_from(available).unwrap_or(u32::MAX))
}

/// In bytes.
pub(super) fn memory() -> u64 {
    let info = sysinfo();
    info.totalram.saturating_mul(u64::from(info.mem_unit))
}

pub(super) fn version() -> OsVersion {
    release::version(&uname().release().to_string_lossy())
}

pub(super) fn name() -> String {
    uname().nodename().to_string_lossy().into_owned()
}

pub(super) fn chip() -> String {
    in_cpuinfo(&fs::read_to_string("/proc/cpuinfo").unwrap_or_default())
}

pub(super) fn boot_id() -> Option<String> {
    let id = fs::read_to_string("/proc/sys/kernel/random/boot_id").ok();
    id.map(|id| id.trim().to_owned())
}
