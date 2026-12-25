//! Copies the files that a task on this machine leaves. `ArtifactCopier.swift`.
//!
//! No link is followed, and a copy is a new file that only its owner can read. Something of the task can still run and swap a
//! folder for a link. So each file is opened by its name in an open folder, and what is read is what was looked at.

use std::ffi::{OsStr, OsString};
use std::fs::File;
use std::io;
use std::path::Path;

use kinhin_core::os::{FileKind, OpenHow, Os};
use kinhin_core::private_file::{PRIVATE_FILE_MODE, create_private_directory};

use super::glob::matches;

#[cfg_attr(unix, path = "artifacts/open.rs")]
#[cfg_attr(windows, path = "artifacts/named.rs")]
mod source;

pub(super) use source::open;

/// How many files are kept of one run.
pub(super) const MOST_FILES: usize = 1_000;
/// How many bytes they may have together.
pub(super) const MOST_BYTES: u64 = 256 * 1024 * 1024;
/// How deep the folders are searched.
const DEEPEST: usize = 64;

/// A folder of the task.
pub(super) trait Folder {
    /// The names in it. One that cannot be read has none.
    fn names(&self) -> Vec<OsString>;
    /// What is behind a name. A link is one itself.
    fn kind(&self, name: &OsStr) -> io::Result<FileKind>;
    /// The folder `name` in it, which is no link.
    fn folder(&self, name: &OsStr) -> io::Result<Box<dyn Folder + '_>>;
    /// Opens the ordinary file `name` in it to read it. `None` when it is no such file any more.
    fn file(&self, name: &OsStr) -> io::Result<Option<File>>;
}

/// What was copied.
#[derive(Debug, Default, PartialEq, Eq)]
pub(super) struct Copied {
    /// The paths, with `/`, below both folders.
    pub(super) files: Vec<String>,
    /// The first file that was over a limit. It and all after it are left out.
    pub(super) left_out: Option<String>,
}

/// Copies files that match one of `patterns` from below `source` to below `destination`, in the order of their names.
/// Without a source nothing is copied.
pub(super) fn copy(
    os: &dyn Os,
    patterns: &[String],
    source: Option<&dyn Folder>,
    destination: &Path,
    most_bytes: u64,
) -> Result<Copied, kinhin_core::Error> {
    let mut copying = Copying {
        os,
        patterns,
        room: most_bytes,
        copied: Copied::default(),
    };
    let copied = source.map(|source| copying.folder(source, destination, "", 0));
    copied.unwrap_or(Ok(())).map(|()| copying.copied)
}

struct Copying<'a> {
    os: &'a dyn Os,
    patterns: &'a [String],
    /// How many bytes may still come.
    room: u64,
    copied: Copied,
}

impl Copying<'_> {
    /// Copies what is in `source` to `target`, until a limit is reached.
    fn folder(
        &mut self,
        source: &dyn Folder,
        target: &Path,
        prefix: &str,
        depth: usize,
    ) -> Result<(), kinhin_core::Error> {
        let mut names = source.names();
        names.sort();
        for name in names {
            let shown = name.to_string_lossy();
            // Whoever runs git in the copies would run the hooks that a task put there. Most disks of a Mac ignore the case.
            if self.copied.left_out.is_some() || shown.eq_ignore_ascii_case(".git") {
                continue;
            }
            let (path, target) = (format!("{prefix}{shown}"), target.join(&name));
            match source.kind(&name) {
                Ok(FileKind::Directory) if depth < DEEPEST => {
                    // One that cannot be opened holds nothing for us.
                    let copied = source
                        .folder(&name)
                        .map(|inner| self.folder(&*inner, &target, &format!("{path}/"), depth + 1));
                    copied.unwrap_or(Ok(()))?;
                }
                Ok(FileKind::Regular) if self.patterns.iter().any(|pattern| matches(pattern, &path)) => {
                    self.file(source, &name, &target, path)?;
                }
                _ => {}
            }
        }
        Ok(())
    }

    fn file(
        &mut self,
        source: &dyn Folder,
        name: &OsStr,
        target: &Path,
        path: String,
    ) -> Result<(), kinhin_core::Error> {
        let Some(file) = source.file(name)? else {
            return Ok(());
        };
        let size = if self.copied.files.len() < MOST_FILES {
            copy_file(self.os, &file, target, self.room)?
        } else {
            None
        };
        if let Some(size) = size {
            self.room = self.room.saturating_sub(size);
            self.copied.files.push(path);
        } else {
            self.copied.left_out = Some(path);
        }
        Ok(())
    }
}

