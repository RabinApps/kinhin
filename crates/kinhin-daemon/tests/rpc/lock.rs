//! `DaemonLockTests`, and of `RPCHostileFilesystemTests` the lock.

use std::fs;
use std::io::ErrorKind;
use std::path::PathBuf;

use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_core::os::SystemOs;
use kinhin_core::paths::{Paths, Platform, Surroundings};
use kinhin_daemon::{DaemonLock, Error, lock_path, socket_path};
use kinhin_domain::{CategorizedError, ErrorCategory};
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::{TempDir, tempdir};

fn place() -> (TempDir, PathBuf) {
    let root = tempdir().unwrap();
    let path = root.path().join("Kinhin").join("daemon.lock");
    (root, path)
}

/// `testSecondAcquireWhileHeldFailsAsAlreadyRunning`, `testLockIsReleasedWhenTheHolderGoesAway`.
#[test]
fn one_daemon_holds_the_lock_until_it_goes_away() {
    let (_root, path) = place();
    let first = DaemonLock::acquire(&SystemOs, &path).unwrap();
    let error = DaemonLock::acquire(&SystemOs, &path).unwrap_err();
    assert!(matches!(error, Error::AlreadyRunning));
    assert_eq!(error.to_string(), "a daemon is already running");
    assert_eq!(error.category(), ErrorCategory::Runtime);
    drop(first);
    DaemonLock::acquire(&SystemOs, &path).unwrap();
}

/// `testDifferentLockFilesDoNotConflict`.
#[test]
fn different_directories_have_different_locks() {
    let (_first_root, first) = place();
    let (_second_root, second) = place();
    let _held = DaemonLock::acquire(&SystemOs, &first).unwrap();
    DaemonLock::acquire(&SystemOs, &second).unwrap();
}

/// The lock is the ordinary one of `kinhin-core`, whose tests hold it against other programs.
#[test]
fn any_other_holder_of_the_file_keeps_a_daemon_out() {
    let (root, _) = place();
    let path = root.path().join("daemon.lock");
    let _swift = FileLock::acquire(&SystemOs, &path, IfHeld::Fail).unwrap();
    assert!(matches!(
        DaemonLock::acquire(&SystemOs, &path),
        Err(Error::AlreadyRunning)
    ));
}

/// `testRecordsThePidForDiagnostics`. The lock goes first: on Windows nobody else can read a locked file.
#[test]
fn the_file_names_the_process() {
    let (_root, path) = place();
    fs::create_dir(path.parent().unwrap()).unwrap();
    fs::write(&path, "123456789012345\n").unwrap();
    drop(DaemonLock::acquire(&SystemOs, &path).unwrap());
    assert_eq!(fs::read_to_string(&path).unwrap(), format!("{}\n", std::process::id()));
}

#[test]
fn a_lock_without_the_process_id_is_still_a_lock() {
    let (_root, path) = place();
    let os = FaultyOs::new();
    os.fail(Call::Truncate, 1, ErrorKind::StorageFull);
    let _held = DaemonLock::acquire(&os, &path).unwrap();
    assert_eq!(os.count(Call::WriteAt), 0);
    assert!(matches!(
        DaemonLock::acquire(&SystemOs, &path),
        Err(Error::AlreadyRunning)
    ));
}

#[test]
fn a_lock_that_cannot_be_taken_says_why() {
    let (root, path) = place();
    let os = FaultyOs::new();
    os.fail(Call::CreateDir, 1, ErrorKind::PermissionDenied);
    let message = DaemonLock::acquire(&os, &path).unwrap_err().to_string();
    assert_eq!(
        message,
        format!(
            "could not take the daemon lock: cannot use {}: permission denied",
            path.display()
        )
    );
    assert!(!path.exists());

    os.fail(Call::TryLockExclusive, 1, ErrorKind::Unsupported);
    let message = DaemonLock::acquire(&os, &path).unwrap_err().to_string();
    assert!(message.ends_with(": unsupported"), "{message}");
    assert_eq!(os.count(Call::Truncate), 0, "the file is not ours to change");

    let directory = root.path().join("taken").join("daemon.lock");
    fs::create_dir_all(&directory).unwrap();
    let error = DaemonLock::acquire(&SystemOs, &directory).unwrap_err();
    assert!(matches!(error, Error::LockFailed { .. }), "{error}");

    let error = DaemonLock::acquire(&SystemOs, std::path::Path::new("")).unwrap_err();
    assert!(matches!(error, Error::LockFailed { .. }), "{error}");
}

/// `testDaemonLockRefusesASymlinkAndLeavesItsTargetAlone`.
#[cfg(unix)]
#[test]
fn a_symbolic_link_is_refused_and_its_target_stays_whole() {
    let root = tempdir().unwrap();
    let (victim, path) = (root.path().join("victim"), root.path().join("daemon.lock"));
    fs::write(&victim, "precious").unwrap();
    std::os::unix::fs::symlink(&victim, &path).unwrap();
    let error = DaemonLock::acquire(&SystemOs, &path).unwrap_err();
    assert!(matches!(error, Error::LockFailed { .. }), "{error}");
    assert_eq!(fs::read_to_string(&victim).unwrap(), "precious");
}

/// The contract suite's "modes are 0700 and 0600".
#[cfg(unix)]
#[test]
fn the_file_and_its_directory_are_only_the_owners() {
    use kinhin_core::os::Os;

    let (_root, path) = place();
    let _held = DaemonLock::acquire(&SystemOs, &path).unwrap();
    assert_eq!(SystemOs.metadata(&path).unwrap().mode, 0o600);
    assert_eq!(SystemOs.metadata(path.parent().unwrap()).unwrap().mode, 0o700);
}

/// `RPCPaths.socket` and `DaemonLock.defaultURL`.
#[test]
fn both_files_are_in_the_support_directory() {
    let surroundings = Surroundings {
        support_directory: Some("support".into()),
        ..Surroundings::default()
    };
    let paths = Paths::new(Platform::CURRENT, &surroundings);
    assert_eq!(socket_path(&paths), paths.support().join("daemon.sock"));
    assert_eq!(lock_path(&paths), paths.support().join("daemon.lock"));
}
