//! The faulty machine is the real one until a fault is planned: both pass the same suite.
#![cfg(test)]

use std::fs;
use std::io::ErrorKind;
use std::path::Path;
use std::sync::Arc;

use kinhin_core::os::{FileKind, OpenHow, Os, SystemOs, Volume};
use kinhin_testkit::os::{Call, FaultyOs, Recorded};
use tempfile::tempdir;

const PRIVATE: OpenHow = OpenHow::CreateNew { mode: 0o600 };
const SHARED: OpenHow = OpenHow::OpenOrCreate { mode: 0o600 };

/// Every method, on a real directory.
fn conforms(os: &dyn Os) {
    let root = tempdir().unwrap();
    let directory = root.path().join("dir");
    let path = directory.join("file");
    os.create_dir(&directory, 0o700).unwrap();
    assert_eq!(
        os.create_dir(&directory, 0o700).unwrap_err().kind(),
        ErrorKind::AlreadyExists
    );
    assert_eq!(
        os.create_dir(&root.path().join("a/b"), 0o700).unwrap_err().kind(),
        ErrorKind::NotFound
    );

    // Opening.
    assert_eq!(os.open(&path, OpenHow::Read).unwrap_err().kind(), ErrorKind::NotFound);
    let file = os.open(&path, PRIVATE).unwrap();
    assert_eq!(os.open(&path, PRIVATE).unwrap_err().kind(), ErrorKind::AlreadyExists);

    // Reading and writing.
    assert_eq!(os.write(&file, b"hello world").unwrap(), 11);
    assert_eq!(os.write_at(&file, b"J", 0).unwrap(), 1);
    os.truncate(&file, 5).unwrap();
    os.sync(&file).unwrap();
    for how in [OpenHow::Read, OpenHow::ReadNonBlocking, SHARED] {
        let reader = os.open(&path, how).unwrap();
        let mut buffer = [0; 16];
        assert_eq!(os.read(&reader, &mut buffer).unwrap(), 5, "{how:?}");
        assert_eq!(&buffer[..5], b"Jello");
        assert_eq!(os.read(&reader, &mut buffer).unwrap(), 0, "{how:?}");
    }

    // Describing.
    let info = os.metadata(&path).unwrap();
    assert_eq!((info.kind, info.size), (FileKind::Regular, 5));
    assert_eq!(os.file_metadata(&file).unwrap(), info);
    assert_eq!(os.symlink_metadata(&path).unwrap(), info);
    assert_eq!(info.owner, os.effective_user());
    assert_eq!(os.metadata(&directory).unwrap().kind, FileKind::Directory);
    assert_eq!(os.read_dir(&directory).unwrap(), ["file"]);
    assert_eq!(os.read_dir(&path).unwrap_err().kind(), ErrorKind::NotADirectory);

    // Locking.
    os.lock_exclusive(&file).unwrap();
    let other = os.open(&path, SHARED).unwrap();
    assert_eq!(os.try_lock_exclusive(&other).unwrap_err().kind(), ErrorKind::WouldBlock);
    assert_eq!(os.try_lock_shared(&other).unwrap_err().kind(), ErrorKind::WouldBlock);
    drop(file);
    // One lock per open file: Windows does not turn one kind into the other.
    os.try_lock_shared(&other).unwrap();
    drop(other);
    let last = os.open(&path, SHARED).unwrap();
    os.try_lock_exclusive(&last).unwrap();
    drop(last);

    // Moving and removing.
    let moved = root.path().join("moved");
    fs::write(&moved, "replaced").unwrap();
    os.rename(&path, &moved).unwrap();
    assert_eq!(fs::read(&moved).unwrap(), b"Jello");
    os.remove_file(&moved).unwrap();
    assert_eq!(os.remove_file(&moved).unwrap_err().kind(), ErrorKind::NotFound);

    let (mut first, mut second) = ([0; 16], [0; 16]);
    os.random(&mut first).unwrap();
    os.random(&mut second).unwrap();
    assert_ne!(first, second);

    // The tests just wrote to it.
    assert!(!os.is_read_only_volume(root.path()).unwrap());

    // Nobody knows which one it is, but it holds the folder.
    let volume = os.volume(root.path()).unwrap();
    assert!(volume.mount_point.is_dir() && !volume.ignores_ownership, "{volume:?}");
    assert_eq!(os.volume(&volume.mount_point).unwrap(), volume);
    let missing = os.volume(&root.path().join("none")).unwrap_err();
    assert_eq!(missing.kind(), ErrorKind::NotFound);

    on_this_system(os, root.path());
}

