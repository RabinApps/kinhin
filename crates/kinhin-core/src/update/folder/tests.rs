//! Archives that no release has: what is in them must not get out of their folder.

use std::io::{Seek, Write};

use flate2::Compression;
use flate2::write::GzEncoder;
use tar::{Builder, Header};

use super::*;
use crate::os::SystemOs;

/// What is in an archive: name, kind, mode and content.
type Entry<'a> = (&'a str, EntryType, u32, &'a str);

const WORD: Entry<'_> = ("kinhin/install-method", EntryType::Regular, 0o644, "tar\n");
const PROGRAM: Entry<'_> = ("kinhin/kinhin", EntryType::Regular, 0o755, "program");

fn archive(entries: &[Entry<'_>]) -> File {
    let mut builder = Builder::new(GzEncoder::new(Vec::new(), Compression::fast()));
    for (name, kind, mode, content) in entries {
        let mut header = Header::new_gnu();
        // `set_path` refuses the names that these tests are about.
        header.as_mut_bytes()[..name.len()].copy_from_slice(name.as_bytes());
        header.set_entry_type(*kind);
        header.set_mode(*mode);
        header.set_size(content.len().try_into().unwrap());
        header.set_cksum();
        builder.append(&header, content.as_bytes()).unwrap();
    }
    file(&builder.into_inner().unwrap().finish().unwrap())
}

fn file(content: &[u8]) -> File {
    let mut file = tempfile::tempfile().unwrap();
    file.write_all(content).unwrap();
    file.rewind().unwrap();
    file
}

fn unpacked(package: File, limit: u64) -> (tempfile::TempDir, Result<PathBuf, String>) {
    let folder = tempfile::tempdir().unwrap();
    let into = folder.path().join("new");
    fs::create_dir(&into).unwrap();
    let fresh = unpack(&SystemOs, package, &into, limit).map_err(|error| error.to_string());
    (folder, fresh)
}

#[test]
fn an_archive_is_unpacked_with_its_programs() {
    // It does not have to list its folders.
    let entries = [
        WORD,
        PROGRAM,
        ("./kinhin/lib/deep/lib.so", EntryType::Regular, 0o600, "x"),
        ("kinhin/data", EntryType::Directory, 0o700, ""),
    ];
    let (_folder, fresh) = unpacked(archive(&entries), MAX_UNPACKED);
    let fresh = fresh.unwrap();
    let mode = |name: &str| SystemOs.metadata(&fresh.join(name)).unwrap().mode;
    let modes = ["kinhin", "lib/deep/lib.so", "lib", "lib/deep", "data", ""].map(mode);
    assert_eq!(modes, [0o755, 0o644, 0o755, 0o755, 0o755, 0o755]);
    assert_eq!(fs::read_to_string(fresh.join("lib/deep/lib.so")).unwrap(), "x");
}

#[test]
fn nothing_gets_out_of_its_folder() {
    for (name, kind) in [
        ("kinhin/../evil", EntryType::Regular),
        ("../evil", EntryType::Regular),
        ("/kinhin/evil", EntryType::Regular),
        ("other/evil", EntryType::Regular),
        ("", EntryType::Regular),
        ("kinhin/link", EntryType::Symlink),
        ("kinhin/link", EntryType::Link),
        ("kinhin/pipe", EntryType::Fifo),
    ] {
        let (folder, refused) = unpacked(archive(&[WORD, (name, kind, 0o644, "")]), MAX_UNPACKED);
        let why = format!("the archive has '{name}', which does not belong there; refusing to install it");
        assert_eq!(refused.unwrap_err(), why);
        assert!(!folder.path().join("evil").exists());
    }
}

#[test]
fn what_is_no_archive_of_kinhin_is_refused() {
    let (_folder, refused) = unpacked(archive(&[PROGRAM]), MAX_UNPACKED);
    assert_eq!(
        refused.unwrap_err(),
        "the archive is not one of kinhin for Linux; refusing to install it"
    );
    let (_folder, damaged) = unpacked(file(b"no archive"), MAX_UNPACKED);
    assert!(damaged.unwrap_err().starts_with("could not install the update: "));
    // The same name twice, a file where a folder is needed, and more than the limit.
    let blocked = ("kinhin/kinhin/x", EntryType::Regular, 0o644, "");
    let folder = ("kinhin/kinhin/x", EntryType::Directory, 0o755, "");
    for entries in [[PROGRAM, PROGRAM], [PROGRAM, blocked], [PROGRAM, folder]] {
        let (_folder, refused) = unpacked(archive(&entries), MAX_UNPACKED);
        assert!(refused.unwrap_err().starts_with("could not install the update: "));
    }
    let (_folder, large) = unpacked(archive(&[WORD, PROGRAM]), 600);
    assert!(large.unwrap_err().contains("the archive holds more than kinhin has"));
}
