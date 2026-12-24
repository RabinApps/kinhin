//! What this machine has and what it is: `HostResources`, `ResourceProbe` and `HostFacts.current()` in Swift, which take
//! most of it from Foundation. The questions here cannot fail: what the machine does not say reads as nothing.

use std::path::Path;

use kinhin_domain::{HostArch, HostFacts, HostOs};

use crate::os::Os;
use crate::paths::Platform;

mod chip;
#[cfg(any(target_os = "linux", test))]
mod cores;
#[cfg_attr(target_os = "linux", path = "host/linux.rs")]
#[cfg_attr(target_os = "macos", path = "host/macos.rs")]
#[cfg_attr(windows, path = "host/windows.rs")]
mod platform;
mod process;
#[cfg(any(target_os = "linux", test))]
mod release;
mod usage;

pub use usage::{ProcessProbe, ProcessUsage, UsageProbe};

/// The system this was built for.
pub const OS: HostOs = match Platform::CURRENT {
    Platform::MacOs => HostOs::MacOs,
    Platform::Linux => HostOs::Linux,
    Platform::Windows => HostOs::Windows,
};

/// The processor this was built for.
pub const ARCH: HostArch = if cfg!(target_arch = "aarch64") {
    HostArch::Arm64
} else {
    HostArch::X86_64
};

/// What capacity is planned with.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct HostResources {
    /// How many processor cores there are, at least one. On Linux the limits of control groups version 1 count, which
    /// Docker sets on a container; those of version 2 do not, as in Swift.
    pub logical_cores: u32,
    /// The memory in whole GB (2^30 bytes), rounded down. The limit of a container does not count, as in Swift.
    pub memory_gb: u32,
    /// The free disk space in whole GB, as [`free_disk_gb`] gives it.
    pub free_disk_gb: u32,
    /// The processor.
    pub arch: HostArch,
}

impl HostResources {
    /// The resources right now. The disk is the one with `folder`; Swift takes the user's home folder.
    #[must_use]
    pub fn measure(os: &dyn Os, folder: &Path) -> Self {
        Self {
            logical_cores: platform::logical_cores().max(1),
            memory_gb: whole_gb(platform::memory()),
            free_disk_gb: free_disk_gb(os, folder),
            arch: ARCH,
        }
    }
}

/// The room in whole GB on the disk with `folder`, with what the system would clear by itself to make some. A disk that
/// cannot be read has none, which only keeps new instances from starting.
#[must_use]
pub fn free_disk_gb(os: &dyn Os, folder: &Path) -> u32 {
    os.disk_space(folder).map_or(0, |space| whole_gb(space.after_cleanup))
}

/// What decides which software can run or be installed here. On Linux the version is the kernel's, as in Swift.
#[must_use]
pub fn facts() -> HostFacts {
    HostFacts {
        os: OS,
        arch: ARCH,
        memory_gb: whole_gb(platform::memory()),
        os_version: platform::version(),
    }
}

/// The name of this machine, or `localhost` when it has none. It does not ask the network.
#[must_use]
pub fn name() -> String {
    name_or_localhost(platform::name())
}

/// What the processor calls itself, such as `Apple M2 Max`, or `unknown` when the machine does not say, as Linux on ARM
/// does not. Reads files or starts a tool: call it off the async threads.
#[must_use]
pub fn chip() -> String {
    chip::or_unknown(&platform::chip())
}

/// Tells this boot from every other one of this machine, as text. `None` when the machine does not say. On Windows it is the
/// number of the boot. On Linux and macOS it is the id that the Swift engine uses too.
#[must_use]
pub fn boot_id() -> Option<String> {
    platform::boot_id()
}

/// Whether a process with the number `pid` runs on this machine, whoever started it. The number may have gone to another
/// process than the one it was noted for.
#[must_use]
pub fn has_process(pid: u32) -> bool {
    process::exists(pid)
}

fn name_or_localhost(name: String) -> String {
    if name.is_empty() { "localhost".to_owned() } else { name }
}

fn whole_gb(bytes: u64) -> u32 {
    u32::try_from(bytes >> 30).unwrap_or(u32::MAX)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn gigabytes_are_rounded_down() {
        for (bytes, expected) in [
            (0, 0),
            ((1 << 30) - 1, 0),
            (1 << 30, 1),
            (16_769_404_928, 15),
            (u64::MAX, u32::MAX),
        ] {
            assert_eq!(whole_gb(bytes), expected, "{bytes}");
        }
    }

    // `Identity.current()` in SrtLauncher.swift.
    #[test]
    fn a_machine_without_a_name_is_localhost() {
        assert_eq!(name_or_localhost(String::new()), "localhost");
        assert_eq!(name_or_localhost("mini.local".to_owned()), "mini.local");
    }
}