#[cfg(unix)]
fn on_this_system(os: &dyn Os, root: &Path) {
    let path = root.join("modes");
    let file = os.open(&path, PRIVATE).unwrap();
    assert_eq!(os.metadata(&path).unwrap().mode, 0o600);
    assert_eq!(
        os.check_executable(&path).unwrap_err().kind(),
        ErrorKind::PermissionDenied
    );
    os.set_mode(&path, 0o755).unwrap();
    assert_eq!(os.metadata(&path).unwrap().mode, 0o755);
    os.check_executable(&path).unwrap();
    os.set_file_mode(&file, 0o640).unwrap();
    assert_eq!(os.metadata(&path).unwrap().mode, 0o640);

    let link = root.join("link");
    std::os::unix::fs::symlink(&path, &link).unwrap();
    assert_eq!(os.symlink_metadata(&link).unwrap().kind, FileKind::Symlink);
    assert_eq!(os.metadata(&link).unwrap().kind, FileKind::Regular);
    assert_eq!(os.metadata(Path::new("/dev/null")).unwrap().kind, FileKind::Other);

    let space = os.disk_space(root).unwrap();
    assert!(0 < space.available && space.available <= space.total, "{space:?}");
    assert_eq!(
        os.disk_space(&root.join("none")).unwrap_err().kind(),
        ErrorKind::NotFound
    );
}

#[cfg(windows)]
fn on_this_system(os: &dyn Os, root: &Path) {
    let path = root.join("modes");
    let file = os.open(&path, PRIVATE).unwrap();
    os.set_mode(&path, 0o755).unwrap();
    os.set_file_mode(&file, 0o640).unwrap();
    assert_eq!(os.metadata(&path).unwrap().mode, 0);

    // Needs the developer mode or an administrator, as on the CI runners.
    let link = root.join("link");
    std::os::windows::fs::symlink_file(&path, &link).unwrap();
    assert_eq!(os.symlink_metadata(&link).unwrap().kind, FileKind::Symlink);
    assert_eq!(os.metadata(&link).unwrap().kind, FileKind::Regular);

    os.check_executable(&path).unwrap();

    let space = os.disk_space(root).unwrap();
    assert!(0 < space.available && space.available <= space.total, "{space:?}");
    assert_eq!(
        os.disk_space(&root.join("none")).unwrap_err().kind(),
        ErrorKind::NotFound
    );
}

#[test]
fn the_real_machine_conforms() {
    conforms(&SystemOs);
}

#[test]
fn the_faulty_machine_without_faults_conforms() {
    conforms(&FaultyOs::new());
}

/// Every call can be made to fail, once, and then works again.
#[test]
fn each_call_fails_when_planned_and_only_then() {
    let root = tempdir().unwrap();
    let path = root.path().join("file");
    fs::write(&path, "content").unwrap();
    let new = root.path().join("new");
    let os = FaultyOs::new();
    let file = os.open(&path, SHARED).unwrap();
    let mut buffer = [0; 4];
    let locks = tempdir().unwrap();
    let lock_files = ["1", "2", "3"].map(|name| SystemOs.open(&locks.path().join(name), SHARED).unwrap());

    macro_rules! fails_once {
        ($($call:ident => $made:expr;)*) => {$(
            os.fail(Call::$call, 1, ErrorKind::StorageFull);
            assert_eq!($made.unwrap_err().kind(), ErrorKind::StorageFull, "{:?}", Call::$call);
            assert!($made.is_ok(), "{:?}", Call::$call);
        )*};
    }
    fails_once! {
        Open => os.open(&path, OpenHow::Read);
        Read => os.read(&file, &mut buffer);
        Write => os.write(&file, b"x");
        WriteAt => os.write_at(&file, b"x", 0);
        Truncate => os.truncate(&file, 1);
        Sync => os.sync(&file);
        CreateDir => os.create_dir(&new, 0o700);
        ReadDir => os.read_dir(root.path());
        SetMode => os.set_mode(&path, 0o700);
        SetFileMode => os.set_file_mode(&file, 0o700);
        Metadata => os.metadata(&path);
        SymlinkMetadata => os.symlink_metadata(&path);
        FileMetadata => os.file_metadata(&file);
        CheckExecutable => os.check_executable(&path);
        LockExclusive => os.lock_exclusive(&lock_files[0]);
        TryLockExclusive => os.try_lock_exclusive(&lock_files[1]);
        TryLockShared => os.try_lock_shared(&lock_files[2]);
        IsReadOnlyVolume => os.is_read_only_volume(root.path());
        Volume => os.volume(root.path());
        Random => os.random(&mut buffer);
        Rename => os.rename(&path, &root.path().join("moved"));
        RemoveFile => os.remove_file(&root.path().join("moved"));
    }
    os.fail(Call::DiskSpace, 1, ErrorKind::StorageFull);
    assert_eq!(os.disk_space(root.path()).unwrap_err().kind(), ErrorKind::StorageFull);
}

