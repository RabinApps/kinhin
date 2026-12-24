//! Private files and directories: `Paths.createPrivateDirectory`, `requireTrustedOwner` and `writePrivateFile` in Swift.
#![cfg(test)]

use std::fs;
use std::io::ErrorKind;
use std::path::Path;

use kinhin_core::Error;
#[cfg(unix)]
use kinhin_core::os::Os;
use kinhin_core::os::SystemOs;
use kinhin_core::private_file::{
    create_private_directory, is_trusted_owner, require_trusted_owner, write_private_file,
};
use kinhin_testkit::os::{Call, FaultyOs, Recorded};
use tempfile::tempdir;

fn names(directory: &Path) -> Vec<String> {
    let mut names: Vec<_> = fs::read_dir(directory)
        .unwrap()
        .map(|entry| entry.unwrap().file_name().into_string().unwrap())
        .collect();
    names.sort();
    names
}

fn os_error(result: Result<(), Error>) -> ErrorKind {
    match result {
        Err(Error::Os(error)) => error.kind(),
        other => panic!("expected a refused call, got {other:?}"),
    }
}

#[cfg(unix)]
fn mode(path: &Path) -> u32 {
    SystemOs.symlink_metadata(path).unwrap().mode
}

// MARK: directories

#[cfg(unix)]
#[test]
fn every_directory_it_creates_is_owner_only_from_the_start() {
    let root = tempdir().unwrap();
    let os = FaultyOs::new();
    let logs = root.path().join("Kinhin/logs");

    create_private_directory(&os, &logs).unwrap();

    assert_eq!(mode(&logs), 0o700);
    assert_eq!(mode(&root.path().join("Kinhin")), 0o700);
    assert_eq!(os.count(Call::SetMode), 0, "no moment at which it was open to others");
}

#[cfg(unix)]
#[test]
fn an_existing_directory_keeps_its_mode() {
    let root = tempdir().unwrap();
    SystemOs.set_mode(root.path(), 0o755).unwrap();

    create_private_directory(&SystemOs, root.path()).unwrap();

    assert_eq!(mode(root.path()), 0o755);
}

#[test]
fn a_directory_that_another_process_makes_first_is_used() {
    let root = tempdir().unwrap();
    let state = root.path().join("state");
    let os = FaultyOs::new();
    let rival = state.clone();
    os.before(Call::CreateDir, 1, move || fs::create_dir(rival).unwrap());

    create_private_directory(&os, &state).unwrap();

    assert!(state.is_dir());
}

#[test]
fn a_file_where_the_directory_should_be_is_refused_and_untouched() {
    let root = tempdir().unwrap();
    let state = root.path().join("state");
    fs::write(&state, "not a directory").unwrap();

    assert_eq!(
        os_error(create_private_directory(&SystemOs, &state)),
        ErrorKind::AlreadyExists
    );
    assert!(create_private_directory(&SystemOs, &state.join("tasks")).is_err());

    assert_eq!(fs::read_to_string(&state).unwrap(), "not a directory");
    assert_eq!(names(root.path()), ["state"]);
}

#[test]
fn a_refused_mkdir_is_reported_and_stops_at_that_directory() {
    let root = tempdir().unwrap();
    let os = FaultyOs::new();
    os.fail(Call::CreateDir, 1, ErrorKind::StorageFull);

    let result = create_private_directory(&os, &root.path().join("Kinhin/logs"));

    assert_eq!(os_error(result), ErrorKind::StorageFull);
    assert_eq!(names(root.path()), [""; 0]);
}

#[test]
fn an_empty_path_is_refused() {
    assert_eq!(
        os_error(create_private_directory(&SystemOs, Path::new(""))),
        ErrorKind::NotFound
    );
}

// MARK: owners

#[test]
fn owner_policy() {
    assert!(is_trusted_owner(501, 501));
    assert!(
        is_trusted_owner(0, 501),
        "a root-owned location is managed by the system"
    );
    assert!(!is_trusted_owner(502, 501), "another user's directory is not private");
    assert!(is_trusted_owner(502, 0), "root may use a mounted volume of any owner");
}

#[test]
fn a_directory_of_another_user_is_refused_before_anything_is_written() {
    let root = tempdir().unwrap();
    let os = FaultyOs::new();
    os.act_as(501);
    os.report_owner(502);

    let error = write_private_file(&os, b"secret", &root.path().join("token.json")).unwrap_err();

    assert!(matches!(error, Error::UntrustedOwner { uid: 502 }));
    assert_eq!(
        error.to_string(),
        "a private directory belongs to another user (uid 502); not using it"
    );
    assert_eq!(names(root.path()), [""; 0]);
    assert!(matches!(
        create_private_directory(&os, root.path()),
        Err(Error::UntrustedOwner { uid: 502 })
    ));
}