/// Copies one file and returns its size, or nothing when it has more than `room` bytes.
fn copy_file(os: &dyn Os, source: &File, target: &Path, room: u64) -> Result<Option<u64>, kinhin_core::Error> {
    let folder = target.parent().unwrap_or(target);
    create_private_directory(os, folder)?;
    let how = OpenHow::CreateNew {
        mode: PRIVATE_FILE_MODE,
    };
    let file = os.open(target, how)?;
    let size = transfer(os, source, &file, room)?;
    drop(file);
    if size.is_none() {
        os.remove_file(target)?;
    }
    Ok(size)
}

/// Not the size that the file claims: a process that the task left can still write to it.
fn transfer(os: &dyn Os, source: &File, target: &File, room: u64) -> io::Result<Option<u64>> {
    let mut buffer = vec![0; 64 * 1024];
    let mut size = 0;
    loop {
        let read = os.read(source, &mut buffer)?;
        let mut left = buffer.get(..read).unwrap_or_default();
        if left.is_empty() {
            return Ok(Some(size));
        }
        size += u64::try_from(read).unwrap_or(u64::MAX);
        if size > room {
            return Ok(None);
        }
        while !left.is_empty() {
            let written = os.write(target, left)?;
            left = left.get(written..).unwrap_or_default();
        }
    }
}

#[cfg(test)]
mod tests {
    use std::fs;
    use std::path::PathBuf;

    use kinhin_testkit::os::{Call, FaultyOs};
    use tempfile::TempDir;

    use super::*;

    struct Rig {
        folder: TempDir,
        os: FaultyOs,
    }

    impl Rig {
        fn new(files: &[(&str, &str)]) -> Self {
            let folder = TempDir::new().unwrap();
            for (path, text) in files {
                let path = folder.path().join("work").join(path);
                fs::create_dir_all(path.parent().unwrap()).unwrap();
                fs::write(path, text).unwrap();
            }
            Self {
                folder,
                os: FaultyOs::new(),
            }
        }

        fn at(&self, path: &str) -> PathBuf {
            self.folder.path().join(path)
        }

        fn copy(&self, pattern: &str) -> Result<Copied, kinhin_core::Error> {
            let patterns = ["nothing".to_owned(), pattern.to_owned()];
            let source = open(&self.os, &self.at("work"));
            copy(&self.os, &patterns, source.as_deref(), &self.at("kept"), 10)
        }

        fn files(&self, pattern: &str) -> Vec<String> {
            let copied = self.copy(pattern).unwrap();
            assert_eq!(copied.left_out, None);
            copied.files
        }
    }

    #[test]
    fn matching_files_are_copied_with_their_folders() {
        let rig = Rig::new(&[("out/b.txt", "B"), ("out/a.txt", "A"), ("c.txt", "C"), ("skip.me", "D")]);
        assert_eq!(rig.files("*.txt"), ["c.txt", "out/a.txt", "out/b.txt"]);
        assert_eq!(fs::read_to_string(rig.at("kept/out/a.txt")).unwrap(), "A");
        assert!(!rig.at("kept/skip.me").exists());
    }

    #[test]
    fn a_task_without_a_folder_leaves_nothing() {
        let rig = Rig::new(&[]);
        assert!(rig.files("*").is_empty());
        assert!(!rig.at("kept").exists());
    }

    #[test]
    fn git_and_folders_that_are_too_deep_are_left_out() {
        let deep = "d/".repeat(DEEPEST) + "in";
        let too_deep = "d/".repeat(DEEPEST + 1) + "in";
        let files = [
            (".git/hooks/x", ""),
            ("a/.GIT", ""),
            ("a/ok", ""),
            (&deep, ""),
            (&too_deep, ""),
        ];
        assert_eq!(Rig::new(&files).files("*"), ["a/ok", deep.as_str()]);
    }