#[test]
fn the_nth_call_counts_from_the_plan_and_only_its_own_kind() {
    let root = tempdir().unwrap();
    let os = FaultyOs::new();
    os.metadata(root.path()).unwrap();
    os.fail(Call::Metadata, 2, ErrorKind::PermissionDenied);

    os.metadata(root.path()).unwrap();
    os.symlink_metadata(root.path()).unwrap();
    assert_eq!(
        os.metadata(root.path()).unwrap_err().kind(),
        ErrorKind::PermissionDenied
    );
    os.metadata(root.path()).unwrap();

    assert_eq!(os.count(Call::Metadata), 4);
}

#[test]
fn a_planned_action_runs_before_its_call_and_may_use_the_machine() {
    let root = tempdir().unwrap();
    let path = root.path().join("file");
    let os = Arc::new(FaultyOs::new());
    let (inner, target) = (Arc::clone(&os), path.clone());
    os.before(Call::Open, 1, move || drop(inner.open(&target, PRIVATE).unwrap()));

    os.open(&path, OpenHow::Read).unwrap();

    assert_eq!(os.count(Call::Open), 2);
}

#[test]
fn calls_are_recorded_in_order_with_their_first_path() {
    let root = tempdir().unwrap();
    let (from, to) = (root.path().join("from"), root.path().join("to"));
    fs::write(&from, "").unwrap();
    let os = FaultyOs::new();

    os.rename(&from, &to).unwrap();
    os.random(&mut [0; 1]).unwrap();

    let expected = [
        Recorded {
            call: Call::Rename,
            path: Some(from),
        },
        Recorded {
            call: Call::Random,
            path: None,
        },
    ];
    assert_eq!(os.calls(), expected);
    assert_eq!(format!("{os:?}"), format!("FaultyOs {{ calls: {expected:?}, .. }}"));
}

#[test]
fn users_owners_and_transfer_sizes_can_be_set() {
    let root = tempdir().unwrap();
    let os = FaultyOs::new();
    let file = os.open(&root.path().join("file"), SHARED).unwrap();
    os.act_as(501);
    os.report_owner(502);
    os.limit_transfers(2);
    os.report_read_only_volumes();
    let volume = Volume {
        mount_point: "/Volumes/Storage".into(),
        ignores_ownership: true,
    };
    os.report_volume(volume.clone());
    assert_eq!(os.volume(root.path()).unwrap(), volume);

    assert!(os.is_read_only_volume(root.path()).unwrap());
    assert_eq!(os.effective_user(), 501);
    assert_eq!(os.metadata(root.path()).unwrap().owner, 502);
    assert_eq!(os.file_metadata(&file).unwrap().owner, 502);
    assert_eq!(os.write(&file, b"abc").unwrap(), 2);
    assert_eq!(os.write_at(&file, b"wxyz", 0).unwrap(), 2);
    let reader = os.open(&root.path().join("file"), OpenHow::Read).unwrap();
    let mut buffer = [0; 4];
    assert_eq!(os.read(&reader, &mut buffer).unwrap(), 2);
    assert_eq!(&buffer, b"wx\0\0");
}

#[test]
fn a_folder_can_stand_for_the_whole_disk() {
    let root = tempdir().unwrap();
    let os = FaultyOs::new();
    os.serve_below(root.path());
    os.create_dir(Path::new("/private"), 0o700).unwrap();
    assert!(root.path().join("private").is_dir());
    assert!(os.metadata(&root.path().join("private")).is_ok());
}

#[test]
fn a_fault_can_be_for_one_file() {
    let root = tempdir().unwrap();
    let at = |name: &str| root.path().join(name);
    let os = FaultyOs::new();
    os.fail_for(&at("file"), Call::Open, 2, ErrorKind::StorageFull);
    let made = at("made");
    let note = made.clone();
    os.before_for(&at("file"), Call::Open, 1, move || fs::write(note, "").unwrap());
    os.open(&at("other"), SHARED).unwrap();
    os.open(&at(".other.1.tmp"), SHARED).unwrap();
    os.open(&at(".file.1"), SHARED).unwrap();
    assert!(!made.exists());
    os.open(&at(".file.1.tmp"), SHARED).unwrap();
    assert!(made.exists());
    assert_eq!(os.open(&at("file"), SHARED).unwrap_err().kind(), ErrorKind::StorageFull);

    // A path without a name is no file.
    os.fail_for(&at("file"), Call::Metadata, 1, ErrorKind::StorageFull);
    os.metadata(Path::new("/")).unwrap();
}
