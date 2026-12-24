//! Locks against a program that is not ours, as a Swift engine is not. In a file of its own: between `fork` and `exec` a
//! child holds every lock of its parent, so starting one would disturb the other lock tests.
#![cfg(unix)]
#![cfg(test)]

use std::io::{BufRead, BufReader, ErrorKind};
use std::process::{Command, Stdio};
use std::sync::{Mutex, PoisonError};

use kinhin_core::file_lock::{FileLock, IfHeld, is_held};
use kinhin_core::os::SystemOs;
use tempfile::tempdir;

/// These two tests would disturb each other too.
static ONE_AT_A_TIME: Mutex<()> = Mutex::new(());

#[test]
#[cfg_attr(not(target_os = "linux"), ignore = "needs the flock command from util-linux")]
fn a_lock_of_another_process_reads_as_held_until_that_process_is_killed() {
    let _turn = ONE_AT_A_TIME.lock().unwrap_or_else(PoisonError::into_inner);
    let root = tempdir().unwrap();
    let path = root.path().join("lease.json");
    // --no-fork: the process that holds the lock is the one we kill. `cat` waits on a pipe that stays open.
    let mut holder = Command::new("flock")
        .args(["--exclusive", "--no-fork"])
        .arg(&path)
        .args(["sh", "-c", "echo locked; exec cat"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut line = String::new();
    BufReader::new(holder.stdout.take().unwrap())
        .read_line(&mut line)
        .unwrap();
    assert_eq!(line, "locked\n");

    assert!(is_held(&SystemOs, &path));
    assert_eq!(
        FileLock::acquire(&SystemOs, &path, IfHeld::Fail).unwrap_err().kind(),
        ErrorKind::WouldBlock
    );

    holder.kill().unwrap();
    holder.wait().unwrap();
    assert!(!is_held(&SystemOs, &path));
    FileLock::acquire(&SystemOs, &path, IfHeld::Fail).unwrap();
}

#[test]
#[cfg_attr(not(target_os = "linux"), ignore = "needs the flock command from util-linux")]
fn our_lock_stops_another_process_and_a_child_does_not_inherit_it() {
    let _turn = ONE_AT_A_TIME.lock().unwrap_or_else(PoisonError::into_inner);
    let root = tempdir().unwrap();
    let path = root.path().join("daemon.lock");
    let try_lock = || {
        Command::new("flock")
            .arg("--nonblock")
            .arg(&path)
            .arg("true")
            .status()
            .unwrap()
            .success()
    };
    let lock = FileLock::acquire(&SystemOs, &path, IfHeld::Fail).unwrap();
    let mut child = Command::new("cat").stdin(Stdio::piped()).spawn().unwrap();

    assert!(!try_lock());
    drop(lock);
    assert!(try_lock(), "the child that is still running must not hold it");

    child.kill().unwrap();
    child.wait().unwrap();
}
