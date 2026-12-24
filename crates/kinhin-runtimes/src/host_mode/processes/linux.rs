//! The process table of Linux, `/proc`.

use std::fs;
use std::io;
use std::path::Path;

use rustix::process::{getpid, set_child_subreaper};

use super::Process;
use crate::host_mode::processes::Identity;

/// Tells one boot from another: start times count from it.
const BOOT_ID: &str = "/proc/sys/kernel/random/boot_id";

/// Every process there is.
pub(super) fn read() -> io::Result<Vec<Process>> {
    fs::read_to_string(BOOT_ID).and_then(|boot| {
        fs::read_dir("/proc").map(|entries| {
            let folders = entries.flatten().map(|entry| entry.path());
            folders.filter_map(|folder| process(&folder, boot.trim())).collect()
        })
    })
}

/// The process whose folder this is. `None` for another folder, and for a process that has just ended.
fn process(folder: &Path, boot: &str) -> Option<Process> {
    let pid = folder.file_name()?.to_string_lossy().parse().ok()?;
    // The name of a program is any bytes.
    let stat = fs::read(folder.join("stat")).ok()?;
    parse(pid, &String::from_utf8_lossy(&stat), boot)
}

/// Reads `PID (NAME) STATE PARENT GROUP SESSION …`, where the start is the 22nd field. The name can hold `)` and
/// spaces.
fn parse(pid: u32, stat: &str, boot: &str) -> Option<Process> {
    let (_, rest) = stat.rsplit_once(')')?;
    let fields: Vec<_> = rest.split_whitespace().collect();
    let state = *fields.first()?;
    let number = |index: usize| fields.get(index)?.parse::<u32>().ok();
    Some(Process {
        parent: number(1)?,
        session: number(3)?,
        identity: Identity {
            pid,
            started: format!("{boot}:{}", fields.get(19)?),
        },
        is_zombie: matches!(state, "Z" | "X"),
    })
}

/// The command line of the process `pid`.
pub(super) fn command(pid: u32) -> Option<String> {
    let line = fs::read(format!("/proc/{pid}/cmdline")).ok();
    line.map(|line| String::from_utf8_lossy(&line).replace('\0', " "))
}

/// Has this process take the place of a parent that ended before its children.
pub(super) fn adopt_orphans() {
    // Only a kernel from before 2012 cannot do it.
    let _ = set_child_subreaper(Some(getpid()));
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_process_is_read_whatever_its_name_holds() {
        let stat = "42 (a) R (b) S 7 40 41 0 -1 4194560 1 0 0 0 0 0 0 0 20 0 1 0 98765 1 2";
        let expected = Process {
            identity: Identity {
                pid: 42,
                started: "boot:98765".to_owned(),
            },
            parent: 7,
            session: 41,
            is_zombie: false,
        };
        assert_eq!(parse(42, stat, "boot"), Some(expected.clone()));
        let zombie = parse(42, &stat.replace(") S", ") Z"), "boot");
        assert_eq!(
            zombie,
            Some(Process {
                is_zombie: true,
                ..expected
            })
        );
    }

    #[test]
    fn what_is_no_process_is_left_out() {
        for stat in [
            "42 (a",
            "42 (a)",
            "42 (a) S",
            "42 (a) S x 1 1",
            "42 (a) S 7 40",
            "42 (a) S 7 40 41 0",
        ] {
            assert_eq!(parse(42, stat, "boot"), None, "{stat}");
        }
        for folder in ["/", "/proc/self", "/proc/4294967295"] {
            assert_eq!(process(Path::new(folder), "boot"), None, "{folder}");
        }
    }
}
