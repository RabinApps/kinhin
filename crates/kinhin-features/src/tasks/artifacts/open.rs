//! The folders of a task as open folders, on macOS and Linux.

use std::ffi::{OsStr, OsString};
use std::fs::File;
use std::io;
use std::path::Path;

use kinhin_core::os::{FileKind, Os};
use kinhin_core::tree::{OpenIn, SystemTree, Tree};

use super::Folder;

/// The folder at `path`, unless there is none or a link is in its place. That leads to files that are not of the task.
pub(in crate::tasks) fn open(_: &dyn Os, path: &Path) -> Option<Box<dyn Folder>> {
    open_in(&SystemTree, path)
}

fn open_in<'a>(tree: &'a dyn Tree, path: &Path) -> Option<Box<dyn Folder + 'a>> {
    let folder = tree.start(path).ok()?;
    Some(Box::new(Open { tree, folder }))
}

struct Open<'a> {
    tree: &'a dyn Tree,
    folder: File,
}

impl Folder for Open<'_> {
    fn names(&self) -> Vec<OsString> {
        self.tree.names(&self.folder).unwrap_or_default()
    }

    fn kind(&self, name: &OsStr) -> io::Result<FileKind> {
        self.tree.look(&self.folder, name).map(|held| held.kind)
    }

    fn folder(&self, name: &OsStr) -> io::Result<Box<dyn Folder + '_>> {
        let opened = self.tree.open(&self.folder, name, OpenIn::Folder);
        opened.map(|folder| -> Box<dyn Folder + '_> {
            Box::new(Open {
                tree: self.tree,
                folder,
            })
        })
    }

    fn file(&self, name: &OsStr) -> io::Result<Option<File>> {
        let file = self.tree.open(&self.folder, name, OpenIn::Read)?;
        // It can be another one than a moment ago.
        let held = self.tree.describe(&file)?;
        Ok((held.kind == FileKind::Regular).then_some(file))
    }
}

#[cfg(test)]
mod tests {
    use std::fs;
    use std::os::unix::fs::symlink;
    use std::path::PathBuf;

    use kinhin_core::os::SystemOs;
    use kinhin_testkit::tree::FakeTree;
    use tempfile::TempDir;

    use super::super::{Copied, copy};
    use super::*;

    /// A run that left `out/a`, beside a file that is not of the run.
    fn disk() -> TempDir {
        let disk = TempDir::new().unwrap();
        fs::create_dir_all(disk.path().join("work/out")).unwrap();
        fs::write(disk.path().join("work/out/a"), "A").unwrap();
        fs::create_dir(disk.path().join("private")).unwrap();
        fs::write(disk.path().join("private/a"), "secret").unwrap();
        disk
    }

    fn copied(tree: &FakeTree, disk: &TempDir) -> Result<Copied, kinhin_core::Error> {
        let source = open_in(tree, Path::new("/work"));
        let kept = disk.path().join("kept");
        copy(&SystemOs, &["*".to_owned()], source.as_deref(), &kept, 100)
    }

    #[test]
    fn a_folder_or_a_file_that_becomes_a_link_leads_nowhere() {
        for (call, place, target) in [
            ("open out", "work/out", "../private"),
            ("open a", "work/out/a", "../../private/a"),
        ] {
            let disk = disk();
            let tree = FakeTree::new(disk.path(), None);
            let place: PathBuf = disk.path().join(place);
            tree.before(call, move || {
                fs::rename(&place, place.with_extension("old")).unwrap();
                symlink(target, &place).unwrap();
            });
            let files = copied(&tree, &disk).map(|copied| copied.files).unwrap_or_default();
            assert!(files.is_empty() && !disk.path().join("kept").exists(), "{call}");
        }
    }

    /// Before the file is opened its folder is swapped. What is read is still that of the task.
    #[test]
    fn a_folder_that_is_swapped_later_does_not_matter() {
        let disk = disk();
        let tree = FakeTree::new(disk.path(), None);
        let work = disk.path().join("work");
        tree.before("open a", move || {
            fs::rename(work.join("out"), work.join("old")).unwrap();
            symlink("../private", work.join("out")).unwrap();
        });
        assert_eq!(copied(&tree, &disk).unwrap().files, ["out/a"]);
        assert_eq!(fs::read_to_string(disk.path().join("kept/out/a")).unwrap(), "A");
    }

    #[test]
    fn a_file_that_became_a_folder_is_left_out() {
        let disk = disk();
        let tree = FakeTree::new(disk.path(), None);
        let place = disk.path().join("work/out/a");
        tree.before("open a", move || {
            fs::remove_file(&place).unwrap();
            fs::create_dir(&place).unwrap();
        });
        assert_eq!(copied(&tree, &disk).unwrap(), Copied::default());
    }

    #[test]
    fn whatever_fails_only_whole_files_of_the_task_are_kept() {
        let mut working = 0;
        loop {
            let disk = disk();
            let tree = FakeTree::new(disk.path(), None);
            tree.fail_after(working);
            let copied = copied(&tree, &disk);
            if tree.take_failure() {
                break;
            }
            // What cannot be opened is an error, or is as if it were not there.
            assert_eq!(copied.map(|copied| copied.files.len()).unwrap_or_default(), 0);
            working += 1;
        }
        assert_eq!(working, 8);
    }
}
