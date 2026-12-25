//! The calls that differ on macOS and Linux. Locks are `flock`, never `fcntl` record locks, because the Swift engine takes
//! `flock` on the same files.

#[cfg(target_os = "macos")]
use std::ffi::OsString;
use std::fs::{self, DirBuilder, File, Metadata, OpenOptions, Permissions};
use std::io;
#[cfg(target_os = "macos")]
use std::os::unix::ffi::OsStringExt;
use std::os::unix::fs::{DirBuilderExt, FileExt, MetadataExt, OpenOptionsExt, PermissionsExt};
use std::path::Path;

#[cfg(target_os = "macos")]
use objc2::rc::autoreleasepool;
#[cfg(target_os = "macos")]
use objc2_foundation::{NSArray, NSNumber, NSString, NSURL};
use rustix::fs::{Access, FlockOperation, OFlags, StatVfsMountFlags, access, flock, statvfs};

use super::{DiskSpace, FileKind, Volume};

pub(super) fn without_blocking(options: &mut OpenOptions) -> &mut OpenOptions {
    options.custom_flags(OFlags::NONBLOCK.bits().cast_signed())
}

pub(super) fn with_mode(options: &mut OpenOptions, mode: u32) -> &mut OpenOptions {
    options.mode(mode)
}

/// What a file that is neither a directory nor a symbolic link is.
pub(super) fn file_kind(metadata: &Metadata) -> FileKind {
    if metadata.is_file() {
        FileKind::Regular
    } else {
        FileKind::Other
    }
}

pub(super) fn owner(metadata: &Metadata) -> u32 {
    metadata.uid()
}

pub(super) fn group(metadata: &Metadata) -> u32 {
    metadata.gid()
}

pub(super) fn mode(metadata: &Metadata) -> u32 {
    metadata.mode() & 0o7777
}

pub(super) fn write_at(file: &File, data: &[u8], offset: u64) -> io::Result<usize> {
    file.write_at(data, offset)
}

pub(super) fn create_dir(path: &Path, mode: u32) -> io::Result<()> {
    DirBuilder::new().mode(mode).create(path)
}

pub(super) fn set_mode(path: &Path, mode: u32) -> io::Result<()> {
    fs::set_permissions(path, Permissions::from_mode(mode))
}

pub(super) fn set_file_mode(file: &File, mode: u32) -> io::Result<()> {
    file.set_permissions(Permissions::from_mode(mode))
}

pub(super) fn check_executable(path: &Path) -> io::Result<()> {
    access(path, Access::EXEC_OK).map_err(io::Error::from)
}

pub(super) fn lock_exclusive(file: &File) -> io::Result<()> {
    flock(file, FlockOperation::LockExclusive).map_err(io::Error::from)
}

pub(super) fn try_lock_exclusive(file: &File) -> io::Result<()> {
    flock(file, FlockOperation::NonBlockingLockExclusive).map_err(io::Error::from)
}

pub(super) fn try_lock_shared(file: &File) -> io::Result<()> {
    flock(file, FlockOperation::NonBlockingLockShared).map_err(io::Error::from)
}

pub(super) fn disk_space(path: &Path) -> io::Result<DiskSpace> {
    statvfs(path).map_err(io::Error::from).map(|stat| {
        let available = stat.f_bavail.saturating_mul(stat.f_frsize);
        DiskSpace {
            available,
            after_cleanup: after_cleanup(path, available),
            total: stat.f_blocks.saturating_mul(stat.f_frsize),
        }
    })
}

pub(super) fn is_read_only_volume(path: &Path) -> io::Result<bool> {
    statvfs(path)
        .map_err(io::Error::from)
        .map(|stat| stat.f_flag.contains(StatVfsMountFlags::RDONLY))
}

/// The highest folder above `path` that is on the same device.
#[cfg(not(target_os = "macos"))]
pub(super) fn volume(path: &Path) -> io::Result<Volume> {
    let real = fs::canonicalize(path)?;
    let device = |folder: &Path| fs::metadata(folder).ok().map(|found| found.dev());
    let own = device(&real);
    let top = real.ancestors().take_while(|folder| device(folder) == own).last();
    Ok(Volume {
        mount_point: top.unwrap_or(&real).to_path_buf(),
        ignores_ownership: false,
    })
}

#[cfg(target_os = "macos")]
pub(super) fn volume(path: &Path) -> io::Result<Volume> {
    /// `MNT_IGNORE_OWNERSHIP` of `<sys/mount.h>`.
    const IGNORE_OWNERSHIP: u32 = 0x0020_0000;
    let stat = rustix::fs::statfs(path).map_err(io::Error::from)?;
    let name = stat.f_mntonname.iter().take_while(|byte| **byte != 0);
    let name: Vec<u8> = name.map(|byte| byte.cast_unsigned()).collect();
    Ok(Volume {
        mount_point: OsString::from_vec(name).into(),
        ignores_ownership: stat.f_flags & IGNORE_OWNERSHIP != 0,
    })
}

#[cfg(not(target_os = "macos"))]
fn after_cleanup(_path: &Path, available: u64) -> u64 {
    available
}

/// `volumeAvailableCapacityForImportantUsage` in Swift. A `NSURL` remembers its values, so this makes a new one each time.
#[cfg(target_os = "macos")]
fn after_cleanup(path: &Path, _available: u64) -> u64 {
    // The text of the constant with this name, which only unsafe code can read.
    let key = NSString::from_str("NSURLVolumeAvailableCapacityForImportantUsageKey");
    // The threads of the async runtime have no pool of their own, so what Foundation makes here would stay for ever.
    autoreleasepool(|_| {
        NSURL::from_file_path(path)
            .and_then(|url| url.resourceValuesForKeys_error(&NSArray::from_slice(&[&*key])).ok())
            .and_then(|values| values.objectForKey(&key))
            .and_then(|value| value.downcast::<NSNumber>().ok())
            .map_or(0, |bytes| bytes.as_u64())
    })
}

pub(super) fn effective_user() -> u32 {
    rustix::process::geteuid().as_raw()
}