#[test]
fn only_a_directory_can_have_a_trusted_owner() {
    let root = tempdir().unwrap();
    let file = root.path().join("file");
    fs::write(&file, "").unwrap();

    require_trusted_owner(&SystemOs, root.path()).unwrap();
    let error = require_trusted_owner(&SystemOs, &file).unwrap_err();

    assert!(matches!(error, Error::NotADirectory));
    assert_eq!(error.to_string(), "not a directory");
    assert_eq!(
        os_error(require_trusted_owner(&SystemOs, &root.path().join("none"))),
        ErrorKind::NotFound
    );
}

// MARK: files

#[cfg(unix)]
#[test]
fn a_private_file_is_owner_only_and_leaves_nothing_else() {
    let root = tempdir().unwrap();
    let file = root.path().join("state.json");
    fs::write(&file, "old").unwrap();
    SystemOs.set_mode(&file, 0o644).unwrap();

    write_private_file(&SystemOs, b"new", &file).unwrap();

    assert_eq!(fs::read_to_string(&file).unwrap(), "new");
    assert_eq!(mode(&file), 0o600);
    assert_eq!(names(root.path()), ["state.json"]);
}

#[cfg(unix)]
#[test]
fn the_temporary_file_is_owner_only_before_it_holds_anything() {
    let root = tempdir().unwrap();
    let os = FaultyOs::new();
    let directory = root.path().to_path_buf();
    os.before(Call::SetFileMode, 1, move || {
        let names = names(&directory);
        assert_eq!(names.len(), 1);
        let info = SystemOs.metadata(&directory.join(&names[0])).unwrap();
        assert_eq!((info.mode & 0o077, info.size), (0, 0));
    });

    write_private_file(&os, b"secret", &root.path().join("token.json")).unwrap();
}

#[test]
fn the_temporary_name_is_hidden_and_ends_in_a_uuid() {
    let root = tempdir().unwrap();
    let os = FaultyOs::new();

    write_private_file(&os, b"x", &root.path().join("fleet.json")).unwrap();

    let opened: Vec<_> = os
        .calls()
        .into_iter()
        .filter(|recorded| recorded.call == Call::Open)
        .collect();
    let [Recorded { path: Some(path), .. }] = opened.as_slice() else {
        panic!("one open, got {opened:?}")
    };
    assert_eq!(path.parent(), Some(root.path()));
    let name = path.file_name().unwrap().to_str().unwrap();
    let uuid = name.strip_prefix(".fleet.json.").unwrap().strip_suffix(".tmp").unwrap();
    let parts: Vec<_> = uuid.split('-').map(str::len).collect();
    assert_eq!(parts, [8, 4, 4, 4, 12]);
    assert!(
        uuid.chars()
            .all(|c| c == '-' || c.is_ascii_digit() || ('A'..='F').contains(&c)),
        "{uuid}"
    );
}

#[test]
fn many_writes_never_touch_a_planted_file_with_the_same_prefix() {
    let root = tempdir().unwrap();
    let planted = root.path().join(".state.json.planted.tmp");
    fs::write(&planted, "planted").unwrap();
    let file = root.path().join("state.json");

    for index in 0..20 {
        write_private_file(&SystemOs, index.to_string().as_bytes(), &file).unwrap();
    }

    assert_eq!(fs::read_to_string(&planted).unwrap(), "planted");
    assert_eq!(fs::read_to_string(&file).unwrap(), "19");
    assert_eq!(names(root.path()), [".state.json.planted.tmp", "state.json"]);
}

#[cfg(unix)]
#[test]
fn a_link_at_the_path_is_replaced_and_its_target_kept() {
    let root = tempdir().unwrap();
    let victim = root.path().join("victim.txt");
    fs::write(&victim, "precious").unwrap();
    let file = root.path().join("state.json");
    std::os::unix::fs::symlink(&victim, &file).unwrap();

    write_private_file(&SystemOs, b"new", &file).unwrap();

    assert_eq!(fs::read_to_string(&victim).unwrap(), "precious");
    assert_eq!(fs::read_to_string(&file).unwrap(), "new");
    assert!(!file.is_symlink());
}

#[cfg(unix)]
#[test]
fn a_directory_behind_a_link_is_used() {
    let root = tempdir().unwrap();
    let real = root.path().join("real");
    fs::create_dir(&real).unwrap();
    let link = root.path().join("link");
    std::os::unix::fs::symlink(&real, &link).unwrap();

    write_private_file(&SystemOs, b"ok", &link.join("a.json")).unwrap();

    assert_eq!(fs::read_to_string(real.join("a.json")).unwrap(), "ok");
}

