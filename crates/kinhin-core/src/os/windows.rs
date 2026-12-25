//! The calls that differ on Windows. It has no permission bits and no user ids: what keeps kinhin's files private is that
//! `%LOCALAPPDATA%` only admits its user. Locks are the standard library's and are never shared with the Swift engine.

use std::fs::{self, DirBuilder, File, Metadata, OpenOptions};
use std::io;
use std::os::windows::fs::FileExt;
use std::path::Path;

use super::{DiskSpace, FileKind, Volume};

pub(super) fn without_blocking(options: &mut OpenOptions) -> &mut OpenOptions {
    options
}

pub(super) fn with_mode(options: &mut OpenOptions, _mode: u32) -> &mut OpenOptions {
    options
}

/// What a file that is neither a directory nor a symbolic link is.
pub(super) fn file_kind(_metadata: &Metadata) -> FileKind {
    FileKind::Regular
}

pub(super) fn owner(_metadata: &Metadata) -> u32 {
    0
}

pub(super) fn group(_metadata: &Metadata) -> u32 {
    0
}

pub(super) fn mode(_metadata: &Metadata) -> u32 {
    0
}

pub(super) fn write_at(file: &File, data: &[u8], offset: u64) -> io::Result<usize> {
    file.seek_write(data, offset)
}

pub(super) fn create_dir(path: &Path, _mode: u32) -> io::Result<()> {
    DirBuilder::new().create(path)
}

#[allow(clippy::unnecessary_wraps, reason = "the same signature as on Unix")]
pub(super) fn set_mode(_path: &Path, _mode: u32) -> io::Result<()> {
    Ok(())
}

#[allow(clippy::unnecessary_wraps, reason = "the same signature as on Unix")]
pub(super) fn set_file_mode(_file: &File, _mode: u32) -> io::Result<()> {
    Ok(())
}

pub(super) fn check_executable(path: &Path) -> io::Result<()> {
    fs::metadata(path).map(drop)
}

pub(super) fn lock_exclusive(file: &File) -> io::Result<()> {
    file.lock()
}

pub(super) fn try_lock_exclusive(file: &File) -> io::Result<()> {
    file.try_lock().map_err(io::Error::from)
}

pub(super) fn try_lock_shared(file: &File) -> io::Result<()> {
    file.try_lock_shared().map_err(io::Error::from)
}

pub(super) fn disk_space(path: &Path) -> io::Result<DiskSpace> {
    let (mut available, mut total) = (0, 0);
    winsafe::GetDiskFreeSpaceEx(
        Some(&path.to_string_lossy()),
        Some(&mut available),
        Some(&mut total),
        None,
    )
    .map_err(|error| io::Error::from_raw_os_error(error.raw().cast_signed()))
    .map(|()| DiskSpace {
        available,
        after_cleanup: available,
        total,
    })
}

#[allow(clippy::unnecessary_wraps, reason = "the call can fail on the other systems")]
pub(super) fn is_read_only_volume(_path: &Path) -> io::Result<bool> {
    Ok(false)
}

/// The drive. A folder that another volume is mounted at counts as one of the drive: nothing asks about those yet.
pub(super) fn volume(path: &Path) -> io::Result<Volume> {
    let real = fs::canonicalize(path)?;
    Ok(Volume {
        mount_point: real.ancestors().last().unwrap_or(&real).to_path_buf(),
        ignores_ownership: false,
    })
}

pub(super) fn effective_user() -> u32 {
    0
}
