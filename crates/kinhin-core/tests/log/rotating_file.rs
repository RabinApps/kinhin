//! `RotatingLogFileTests` in Swift, and every step of a rotation that can fail.

use std::fs;
use std::io::ErrorKind;
use std::path::PathBuf;
use std::sync::Arc;

use kinhin_core::Error;
use kinhin_core::log::RotatingLogFile;
use kinhin_core::os::{FileKind, SystemOs};
use kinhin_testkit::os::{Call, FaultyOs};
use tempfile::{TempDir, tempdir};

use super::read;

struct Fixture {
    directory: TempDir,
    os: Arc<FaultyOs>,
}

impl Fixture {
    fn new() -> Self {
        Self {
            directory: tempdir().unwrap(),
            os: Arc::new(FaultyOs::new()),
        }
    }

    fn path(&self, name: &str) -> PathBuf {
        self.directory.path().join(name)
    }

    fn open(&self, max_bytes: u64, keep: u32) -> RotatingLogFile {
        self.try_open(max_bytes, keep).unwrap()
    }

    fn try_open(&self, max_bytes: u64, keep: u32) -> Result<RotatingLogFile, Error> {
        RotatingLogFile::open(self.os.clone(), self.path("kinhin.log"), max_bytes, keep)
    }

    /// Every file and what is in it, by name.
    fn files(&self) -> Vec<(String, String)> {
        let mut files: Vec<_> = fs::read_dir(self.directory.path())
            .unwrap()
            .map(|entry| entry.unwrap())
            .map(|entry| (entry.file_name().into_string().unwrap(), read(&entry.path())))
            .collect();
        files.sort();
        files
    }
}

fn named(files: &[(&str, &str)]) -> Vec<(String, String)> {
    files
        .iter()
        .map(|(name, content)| ((*name).to_owned(), (*content).to_owned()))
        .collect()
}

fn os_error(result: Result<(), Error>) -> ErrorKind {
    match result {
        Err(Error::Os(error)) => error.kind(),
        other => panic!("expected a refused call, got {other:?}"),
    }
}

/// `testAppendsWithoutRotatingUnderTheCap`, `testRotatesWhenTheCapIsExceeded`,
/// `testKeepsOnlyTheConfiguredNumberOfArchives`, `testSingleLineLargerThanTheCapIsStillWritten`
#[test]
fn a_full_file_makes_way_for_a_new_one() {
    for (max_bytes, keep, lines, expected) in [
        (8, 2, &["one\n", "two\n"][..], &[("kinhin.log", "one\ntwo\n")][..]),
        (
            10,
            2,
            &["aaaaaa\n", "bbbbbb\n"],
            &[("kinhin.log", "bbbbbb\n"), ("kinhin.log.1", "aaaaaa\n")],
        ),
        (
            5,
            2,
            &["first\n", "second\n", "third\n", "fourth\n"],
            &[
                ("kinhin.log", "fourth\n"),
                ("kinhin.log.1", "third\n"),
                ("kinhin.log.2", "second\n"),
            ],
        ),
        (
            4,
            1,
            &["far longer than four bytes\n"],
            &[("kinhin.log", "far longer than four bytes\n")],
        ),
        // One older file is always kept.
        (1, 0, &["a\n", "b\n"], &[("kinhin.log", "b\n"), ("kinhin.log.1", "a\n")]),
    ] {
        let fixture = Fixture::new();
        let mut log = fixture.open(max_bytes, keep);
        for line in lines {
            log.append(line.as_bytes()).unwrap();
        }
        assert_eq!(fixture.files(), named(expected));
    }
}

/// `testResumesSizeFromAnExistingFile`
#[test]
fn what_is_in_the_file_already_counts() {
    let fixture = Fixture::new();
    fs::write(fixture.path("kinhin.log"), "existing existing\n").unwrap();

    fixture.open(20, 1).append(b"new\n").unwrap();

    assert_eq!(
        fixture.files(),
        named(&[("kinhin.log", "new\n"), ("kinhin.log.1", "existing existing\n")])
    );
}

/// `testOpenFailureThrowsInsteadOfBeingSwallowed`, and a machine that refuses a step of opening.
#[test]
fn a_file_that_cannot_be_opened_is_an_error() {
    let missing = tempdir().unwrap().path().join("nope/kinhin.log");
    let opened = RotatingLogFile::open(Arc::new(SystemOs), missing, 10, 1);
    assert_eq!(os_error(opened.map(drop)), ErrorKind::NotFound);

    for call in [Call::FileMetadata, Call::SetFileMode] {
        let fixture = Fixture::new();
        fixture.os.fail(call, 1, ErrorKind::PermissionDenied);
        assert_eq!(
            os_error(fixture.try_open(10, 1).map(drop)),
            ErrorKind::PermissionDenied,
            "{call:?}"
        );
    }
}

/// On Windows this is how a planted symbolic link is found.
#[test]
fn anything_but_a_regular_file_is_refused() {
    for kind in [FileKind::Symlink, FileKind::Directory, FileKind::Other] {
        let fixture = Fixture::new();
        fixture.os.report_open_as(kind);
        let opened = fixture.try_open(10, 1).map(drop);
        assert!(matches!(opened, Err(Error::NotARegularFile)), "{kind:?}: {opened:?}");
        assert_eq!(fixture.os.count(Call::SetFileMode), 0, "{kind:?} is left alone");
    }
}

