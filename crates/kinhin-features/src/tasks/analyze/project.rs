//! The files of a folder that someone else may have written. No link in it is followed, and only so much of it is read.

use std::cell::Cell;
use std::ffi::OsStr;
use std::fs::File;
use std::path::Path;

use kinhin_config::ProjectFiles;
use kinhin_core::os::{FileKind, Os};

use crate::tasks::artifacts::{self, Folder};

/// The most that is read of one file.
const MOST_OF_ONE: usize = 2 * 1024 * 1024;
/// The most that is read of all files together.
const MOST_BYTES: usize = 16 * 1024 * 1024;
/// How many files are read.
const MOST_FILES: usize = 500;
/// How many names of a folder count.
const MOST_NAMES: usize = 1_000;

/// The folder.
pub(super) struct ProjectFolder<'a> {
    os: &'a dyn Os,
    root: Box<dyn Folder + 'a>,
    left: Cell<Left>,
}

/// What may still be read.
#[derive(Clone, Copy)]
struct Left {
    files: usize,
    bytes: usize,
}

impl<'a> ProjectFolder<'a> {
    /// The folder at `path`, which is no link.
    pub(super) fn open(os: &'a dyn Os, path: &Path) -> Option<Self> {
        artifacts::open(os, path).map(|root| Self {
            os,
            root,
            left: Cell::new(Left {
                files: MOST_FILES,
                bytes: MOST_BYTES,
            }),
        })
    }

    /// What `look` finds in the folder of `path`, for the last name in it, if that is an ordinary file.
    fn at<T>(&self, path: &str, look: &mut dyn FnMut(&dyn Folder, &OsStr) -> Option<T>) -> Option<T> {
        let (folder, name) = path.rsplit_once('/').unwrap_or(("", path));
        let name = OsStr::new(name);
        inside(&*self.root, &parts(folder), &mut |folder| {
            let is_file = folder.kind(name).is_ok_and(|kind| kind == FileKind::Regular);
            is_file.then(|| look(folder, name)).flatten()
        })
    }

    fn read(&self, file: &File) -> Option<String> {
        let mut left = self.left.get();
        left.files = left.files.checked_sub(1)?;
        let most = left.bytes.min(MOST_OF_ONE);
        let (mut bytes, mut buffer) = (Vec::new(), vec![0; 64 * 1024]);
        let is_whole = loop {
            // Not the size that it claims: it can grow meanwhile.
            let Ok(read) = self.os.read(file, &mut buffer) else {
                break false;
            };
            bytes.extend_from_slice(buffer.get(..read).unwrap_or_default());
            if read == 0 || bytes.len() > most {
                break read == 0;
            }
        };
        left.bytes = left.bytes.saturating_sub(bytes.len());
        self.left.set(left);
        String::from_utf8(bytes).ok().filter(|_| is_whole)
    }
}

impl ProjectFiles for ProjectFolder<'_> {
    fn has(&self, path: &str) -> bool {
        self.at(path, &mut |_, _| Some(())).is_some()
    }

    fn text(&self, path: &str) -> Option<String> {
        self.at(path, &mut |folder, name| {
            let file = folder.file(name).ok().flatten();
            file.and_then(|file| self.read(&file))
        })
    }

    fn list(&self, folder: &str) -> Vec<String> {
        let names = inside(&*self.root, &parts(folder), &mut |folder| Some(folder.names()));
        let names = names.unwrap_or_default().into_iter();
        let mut names: Vec<_> = names.filter_map(|name| name.into_string().ok()).collect();
        names.sort();
        names.truncate(MOST_NAMES);
        names
    }
}

fn parts(path: &str) -> Vec<&str> {
    path.split('/').filter(|part| !part.is_empty()).collect()
}

/// What `look` finds in the folder that `parts` lead to from `folder`, each of which is a folder and no link.
fn inside<T>(folder: &dyn Folder, parts: &[&str], look: &mut dyn FnMut(&dyn Folder) -> Option<T>) -> Option<T> {
    let Some((first, rest)) = parts.split_first() else {
        return look(folder);
    };
    let name = OsStr::new(first);
    let is_folder = folder.kind(name).is_ok_and(|kind| kind == FileKind::Directory);
    let next = is_folder.then(|| folder.folder(name).ok()).flatten();
    next.and_then(|next| inside(&*next, rest, look))
}

#[cfg(test)]
mod tests {
    use std::fs;

    use kinhin_core::os::SystemOs;
    use kinhin_testkit::os::{Call, FaultyOs};
    use tempfile::TempDir;

    use super::*;

    fn disk() -> TempDir {
        let disk = TempDir::new().unwrap();
        fs::create_dir_all(disk.path().join("a/b")).unwrap();
        fs::write(disk.path().join("top"), "T").unwrap();
        fs::write(disk.path().join("a/b/deep"), "D").unwrap();
        disk
    }

    #[test]
    fn files_are_read_by_their_path_below_the_folder() {
        let disk = disk();
        let project = ProjectFolder::open(&SystemOs, disk.path()).unwrap();
        assert_eq!(project.text("top").as_deref(), Some("T"));
        assert_eq!(project.text("a/b/deep").as_deref(), Some("D"));
        assert_eq!(
            [project.has("a/b/deep"), project.has("a/b"), project.has("top/x")],
            [true, false, false]
        );
        assert_eq!(
            [project.text("a"), project.text("none"), project.text("none/x")],
            [None, None, None]
        );
        assert_eq!(project.list(""), ["a", "top"]);
        assert_eq!(project.list("a/b"), ["deep"]);
        assert_eq!(project.list("none"), Vec::<String>::new());
        assert!(ProjectFolder::open(&SystemOs, &disk.path().join("none")).is_none());
    }

    #[test]
    fn only_so_much_is_read() {
        let disk = disk();
        fs::write(disk.path().join("large"), vec![b'x'; MOST_OF_ONE + 1]).unwrap();
        fs::write(disk.path().join("full"), vec![b'x'; MOST_OF_ONE]).unwrap();
        fs::write(disk.path().join("no-text"), [0xFF]).unwrap();
        let project = ProjectFolder::open(&SystemOs, disk.path()).unwrap();
        assert_eq!([project.text("large"), project.text("no-text")], [None, None]);
        let whole = (0..20).filter(|_| project.text("full").is_some()).count();
        assert_eq!(whole, MOST_BYTES / MOST_OF_ONE - 2);

        let project = ProjectFolder::open(&SystemOs, disk.path()).unwrap();
        let whole = (0..=MOST_FILES).filter(|_| project.text("top").is_some()).count();
        assert_eq!(whole, MOST_FILES);
    }

    #[test]
    fn a_file_that_breaks_off_is_not_read() {
        let (disk, os) = (disk(), FaultyOs::new());
        os.fail(Call::Read, 1, std::io::ErrorKind::PermissionDenied);
        let project = ProjectFolder::open(&os, disk.path()).unwrap();
        assert_eq!(project.text("top"), None);
    }

    #[cfg(unix)]
    #[test]
    fn no_link_is_followed() {
        use std::os::unix::fs::symlink;

        let (disk, outside) = (disk(), disk());
        symlink(outside.path().join("top"), disk.path().join("file")).unwrap();
        symlink(outside.path().join("a"), disk.path().join("folder")).unwrap();
        let project = ProjectFolder::open(&SystemOs, disk.path()).unwrap();
        assert_eq!([project.text("file"), project.text("folder/b/deep")], [None, None]);
        assert_eq!([project.has("file"), project.has("folder/b/deep")], [false, false]);
        assert_eq!(project.list("folder"), Vec::<String>::new());
    }
}