#[test]
fn a_directory_at_the_path_is_kept_and_no_temporary_file_stays() {
    let root = tempdir().unwrap();
    let file = root.path().join("state.json");
    fs::create_dir_all(file.join("inner")).unwrap();

    let error = write_private_file(&SystemOs, b"x", &file).unwrap_err();

    assert!(matches!(error, Error::NotWritten { leftover: None, .. }), "{error:?}");
    assert_eq!(names(root.path()), ["state.json"]);
    assert!(file.join("inner").is_dir());
}

#[test]
fn a_path_without_a_file_name_is_refused() {
    let root = tempdir().unwrap();

    let error = write_private_file(&SystemOs, b"x", &root.path().join("..")).unwrap_err();

    assert!(matches!(error, Error::NoFileName));
    assert_eq!(error.to_string(), "the path has no file name");
}

#[test]
fn a_write_in_small_and_interrupted_steps_is_complete() {
    let root = tempdir().unwrap();
    let file = root.path().join("state.json");
    let os = FaultyOs::new();
    os.limit_transfers(3);
    os.fail(Call::Write, 2, ErrorKind::Interrupted);

    write_private_file(&os, b"0123456789", &file).unwrap();

    assert_eq!(fs::read_to_string(&file).unwrap(), "0123456789");
    assert_eq!(os.count(Call::Write), 5);
}

#[test]
fn a_disk_that_takes_nothing_is_an_error_and_not_an_endless_loop() {
    let root = tempdir().unwrap();
    let os = FaultyOs::new();
    os.limit_transfers(0);

    let error = write_private_file(&os, b"x", &root.path().join("state.json")).unwrap_err();

    assert!(
        matches!(&error, Error::NotWritten { source, .. } if source.kind() == ErrorKind::WriteZero),
        "{error:?}"
    );
    assert_eq!(names(root.path()), [""; 0]);
}

/// Before the temporary file exists there is nothing to clean up.
#[test]
fn a_failure_before_the_temporary_file_changes_nothing() {
    for call in [Call::Metadata, Call::Random, Call::Open] {
        let root = tempdir().unwrap();
        let file = root.path().join("state.json");
        fs::write(&file, "old").unwrap();
        let os = FaultyOs::new();
        os.fail(call, 1, ErrorKind::PermissionDenied);

        assert_eq!(
            os_error(write_private_file(&os, b"new", &file)),
            ErrorKind::PermissionDenied,
            "{call:?}"
        );

        assert_eq!(fs::read_to_string(&file).unwrap(), "old", "{call:?}");
        assert_eq!(names(root.path()), ["state.json"], "{call:?}");
        assert_eq!(os.count(Call::RemoveFile), 0, "{call:?}");
    }
}

/// After that, every failure removes it and keeps the old content.
#[test]
fn a_failure_after_the_temporary_file_removes_it() {
    for call in [Call::SetFileMode, Call::Write, Call::Rename] {
        let root = tempdir().unwrap();
        let file = root.path().join("state.json");
        fs::write(&file, "old").unwrap();
        let os = FaultyOs::new();
        os.fail(call, 1, ErrorKind::StorageFull);

        let error = write_private_file(&os, b"new", &file).unwrap_err();

        assert_eq!(error.to_string(), "no storage space", "{call:?}");
        assert!(
            matches!(&error, Error::NotWritten { source, leftover: None } if source.kind() == ErrorKind::StorageFull),
            "{call:?}: {error:?}"
        );
        assert_eq!(fs::read_to_string(&file).unwrap(), "old", "{call:?}");
        assert_eq!(names(root.path()), ["state.json"], "{call:?}");
    }
}

#[test]
fn a_temporary_file_that_cannot_be_removed_is_reported_with_the_first_error() {
    let root = tempdir().unwrap();
    let file = root.path().join("state.json");
    fs::write(&file, "old").unwrap();
    let os = FaultyOs::new();
    os.fail(Call::Write, 1, ErrorKind::StorageFull);
    os.fail(Call::RemoveFile, 1, ErrorKind::PermissionDenied);

    let error = write_private_file(&os, b"new", &file).unwrap_err();

    let Error::NotWritten {
        source,
        leftover: Some(leftover),
    } = error
    else {
        panic!("{error:?}")
    };
    assert_eq!(
        (source.kind(), leftover.kind()),
        (ErrorKind::StorageFull, ErrorKind::PermissionDenied)
    );
    assert_eq!(fs::read_to_string(&file).unwrap(), "old");
    assert_eq!(names(root.path()).len(), 2);
}