    #[test]
    fn what_is_over_a_limit_is_named() {
        let copied = Rig::new(&[("a", "12345"), ("b", "123456"), ("c", "1")])
            .copy("*")
            .unwrap();
        assert_eq!(
            (copied.files, copied.left_out),
            (vec!["a".to_owned()], Some("b".to_owned()))
        );
        let names: Vec<String> = (0..=MOST_FILES).map(|number| format!("{number:04}")).collect();
        let files: Vec<(&str, &str)> = names.iter().map(|name| (name.as_str(), "")).collect();
        let copied = Rig::new(&files).copy("*").unwrap();
        assert_eq!(
            (copied.files.len(), copied.left_out),
            (MOST_FILES, Some("1000".to_owned()))
        );
    }

    #[test]
    fn a_large_file_is_removed_again() {
        let rig = Rig::new(&[("a", "12345678901")]);
        rig.os.fail(Call::RemoveFile, 1, io::ErrorKind::PermissionDenied);
        assert!(rig.copy("*").is_err());
        fs::remove_dir_all(rig.at("kept")).unwrap();
        rig.copy("*").unwrap();
        assert!(!rig.at("kept/a").exists());
    }

    #[test]
    fn a_copy_that_does_not_work_is_an_error() {
        for (call, nth) in [(Call::CreateDir, 1), (Call::Open, 1), (Call::Read, 1), (Call::Write, 1)] {
            let rig = Rig::new(&[("a", "A")]);
            rig.os.fail(call, nth, io::ErrorKind::PermissionDenied);
            assert!(rig.copy("*").is_err());
        }
        let rig = Rig::new(&[("folder/a", "A")]);
        rig.os.fail(Call::Write, 1, io::ErrorKind::PermissionDenied);
        assert!(rig.copy("*").is_err());
    }

    /// The task still changes its folder while kinhin looks at it.
    struct Changing;

    impl Folder for Changing {
        fn names(&self) -> Vec<OsString> {
            vec!["file".into(), "folder".into()]
        }

        fn kind(&self, name: &OsStr) -> io::Result<FileKind> {
            Ok(if name == "folder" {
                FileKind::Directory
            } else {
                FileKind::Regular
            })
        }

        fn folder(&self, _: &OsStr) -> io::Result<Box<dyn Folder + '_>> {
            Err(io::ErrorKind::NotFound.into())
        }

        fn file(&self, _: &OsStr) -> io::Result<Option<File>> {
            Ok(None)
        }
    }

    #[test]
    fn what_changed_since_it_was_looked_at_is_left_out() {
        let rig = Rig::new(&[]);
        let copied = copy(&rig.os, &["*".to_owned()], Some(&Changing), &rig.at("kept"), 10);
        assert_eq!(copied.unwrap(), Copied::default());
        assert!(!rig.at("kept").exists());
    }

    #[cfg(unix)]
    #[test]
    fn links_are_not_followed_and_a_copy_is_private() {
        use std::os::unix::fs::{PermissionsExt, symlink};

        let rig = Rig::new(&[("a", "A"), ("folder/b", "B")]);
        symlink(rig.at("work/a"), rig.at("work/link")).unwrap();
        symlink(rig.at("work/folder"), rig.at("work/there")).unwrap();
        fs::set_permissions(rig.at("work/a"), fs::Permissions::from_mode(0o755)).unwrap();
        assert_eq!(rig.files("*"), ["a", "folder/b"]);
        assert_eq!(
            fs::metadata(rig.at("kept/a")).unwrap().permissions().mode() & 0o7777,
            0o600
        );

        let rig = Rig::new(&[("a", "A")]);
        fs::rename(rig.at("work"), rig.at("elsewhere")).unwrap();
        symlink(rig.at("elsewhere"), rig.at("work")).unwrap();
        assert!(rig.files("*").is_empty());
    }
}
