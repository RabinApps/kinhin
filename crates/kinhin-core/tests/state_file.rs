//! State files are read with whatever a bug or an attacker left on disk: `StateFile` in Swift.
#![cfg(test)]

use std::fs::{self, File};
use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::string::FromUtf8Error;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use kinhin_core::Error;
use kinhin_core::os::{FileKind, Os, SystemOs};
use kinhin_core::state_file::{Corrupt, Load, MAX_BYTES, Unreadable, load, read_bounded, set_aside};
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::tempdir;

/// 2025-12-24 10:20:30 UTC.
fn now() -> SystemTime {
    UNIX_EPOCH + Duration::from_secs(1_766_571_630)
}

const SUFFIX: &str = ".corrupt-20251224T102030Z";

fn load_text(os: &dyn Os, file: &Path, max_bytes: u64) -> Load<String, FromUtf8Error> {
    load(os, file, now(), max_bytes, |bytes| String::from_utf8(bytes.to_vec()))
}

fn corrupt(loaded: Load<String, FromUtf8Error>) -> Corrupt<FromUtf8Error> {
    match loaded {
        Load::Corrupt(corrupt) => corrupt,
        other => panic!("expected a corrupt file, got {other:?}"),
    }
}

fn entries(directory: &Path) -> usize {
    fs::read_dir(directory).unwrap().count()
}

#[test]
fn a_missing_file_is_just_missing() {
    let root = tempdir().unwrap();

    assert!(matches!(
        load_text(&SystemOs, &root.path().join("nothing.json"), MAX_BYTES),
        Load::Missing
    ));
    assert_eq!(entries(root.path()), 0);
}

#[test]
fn a_file_at_the_limit_loads_and_one_byte_more_does_not() {
    let root = tempdir().unwrap();
    let file = root.path().join("state.json");
    fs::write(&file, "a".repeat(1000)).unwrap();
    assert!(matches!(load_text(&SystemOs, &file, 1000), Load::Loaded(text) if text.len() == 1000));

    fs::write(&file, "a".repeat(1001)).unwrap();
    let corrupt = corrupt(load_text(&SystemOs, &file, 1000));

    assert!(matches!(
        corrupt.reason,
        Unreadable::Read(Error::TooLarge {
            size: 1001,
            limit: 1000
        })
    ));
    assert_eq!(corrupt.reason.to_string(), "1001 bytes is over the 1000-byte limit");
}

#[test]
fn a_huge_sparse_file_is_set_aside_without_being_read() {
    let root = tempdir().unwrap();
    let file = root.path().join("fleet.json");
    File::create(&file).unwrap().set_len(MAX_BYTES + 1).unwrap();
    let os = FaultyOs::new();

    let corrupt = corrupt(load_text(&os, &file, MAX_BYTES));

    assert_eq!(corrupt.kept_at, root.path().join(format!("fleet.json{SUFFIX}")));
    assert!(!file.exists());
    assert_eq!(entries(root.path()), 1);
    assert_eq!(os.count(Call::Read), 0);
}

#[test]
fn a_file_that_grows_while_it_is_read_is_refused() {
    let root = tempdir().unwrap();
    let file = root.path().join("fleet.json");
    fs::write(&file, "small").unwrap();
    let os = FaultyOs::new();
    let growing = file.clone();
    os.before(Call::Read, 1, move || fs::write(growing, "a".repeat(5000)).unwrap());

    let error = read_bounded(&os, &file, 1000).unwrap_err();

    assert!(matches!(error, Error::GrewPastLimit { limit: 1000 }));
    assert_eq!(error.to_string(), "grew past the 1000-byte limit");
}

#[test]
fn undecodable_bytes_are_kept_and_the_log_line_says_where() {
    let root = tempdir().unwrap();
    let file = root.path().join("fleet.json");
    fs::write(&file, b"\xFF\xFE").unwrap();

    let corrupt = corrupt(load_text(&SystemOs, &file, MAX_BYTES));

    let kept = root.path().join(format!("fleet.json{SUFFIX}"));
    assert_eq!(fs::read(&kept).unwrap(), b"\xFF\xFE");
    assert!(!file.exists());
    assert!(corrupt.not_moved.is_none());
    assert!(matches!(corrupt.reason, Unreadable::Decode(_)));
    assert_eq!(
        corrupt.to_string(),
        format!(
            "could not read {} (invalid utf-8 sequence of 1 bytes from index 0); starting empty, unreadable copy kept at {}",
            file.display(),
            kept.display()
        )
    );
}

#[test]
fn a_second_and_third_corrupt_file_in_one_second_get_their_own_names() {
    let root = tempdir().unwrap();
    let file = root.path().join("fleet.json");
    let kept: Vec<PathBuf> = ["one", "two", "three"]
        .iter()
        .map(|content| {
            fs::write(&file, content).unwrap();
            set_aside(&SystemOs, &file, now()).unwrap()
        })
        .collect();

    let expected = ["", "-2", "-3"].map(|suffix| root.path().join(format!("fleet.json{SUFFIX}{suffix}")));
    assert_eq!(kept, expected);
    let contents: Vec<_> = kept.iter().map(|path| fs::read_to_string(path).unwrap()).collect();
    assert_eq!(contents, ["one", "two", "three"]);
}

