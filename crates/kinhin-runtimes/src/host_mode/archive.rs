//! Unpacking the archive of a runner agent, a `.tar.gz` or a `.zip`.
//!
//! Its digest was checked, so it is what its publisher meant. All the same nothing it holds gets out of its folder: only
//! folders, new files, and links to files that it brought itself. Those are made last, so nothing is written through one.

use std::fs::{self, File};
use std::io::{self, Cursor, Read};
use std::path::{Path, PathBuf};

use flate2::read::GzDecoder;
use kinhin_core::os::Os;
use tar::EntryType;
use zip::ZipArchive;

/// The modes of a program and of any other file. They are the user's alone.
const PROGRAM_MODE: u32 = 0o700;
const FILE_MODE: u32 = 0o600;

/// Why an archive was not unpacked.
#[derive(Debug, thiserror::Error)]
pub enum ArchiveError {
    /// It is damaged, or the disk refused a file.
    #[error(transparent)]
    Io(#[from] io::Error),
    /// It is no zip archive that can be read.
    #[error(transparent)]
    Zip(#[from] zip::result::ZipError),
    /// Something in it is not a file or a folder in its own folder.
    #[error("'{0}' does not belong into the archive of a runner agent")]
    Misplaced(String),
}

/// What an archive is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Format {
    Zip,
    /// A `.tar.gz`.
    Tar,
    /// The same with everything in one more folder, whose name does not matter.
    TarInFolder,
}

/// Unpacks `bytes` into `folder`, which has to exist. Fails when more than `limit` bytes come out of it: a small archive
/// can hold a file that fills the disk.
pub(super) fn unpack(os: &dyn Os, bytes: &[u8], format: Format, folder: &Path, limit: u64) -> Result<(), ArchiveError> {
    match format {
        Format::Zip => unzip(os, bytes, folder, limit),
        Format::Tar => untar(os, bytes, 0, folder, limit),
        Format::TarInFolder => untar(os, bytes, 1, folder, limit),
    }
}

/// Leaves out the first `skipped` folders of each name.
fn untar(os: &dyn Os, bytes: &[u8], skipped: usize, folder: &Path, limit: u64) -> Result<(), ArchiveError> {
    let reader = Limited {
        inner: GzDecoder::new(bytes),
        left: limit,
    };
    let mut archive = tar::Archive::new(reader);
    let entries = archive.entries().map_err(ArchiveError::from);
    let links = entries.and_then(|entries| write_all(os, entries, skipped, folder));
    links.and_then(|links| link(folder, &links))
}

/// A link: its name, where it leads and its path.
type Link = (String, String, PathBuf);

/// Writes everything but the links, which it returns.
fn write_all(
    os: &dyn Os,
    entries: tar::Entries<'_, impl Read>,
    skipped: usize,
    folder: &Path,
) -> Result<Vec<Link>, ArchiveError> {
    let mut links = Vec::new();
    for entry in entries {
        let mut entry = entry?;
        let name = String::from_utf8_lossy(&entry.path_bytes()).into_owned();
        let path = inside(&name, skipped).map(|path| folder.join(path));
        let path = path.ok_or_else(|| ArchiveError::Misplaced(name.clone()))?;
        match entry.header().entry_type() {
            EntryType::Directory => fs::create_dir_all(path)?,
            EntryType::Regular => {
                let is_program = entry.header().mode().is_ok_and(|mode| mode & 0o111 != 0);
                write(os, &mut entry, &path, is_program)?;
            }
            EntryType::Symlink => {
                let target = entry.link_name_bytes().unwrap_or_default();
                links.push((name, String::from_utf8_lossy(&target).into_owned(), path));
            }
            _ => return Err(ArchiveError::Misplaced(name)),
        }
    }
    Ok(links)
}

fn unzip(os: &dyn Os, bytes: &[u8], folder: &Path, limit: u64) -> Result<(), ArchiveError> {
    let mut archive = ZipArchive::new(Cursor::new(bytes))?;
    let mut left = limit;
    for index in 0..archive.len() {
        let entry = archive.by_index(index)?;
        let name = String::from_utf8_lossy(entry.name_raw()).into_owned();
        let path = inside(&name, 0).filter(|_| !entry.is_symlink());
        let path = path.map(|path| folder.join(path));
        let path = path.ok_or(ArchiveError::Misplaced(name))?;
        if entry.is_dir() {
            fs::create_dir_all(path)?;
            continue;
        }
        // Windows, for which these are, tells programs by their names.
        let mut reader = Limited { inner: entry, left };
        write(os, &mut reader, &path, false)?;
        left = reader.left;
    }
    Ok(())
}

/// Reads no more than `left` bytes, and says so instead of ending.
struct Limited<R> {
    inner: R,
    left: u64,
}

impl<R: Read> Read for Limited<R> {
    fn read(&mut self, buffer: &mut [u8]) -> io::Result<usize> {
        let count = self.inner.read(buffer)?;
        let left = self.left.checked_sub(u64::try_from(count).unwrap_or(u64::MAX));
        self.left = left.ok_or_else(|| io::Error::other("the archive holds more than a runner agent has"))?;
        Ok(count)
    }
}

/// The path that `name` stands for in the folder of an archive, without its first `skipped` parts; `None` when it leaves
/// that folder on some system.
fn inside(name: &str, skipped: usize) -> Option<PathBuf> {
    let parts = name.split('/').filter(|part| !matches!(*part, "" | "."));
    let is_plain = |part: &str| part != ".." && !part.contains(['\\', ':', '\0']);
    let parts: Option<Vec<_>> = parts.map(|part| is_plain(part).then_some(part)).collect();
    let path = parts.map(|parts| parts.into_iter().skip(skipped).collect());
    path.filter(|_| !name.starts_with('/'))
}

/// Writes a file that is not there yet. An archive lists its folders first, but does not have to.
fn write(os: &dyn Os, content: &mut dyn Read, path: &Path, is_program: bool) -> io::Result<()> {
    let folder = path.parent().unwrap_or(path);
    fs::create_dir_all(folder)
        .and_then(|()| File::create_new(path))
        .and_then(|mut file| io::copy(content, &mut file))
        .and_then(|_| os.set_mode(path, if is_program { PROGRAM_MODE } else { FILE_MODE }))
}

/// Makes the links. While they are checked there is none, so where one leads does not depend on another.
fn link(folder: &Path, links: &[Link]) -> Result<(), ArchiveError> {
    let folder = folder.canonicalize()?;
    for (name, target, path) in links {
        let leads_to = path.parent().map(|parent| parent.join(target));
        let leads_to = leads_to.and_then(|file| file.canonicalize().ok());
        if !leads_to.is_some_and(|file| file.is_file() && file.starts_with(&folder)) {
            return Err(ArchiveError::Misplaced(name.clone()));
        }
    }
    for (_, target, path) in links {
        symlink(Path::new(target), path)?;
    }
    Ok(())
}

/// Copies `from`, which an archive was unpacked into, to the empty folder `to`. On a disk that can share the content of
/// files, as macOS and some of Linux, that takes no space.
pub(super) fn copy(os: &dyn Os, from: &Path, to: &Path) -> io::Result<()> {
    let mut folders = vec![(from.to_path_buf(), to.to_path_buf())];
    while let Some((from, to)) = folders.pop() {
        for name in os.read_dir(&from)? {
            let (from, to) = (from.join(&name), to.join(&name));
            let copied = fs::symlink_metadata(&from).and_then(|info| {
                if info.is_dir() {
                    fs::create_dir(&to).map(|()| true)
                } else if info.is_symlink() {
                    let made = fs::read_link(&from).and_then(|target| symlink(&target, &to));
                    made.map(|()| false)
                } else {
                    fs::copy(&from, &to).map(|_| false)
                }
            });
            if copied? {
                folders.push((from, to));
            }
        }
    }
    Ok(())
}

#[cfg(unix)]
fn symlink(target: &Path, link: &Path) -> io::Result<()> {
    std::os::unix::fs::symlink(target, link)
}

/// Not every user may make one. The archive for Windows has none. Windows takes a link with `/` in it, and cannot follow
/// it then.
#[cfg(windows)]
fn symlink(target: &Path, link: &Path) -> io::Result<()> {
    let target: std::path::PathBuf = target.components().collect();
    std::os::windows::fs::symlink_file(target, link)
}

#[cfg(test)]
mod tests;
