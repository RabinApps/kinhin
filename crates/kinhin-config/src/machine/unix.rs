//! The questions that macOS and Linux answer in their own way.

use std::fs;
use std::os::unix::fs::MetadataExt;

use crate::facts::FileId;

pub(super) fn file_id(path: &str) -> Option<FileId> {
    fs::metadata(path).ok().map(|file| FileId {
        device: file.dev(),
        file: file.ino(),
    })
}

/// `path`, which is always as the user would write it.
pub(super) fn plain(path: &str) -> String {
    path.to_owned()
}