#[test]
fn a_file_that_cannot_be_moved_stays_and_the_failure_is_reported() {
    let root = tempdir().unwrap();
    let file = root.path().join("fleet.json");
    fs::write(&file, b"\xFF").unwrap();
    let os = FaultyOs::new();
    os.fail(Call::Rename, 1, ErrorKind::PermissionDenied);

    let corrupt = corrupt(load_text(&os, &file, MAX_BYTES));

    assert_eq!(corrupt.kept_at, file);
    assert_eq!(
        corrupt.not_moved.unwrap().to_string(),
        format!("moving unreadable {} aside failed: permission denied", file.display())
    );
    assert_eq!(fs::read(&file).unwrap(), b"\xFF");
    assert_eq!(entries(root.path()), 1);
}

#[test]
fn a_refused_call_is_the_reason_and_the_content_is_kept() {
    for call in [Call::Open, Call::FileMetadata, Call::Read] {
        let root = tempdir().unwrap();
        let file = root.path().join("fleet.json");
        fs::write(&file, "content").unwrap();
        let os = FaultyOs::new();
        os.fail(call, 1, ErrorKind::PermissionDenied);

        let corrupt = corrupt(load_text(&os, &file, MAX_BYTES));

        assert!(
            matches!(&corrupt.reason, Unreadable::Read(Error::Os(error)) if error.kind() == ErrorKind::PermissionDenied),
            "{call:?}: {:?}",
            corrupt.reason
        );
        assert_eq!(fs::read_to_string(&corrupt.kept_at).unwrap(), "content", "{call:?}");
        assert!(!file.exists(), "{call:?}");
    }
}

#[test]
fn an_interrupted_read_in_small_steps_is_complete() {
    let root = tempdir().unwrap();
    let file = root.path().join("fleet.json");
    fs::write(&file, "0123456789").unwrap();
    let os = FaultyOs::new();
    os.limit_transfers(3);
    os.fail(Call::Read, 2, ErrorKind::Interrupted);

    assert_eq!(read_bounded(&os, &file, 10).unwrap(), b"0123456789");
}

/// Swift reads any failure to look at the entry as "no state", and so must this.
#[test]
fn an_entry_that_cannot_be_looked_at_reads_as_missing() {
    let root = tempdir().unwrap();
    let file = root.path().join("fleet.json");
    fs::write(&file, "content").unwrap();
    let os = FaultyOs::new();
    os.fail(Call::SymlinkMetadata, 1, ErrorKind::PermissionDenied);

    assert!(matches!(load_text(&os, &file, MAX_BYTES), Load::Missing));
    assert_eq!(fs::read_to_string(&file).unwrap(), "content");
}

#[test]
fn what_is_not_a_regular_file_is_set_aside() {
    let root = tempdir().unwrap();
    let file = root.path().join("fleet.json");
    fs::write(&file, "content").unwrap();
    let os = FaultyOs::new();
    os.report_open_as(FileKind::Other);

    let corrupt = corrupt(load_text(&os, &file, MAX_BYTES));

    assert!(matches!(corrupt.reason, Unreadable::Read(Error::NotARegularFile)));
    assert!(!file.exists());
}

#[cfg(unix)]
mod special_files {
    use std::os::unix::fs::symlink;
    use std::process::Command;

    use super::*;

    #[test]
    fn a_fifo_does_not_block_and_is_set_aside() {
        let root = tempdir().unwrap();
        let file = root.path().join("tasks.json");
        assert!(Command::new("mkfifo").arg(&file).status().unwrap().success());

        let corrupt = corrupt(load_text(&SystemOs, &file, MAX_BYTES));

        assert_eq!(corrupt.reason.to_string(), "not a regular file");
        assert!(!file.exists());
        assert_eq!(entries(root.path()), 1);
    }

    #[test]
    fn a_link_to_a_device_is_not_read_for_ever() {
        let root = tempdir().unwrap();
        let file = root.path().join("fleet.json");
        symlink("/dev/zero", &file).unwrap();

        let corrupt = corrupt(load_text(&SystemOs, &file, MAX_BYTES));

        assert!(matches!(corrupt.reason, Unreadable::Read(Error::NotARegularFile)));
        assert!(corrupt.kept_at.is_symlink());
    }

    #[test]
    fn a_link_that_leads_nowhere_is_set_aside_and_not_taken_for_no_state() {
        let root = tempdir().unwrap();
        let file = root.path().join("fleet.json");
        symlink(root.path().join("gone"), &file).unwrap();

        let corrupt = corrupt(load_text(&SystemOs, &file, MAX_BYTES));

        assert!(corrupt.kept_at.is_symlink());
        assert!(!file.is_symlink());
    }

    #[test]
    fn a_link_that_leads_nowhere_is_not_replaced_by_the_copy() {
        let root = tempdir().unwrap();
        let file = root.path().join("fleet.json");
        fs::write(&file, "content").unwrap();
        let taken = root.path().join(format!("fleet.json{SUFFIX}"));
        symlink(root.path().join("gone"), &taken).unwrap();

        let kept = set_aside(&SystemOs, &file, now()).unwrap();

        assert_eq!(kept, root.path().join(format!("fleet.json{SUFFIX}-2")));
        assert!(taken.is_symlink());
    }
}
