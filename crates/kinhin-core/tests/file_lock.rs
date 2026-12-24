//! Locks between processes: `FileLock` in Swift.
#![cfg(test)]

use std::fs;
use std::io::ErrorKind;

use kinhin_core::file_lock::{FileLock, IfHeld, is_held};
use kinhin_core::os::{Os, SystemOs};
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::tempdir;

#[test]
fn a_lock_is_held_until_it_is_dropped() {
    let root = tempdir().unwrap();
    let path = root.path().join("daemon.lock");

    let lock = FileLock::acquire(&SystemOs, &path, IfHeld::Fail).unwrap();
    assert!(is_held(&SystemOs, &path));
    let second = FileLock::acquire(&SystemOs, &path, IfHeld::Fail).unwrap_err();
    assert_eq!(second.kind(), ErrorKind::WouldBlock);
    assert!(is_held(&SystemOs, &path), "the refused attempt must not release it");

    drop(lock);
    assert!(!is_held(&SystemOs, &path));
    FileLock::acquire(&SystemOs, &path, IfHeld::Wait).unwrap();
}

#[test]
fn asking_whether_it_is_held_takes_nothing() {
    let root = tempdir().unwrap();
    let path = root.path().join("lease.json");
    fs::write(&path, "{}").unwrap();

    assert!(!is_held(&SystemOs, &path));
    drop(FileLock::acquire(&SystemOs, &path, IfHeld::Fail).unwrap());

    assert_eq!(fs::read(&path).unwrap(), b"{}", "locking keeps the content");
}

#[test]
fn the_holder_can_write_the_locked_file() {
    let root = tempdir().unwrap();
    let path = root.path().join("lease.json");
    let lock = FileLock::acquire(&SystemOs, &path, IfHeld::Fail).unwrap();

    SystemOs.write_at(lock.file(), b"{}", 0).unwrap();
    SystemOs.sync(lock.file()).unwrap();

    assert!(is_held(&SystemOs, &path));
    drop(lock);
    assert_eq!(fs::read(&path).unwrap(), b"{}");
}

#[test]
fn waiting_ends_when_the_holder_lets_go() {
    let root = tempdir().unwrap();
    let path = root.path().join("ledger.lock");
    let holder = FileLock::acquire(&SystemOs, &path, IfHeld::Fail).unwrap();
    let os = FaultyOs::new();
    // The holder lets go only once the other side is about to wait for it.
    os.before(Call::LockExclusive, 1, move || {
        drop(std::thread::spawn(move || drop(holder)));
    });

    let _lock = FileLock::acquire(&os, &path, IfHeld::Wait).unwrap();

    assert!(is_held(&SystemOs, &path));
}

#[test]
fn an_interrupted_lock_is_tried_again() {
    for (call, if_held) in [
        (Call::LockExclusive, IfHeld::Wait),
        (Call::TryLockExclusive, IfHeld::Fail),
    ] {
        let root = tempdir().unwrap();
        let os = FaultyOs::new();
        os.fail(call, 1, ErrorKind::Interrupted);

        let _lock = FileLock::acquire(&os, &root.path().join("store.lock"), if_held).unwrap();

        assert_eq!(os.count(call), 2);
    }
}

#[test]
fn a_file_that_cannot_be_opened_cannot_be_locked_and_reads_as_held() {
    let root = tempdir().unwrap();
    let path = root.path().join("store.lock");
    assert!(is_held(&SystemOs, &path), "missing");
    let os = FaultyOs::new();
    os.fail(Call::Open, 1, ErrorKind::PermissionDenied);

    let error = FileLock::acquire(&os, &path, IfHeld::Wait).unwrap_err();

    assert_eq!(error.kind(), ErrorKind::PermissionDenied);
    assert!(!path.exists());
}

#[test]
fn a_lock_the_machine_refuses_is_an_error_and_is_not_left_held() {
    let root = tempdir().unwrap();
    let path = root.path().join("store.lock");
    let os = FaultyOs::new();
    os.fail(Call::LockExclusive, 1, ErrorKind::Unsupported);

    assert_eq!(
        FileLock::acquire(&os, &path, IfHeld::Wait).unwrap_err().kind(),
        ErrorKind::Unsupported
    );
    assert!(!is_held(&SystemOs, &path));

    os.fail(Call::TryLockShared, 1, ErrorKind::Unsupported);
    assert!(is_held(&os, &path), "a guess must never say that it is free");
}

#[cfg(unix)]
#[test]
fn a_new_lock_file_is_owner_only() {
    let root = tempdir().unwrap();
    let path = root.path().join("daemon.lock");

    let _lock = FileLock::acquire(&SystemOs, &path, IfHeld::Fail).unwrap();

    assert_eq!(SystemOs.metadata(&path).unwrap().mode, 0o600);
}