/// `testSymlinkPlantedAtTheLogPathIsNotFollowed`
#[cfg(unix)]
#[test]
fn a_symbolic_link_at_the_path_is_not_followed() {
    let fixture = Fixture::new();
    let victim = fixture.path("victim.txt");
    fs::write(&victim, "precious\n").unwrap();
    set_mode(&victim, 0o644);
    std::os::unix::fs::symlink(&victim, fixture.path("kinhin.log")).unwrap();

    assert!(fixture.try_open(10, 1).is_err());

    assert_eq!(read(&victim), "precious\n");
    assert_eq!(mode(&victim), 0o644);
}

#[cfg(unix)]
#[test]
fn only_the_owner_can_read_a_log() {
    let fixture = Fixture::new();
    let old = fixture.path("kinhin.log");
    fs::write(&old, "from an older build\n").unwrap();
    set_mode(&old, 0o644);

    let mut log = fixture.open(1, 1);
    assert_eq!(mode(&old), 0o600, "tightened when it was opened");
    log.append(b"new\n").unwrap();
    assert_eq!(mode(&old), 0o600, "the file after a rotation");
}

#[cfg(unix)]
fn mode(path: &std::path::Path) -> u32 {
    kinhin_core::os::Os::metadata(&SystemOs, path).unwrap().mode
}

#[cfg(unix)]
fn set_mode(path: &std::path::Path, mode: u32) {
    kinhin_core::os::Os::set_mode(&SystemOs, path, mode).unwrap();
}

/// `testTwoWritersToOneFileDoNotOverwriteEachOther`
#[test]
fn two_writers_to_one_file_do_not_overwrite_each_other() {
    let fixture = Fixture::new();
    let mut first = fixture.open(100, 1);
    let mut second = fixture.open(100, 1);
    first.append(b"first-1\n").unwrap();
    second.append(b"second-1\n").unwrap();
    first.append(b"first-2\n").unwrap();
    assert_eq!(read(&fixture.path("kinhin.log")), "first-1\nsecond-1\nfirst-2\n");
}

// MARK: failures

/// `testLoggingRecoversWhenTheArchiveCannotBeRemoved`, `testLoggingRecoversWhenTheDirectoryIsReadOnlyDuringRotation`:
/// whichever step of the rotation fails, the live file is emptied, so the limit holds and the new line is written.
#[test]
fn a_rotation_that_fails_empties_the_file_and_goes_on() {
    for (call, nth) in [(Call::RemoveFile, 1), (Call::Rename, 1), (Call::Rename, 2)] {
        let fixture = Fixture::new();
        fs::write(fixture.path("kinhin.log.1"), "older\n").unwrap();
        let mut log = fixture.open(10, 2);
        log.append(b"aaaaaa\n").unwrap();

        fixture.os.fail(call, nth, ErrorKind::PermissionDenied);
        log.append(b"bbbbbb\n").unwrap();
        assert_eq!(read(&fixture.path("kinhin.log")), "bbbbbb\n", "{call:?} {nth}");

        log.append(b"cccccc\n").unwrap();
        assert_eq!(read(&fixture.path("kinhin.log")), "cccccc\n", "{call:?} {nth}");
        assert_eq!(
            read(&fixture.path("kinhin.log.1")),
            "bbbbbb\n",
            "the next rotation works"
        );
    }
}

#[test]
fn a_file_that_cannot_be_moved_or_emptied_grows_until_it_can() {
    let fixture = Fixture::new();
    let mut log = fixture.open(10, 1);
    log.append(b"aaaaaa\n").unwrap();

    fixture.os.fail(Call::Rename, 1, ErrorKind::PermissionDenied);
    fixture.os.fail(Call::Truncate, 1, ErrorKind::PermissionDenied);
    log.append(b"bbbbbb\n").unwrap();
    assert_eq!(fixture.files(), named(&[("kinhin.log", "aaaaaa\nbbbbbb\n")]));

    log.append(b"cccccc\n").unwrap();
    assert_eq!(
        fixture.files(),
        named(&[("kinhin.log", "cccccc\n"), ("kinhin.log.1", "aaaaaa\nbbbbbb\n")])
    );
}

#[test]
fn a_new_file_that_cannot_be_opened_is_tried_again_for_the_next_line() {
    let fixture = Fixture::new();
    let mut log = fixture.open(10, 1);
    log.append(b"aaaaaa\n").unwrap();

    fixture.os.fail(Call::FileMetadata, 1, ErrorKind::PermissionDenied);
    assert_eq!(os_error(log.append(b"lost\n")), ErrorKind::PermissionDenied);

    log.append(b"cccccc\n").unwrap();
    assert_eq!(
        fixture.files(),
        named(&[("kinhin.log", "cccccc\n"), ("kinhin.log.1", "aaaaaa\n")])
    );
}

#[test]
fn a_line_written_in_pieces_arrives_whole() {
    let fixture = Fixture::new();
    let mut log = fixture.open(100, 1);
    fixture.os.limit_transfers(3);
    fixture.os.fail(Call::Write, 2, ErrorKind::Interrupted);
    log.append(b"in pieces\n").unwrap();
    assert_eq!(read(&fixture.path("kinhin.log")), "in pieces\n");
}

#[test]
fn a_full_disk_is_an_error_and_the_next_line_is_tried() {
    let fixture = Fixture::new();
    let mut log = fixture.open(100, 1);
    fixture.os.fail(Call::Write, 1, ErrorKind::StorageFull);
    assert_eq!(os_error(log.append(b"lost\n")), ErrorKind::StorageFull);
    log.append(b"kept\n").unwrap();
    assert_eq!(read(&fixture.path("kinhin.log")), "kept\n");

    fixture.os.limit_transfers(0);
    assert_eq!(os_error(log.append(b"lost\n")), ErrorKind::WriteZero);
}
