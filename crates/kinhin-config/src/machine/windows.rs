//! The questions that Windows answers in its own way.

use winsafe::HFILE;
use winsafe::co::{DISPOSITION, FILE_ATTRIBUTE, FILE_FLAG, FILE_SHARE, GENERIC};

use crate::facts::FileId;

pub(super) fn file_id(path: &str) -> Option<FileId> {
    let opened = HFILE::CreateFile(
        path,
        // Neither to read nor to write, so a file that this user may not read has an id too.
        GENERIC::default(),
        Some(FILE_SHARE::READ | FILE_SHARE::WRITE | FILE_SHARE::DELETE),
        None,
        DISPOSITION::OPEN_EXISTING,
        FILE_ATTRIBUTE::NORMAL,
        // Without it Windows opens no folder.
        Some(FILE_FLAG::BACKUP_SEMANTICS),
        None,
        None,
    );
    opened
        .and_then(|(file, _)| file.GetFileInformationByHandle())
        .ok()
        .map(|file| FileId {
            device: u64::from(file.dwVolumeSerialNumber),
            file: file.nFileIndex(),
        })
}

/// `path` as the user would write it: Windows puts `\\?\` before a path with its links resolved.
pub(super) fn plain(path: &str) -> String {
    let local = path.strip_prefix(r"\\?\").unwrap_or(path);
    local
        .strip_prefix(r"UNC\")
        .map_or_else(|| local.to_owned(), |share| format!(r"\\{share}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_resolved_path_loses_its_prefix() {
        for (path, expected) in [
            (r"\\?\C:\Users\me", r"C:\Users\me"),
            (r"\\?\UNC\server\share\file", r"\\server\share\file"),
            (r"C:\Users\me", r"C:\Users\me"),
        ] {
            assert_eq!(plain(path), expected);
        }
    }
}
