//! The machine the tests run on, against what its own commands say: `ResourceProbe` and `HostFacts` in Swift.
#![cfg(test)]

use std::io::ErrorKind;
use std::process::Command;

use kinhin_core::host::{self, HostResources};
use kinhin_core::os::{Os, SystemOs};
use kinhin_domain::{HostArch, HostOs};
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::tempdir;

#[test]
fn a_machine_has_cores_memory_and_a_disk() {
    let folder = tempdir().unwrap();

    let resources = HostResources::measure(&SystemOs, folder.path());

    assert!(resources.logical_cores >= 1);
    assert!((1..100_000).contains(&resources.memory_gb), "{resources:?}");
    assert_eq!(resources.arch, host::ARCH);
    let space = SystemOs.disk_space(folder.path()).unwrap();
    assert!(
        space.after_cleanup > 0,
        "macOS clears nothing, or no longer says how much"
    );
    assert!(space.after_cleanup <= space.total);
}

#[test]
fn a_disk_that_cannot_be_read_has_no_room() {
    let folder = tempdir().unwrap();
    let os = FaultyOs::new();
    os.fail(Call::DiskSpace, 1, ErrorKind::PermissionDenied);

    assert_eq!(HostResources::measure(&os, folder.path()).free_disk_gb, 0);
    assert_eq!(host::free_disk_gb(&SystemOs, &folder.path().join("missing")), 0);
}

#[test]
fn the_facts_describe_this_machine() {
    let facts = host::facts();

    let (os, arch) = (std::env::consts::OS, std::env::consts::ARCH);
    assert_eq!(
        facts.os,
        match os {
            "macos" => HostOs::MacOs,
            "windows" => HostOs::Windows,
            _ => HostOs::Linux,
        }
    );
    assert_eq!(facts.arch == HostArch::Arm64, arch == "aarch64");
    let resources = HostResources::measure(&SystemOs, tempdir().unwrap().path());
    assert_eq!(facts.memory_gb, resources.memory_gb);
    assert!(facts.os_version.major >= 4, "{}", facts.os_version);
}

#[test]
fn a_process_is_known_by_its_number() {
    assert!(host::has_process(std::process::id()));
    // No system gives out numbers this high, and none gives out 0.
    for nobody in [0, 2_147_483_000, u32::MAX] {
        assert!(!host::has_process(nobody), "{nobody}");
    }
}

#[test]
fn the_name_is_the_one_the_machine_goes_by() {
    let (program, arguments) = if cfg!(windows) {
        ("hostname", None)
    } else {
        ("uname", Some("-n"))
    };
    let output = Command::new(program).args(arguments).output().unwrap();
    let expected = String::from_utf8(output.stdout).unwrap();

    // Windows gives the start of it, in capitals.
    let length = if cfg!(windows) { 15 } else { usize::MAX };
    let expected: String = expected.trim().to_lowercase().chars().take(length).collect();
    assert_eq!(host::name().to_lowercase(), expected);
}

#[cfg(target_os = "linux")]
#[test]
fn the_memory_is_the_one_the_kernel_reports() {
    let report = std::fs::read_to_string("/proc/meminfo").unwrap();
    let total = report.lines().find_map(|line| line.strip_prefix("MemTotal:")).unwrap();
    let kilobytes: u32 = total.trim().trim_end_matches(" kB").parse().unwrap();

    assert_eq!(host::facts().memory_gb, kilobytes >> 20);
}

/// `DaemonRestartTests.testTheRunStampOnlyCountsInTheBootThatWroteIt` needs one everywhere.
#[test]
fn every_machine_tells_its_boot() {
    let boot = host::boot_id().unwrap();
    assert!(!boot.is_empty());
    assert_eq!(host::boot_id(), Some(boot));
}

#[test]
fn the_processor_has_a_name() {
    assert!(!host::chip().is_empty());
}
