use std::io::Write as _;

use flate2::Compression;
use flate2::write::GzEncoder;
use kinhin_core::os::SystemOs;
use tar::{Builder, Header};
use tempfile::TempDir;
use zip::ZipWriter;
use zip::write::SimpleFileOptions;

use super::*;

const LIMIT: u64 = 100_000;

/// One thing in an archive: its name, its type, what is in it or where it leads, and its mode.
type Item<'a> = (&'a str, EntryType, &'a str, u32);

/// An archive as another program could write it: this one checks no name.
fn tarball(items: &[Item<'_>]) -> Vec<u8> {
    let mut archive = Builder::new(GzEncoder::new(Vec::new(), Compression::fast()));
    for (name, kind, content, mode) in items {
        let mut header = Header::new_gnu();
        header.as_old_mut().name[..name.len()].copy_from_slice(name.as_bytes());
        header.set_entry_type(*kind);
        header.set_mode(*mode);
        let (data, target) = if *kind == EntryType::Regular {
            (*content, "")
        } else {
            ("", *content)
        };
        header.as_old_mut().linkname[..target.len()].copy_from_slice(target.as_bytes());
        header.set_size(data.len().try_into().unwrap());
        header.set_cksum();
        archive.append(&header, data.as_bytes()).unwrap();
    }
    archive.into_inner().unwrap().finish().unwrap()
}

fn file<'a>(name: &'a str, content: &'a str) -> Item<'a> {
    (name, EntryType::Regular, content, 0o644)
}

fn zipped(files: &[(&str, &str)]) -> Vec<u8> {
    let mut archive = ZipWriter::new(Cursor::new(Vec::new()));
    for (name, content) in files {
        if name.ends_with('/') {
            archive.add_directory(*name, SimpleFileOptions::default()).unwrap();
        } else {
            archive.start_file(*name, SimpleFileOptions::default()).unwrap();
            archive.write_all(content.as_bytes()).unwrap();
        }
    }
    archive.finish().unwrap().into_inner()
}

/// A folder in one that shows what gets out of it.
fn place() -> (TempDir, PathBuf) {
    let around = tempfile::tempdir().unwrap();
    let folder = around.path().join("agent");
    fs::create_dir(&folder).unwrap();
    fs::write(around.path().join("secret"), "mine").unwrap();
    (around, folder)
}

fn untarred(items: &[Item<'_>]) -> Result<(), ArchiveError> {
    let (around, folder) = place();
    let result = unpack(&SystemOs, &tarball(items), Format::Tar, &folder, LIMIT);
    assert_eq!(fs::read_dir(around.path()).unwrap().count(), 2);
    assert_eq!(fs::read(around.path().join("secret")).unwrap(), b"mine");
    result
}

fn is_misplaced(result: &Result<(), ArchiveError>, name: &str) -> bool {
    matches!(result, Err(ArchiveError::Misplaced(found)) if found == name)
}

/// Whose error it is.
fn why(result: Result<(), ArchiveError>) -> String {
    let error = format!("{:?}", result.unwrap_err());
    error.split('(').next().unwrap().to_owned()
}

/// The names in the archive of GitHub's runner start with `./`, and its links lead to a file beside their folder.
#[test]
fn an_archive_of_files_folders_and_links_is_unpacked_and_copied() {
    let (around, folder) = place();
    let archive = tarball(&[
        ("./", EntryType::Directory, "", 0o755),
        ("./bin/", EntryType::Directory, "", 0o755),
        ("./bin/npm", EntryType::Symlink, "../lib/npm.js", 0o777),
        ("./bin/run", EntryType::Regular, "program", 0o755),
        ("./lib/npm.js", EntryType::Regular, "text", 0o644),
    ]);
    unpack(&SystemOs, &archive, Format::Tar, &folder, LIMIT).unwrap();
    let copied = around.path().join("copy");
    fs::create_dir(&copied).unwrap();
    copy(&SystemOs, &folder, &copied).unwrap();
    for folder in [&folder, &copied] {
        assert_eq!(fs::read(folder.join("bin/run")).unwrap(), b"program");
        assert_eq!(fs::read(folder.join("bin/npm")).unwrap(), b"text");
        assert!(fs::symlink_metadata(folder.join("bin/npm")).unwrap().is_symlink());
        #[cfg(unix)]
        for (name, mode) in [("bin/run", 0o700), ("lib/npm.js", 0o600)] {
            let info = kinhin_core::os::Os::metadata(&SystemOs, &folder.join(name)).unwrap();
            assert_eq!(info.mode & 0o777, mode);
        }
    }
    // Nothing is copied over what is there, and nothing from nowhere.
    assert!(copy(&SystemOs, &folder, &copied).is_err());
    assert!(copy(&SystemOs, &around.path().join("none"), &copied).is_err());
}

#[test]
fn nothing_leaves_the_folder() {
    for name in ["../out", "a/../../out", "/out", "C:/out", "a\\..\\..\\out"] {
        assert!(is_misplaced(&untarred(&[file(name, "x")]), name), "{name}");
        let (around, folder) = place();
        let result = unpack(&SystemOs, &zipped(&[(name, "x")]), Format::Zip, &folder, LIMIT);
        assert!(is_misplaced(&result, name), "{name}");
        assert_eq!(fs::read_dir(around.path()).unwrap().count(), 2);
    }
    // Links to what the archive did not bring, and other things than files and folders.
    for (kind, target) in [
        (EntryType::Symlink, "../secret"),
        (EntryType::Symlink, "/etc/passwd"),
        (EntryType::Symlink, "none"),
        (EntryType::Symlink, "."),
        (EntryType::Link, "../secret"),
        (EntryType::Fifo, ""),
    ] {
        let result = untarred(&[("link", kind, target, 0o777)]);
        assert!(is_misplaced(&result, "link"), "{kind:?} {target}");
    }
    // Written before any link is made, so not through one. The link itself is not made over the folder.
    let through = [("a", EntryType::Symlink, "../secret", 0o777), file("a/b", "x")];
    assert!(is_misplaced(&untarred(&through), "a"));
}

#[test]
fn an_archive_that_holds_too_much_is_refused() {
    let many = "x".repeat(60_000);
    // The headers of the files count as well.
    let result = untarred(&[file("one", &many), file("two", &many)]);
    assert!(result.unwrap_err().to_string().contains("holds more than"));

    let (_around, folder) = place();
    let archive = zipped(&[("one", &many), ("two", &many)]);
    let result = unpack(&SystemOs, &archive, Format::Zip, &folder, LIMIT);
    assert!(result.unwrap_err().to_string().contains("holds more than"));
}

#[test]
fn a_damaged_archive_is_an_error() {
    let (_around, folder) = place();
    for format in [Format::Tar, Format::TarInFolder, Format::Zip] {
        assert!(unpack(&SystemOs, b"no archive", format, &folder, LIMIT).is_err());
    }
    // One that needs a password, by the flag in both of its headers.
    let mut archive = zipped(&[("one", "x")]);
    let central = archive.windows(4).position(|bytes| bytes == b"PK\x01\x02").unwrap();
    archive[6] |= 1;
    archive[central + 8] |= 1;
    let result = unpack(&SystemOs, &archive, Format::Zip, &folder, LIMIT);
    assert_eq!(why(result), "Zip");
}

#[test]
fn nothing_is_written_twice() {
    let folder_entry = ("a/", EntryType::Directory, "", 0o755);
    for second in [file("a", "y"), folder_entry] {
        assert_eq!(why(untarred(&[file("a", "x"), second])), "Io");
    }
    let link = ("a", EntryType::Symlink, "b", 0o777);
    let with_link = [file("a", "x"), file("b", "y"), link];
    let (_around, folder) = place();
    let result = unpack(&SystemOs, &tarball(&with_link), Format::Tar, &folder, LIMIT);
    assert_eq!(why(result), "Io");

    let (_around, folder) = place();
    let archive = zipped(&[("b/", ""), ("b/a", "x"), ("a", "x"), ("a/", "")]);
    let result = unpack(&SystemOs, &archive, Format::Zip, &folder, LIMIT);
    assert_eq!(why(result), "Io");
    assert_eq!(fs::read(folder.join("b/a")).unwrap(), b"x");
}

#[test]
fn a_folder_that_is_not_there_is_an_error() {
    let (_around, folder) = place();
    let result = unpack(&SystemOs, &tarball(&[]), Format::Tar, &folder.join("none"), LIMIT);
    assert_eq!(why(result), "Io");
}

#[test]
fn the_folder_around_everything_can_be_left_out() {
    let (_around, folder) = place();
    let archive = tarball(&[
        ("jdk-25/", EntryType::Directory, "", 0o755),
        ("jdk-25/bin/java", EntryType::Regular, "x", 0o755),
        ("jdk-25/legal", EntryType::Symlink, "bin/java", 0o777),
    ]);
    unpack(&SystemOs, &archive, Format::TarInFolder, &folder, LIMIT).unwrap();
    for file in ["bin/java", "legal"] {
        assert_eq!(fs::read(folder.join(file)).unwrap(), b"x", "{file}");
    }
}
