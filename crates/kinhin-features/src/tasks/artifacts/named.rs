//! The folders of a task by their path, on Windows. Tasks there have no sandbox, so they can read all that kinhin can anyway.

use std::ffi::{OsStr, OsString};
use std::fs::File;
use std::io;
use std::path::{Path, PathBuf};

use kinhin_core::os::{FileKind, OpenHow, Os};

use super::Folder;

/// The folder at `path`, unless there is none or a link is in its place.
pub(in crate::tasks) fn open<'a>(os: &'a dyn Os, path: &Path) -> Option<Box<dyn Folder + 'a>> {
    let info = os.symlink_metadata(path);
    let is_folder = info.is_ok_and(|info| info.kind == FileKind::Directory);
    is_folder.then(|| -> Box<dyn Folder + 'a> {
        Box::new(Named {
            os,
            path: path.to_owned(),
        })
    })
}

struct Named<'a> {
    os: &'a dyn Os,
    path: PathBuf,
}

impl Folder for Named<'_> {
    fn names(&self) -> Vec<OsString> {
        self.os.read_dir(&self.path).unwrap_or_default()
    }

    fn kind(&self, name: &OsStr) -> io::Result<FileKind> {
        self.os.symlink_metadata(&self.path.join(name)).map(|info| info.kind)
    }

    fn folder(&self, name: &OsStr) -> io::Result<Box<dyn Folder + '_>> {
        Ok(Box::new(Named {
            os: self.os,
            path: self.path.join(name),
        }))
    }

    fn file(&self, name: &OsStr) -> io::Result<Option<File>> {
        self.os.open(&self.path.join(name), OpenHow::ReadNonBlocking).map(Some)
    }
}

#[cfg(test)]
mod tests {
    use kinhin_testkit::os::{Call, FaultyOs};
    use tempfile::TempDir;

    use super::super::copy;
    use super::*;

    #[test]
    fn a_file_that_cannot_be_opened_is_an_error() {
        let (disk, os) = (TempDir::new().unwrap(), FaultyOs::new());
        std::fs::write(disk.path().join("a"), "A").unwrap();
        let kept = disk.path().join("kept");
        for (call, nth) in [(Call::Open, 1), (Call::SymlinkMetadata, 2)] {
            os.fail(call, nth, io::ErrorKind::PermissionDenied);
            let source = open(&os, disk.path());
            let copied = copy(&os, &["a".to_owned()], source.as_deref(), &kept, 100);
            assert_eq!(copied.map(|copied| copied.files.len()).unwrap_or_default(), 0);
        }
    }
}
