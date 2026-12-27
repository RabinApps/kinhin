//! Opening folders that others can write to, by what they are and not by their names. Only Linux can do both at once.

use std::ffi::CStr;
use std::fs::{Permissions, set_permissions};
use std::io;
use std::os::fd::{AsRawFd, OwnedFd};
use std::os::unix::fs::PermissionsExt;

use rustix::fs::{CWD, Dev, Mode, OFlags, ResolveFlags, Stat, fstat, openat, openat2};

use crate::unix::empty::other_file_system;

/// Opens `path`, an absolute one, and fails when any part of it is a link. Fails on a kernel before 5.6 too.
pub(crate) fn open_without_links(path: &str, flags: OFlags) -> io::Result<OwnedFd> {
    let flags = flags | OFlags::CLOEXEC;
    Ok(openat2(CWD, path, flags, Mode::empty(), ResolveFlags::NO_SYMLINKS)?)
}

/// The folder at `path`, whatever its rights are, when no part of the path is a link.
pub(crate) fn open_folder(path: &str) -> io::Result<OwnedFd> {
    open_without_links(path, OFlags::PATH | OFlags::DIRECTORY)
}

/// The folder at `path` with every right of its owner, to read its names, and its file system.
pub(crate) fn open_top(path: &str) -> io::Result<(OwnedFd, Dev)> {
    open_folder(path).and_then(|place| own(&place, None))
}

/// The folder `name` in `folder` with every right of its owner, to read its names. It has to be on the file system `device`.
pub(crate) fn open_child(folder: &OwnedFd, name: &CStr, device: Dev) -> io::Result<OwnedFd> {
    let flags = OFlags::PATH | OFlags::DIRECTORY | OFlags::NOFOLLOW | OFlags::CLOEXEC;
    let place = openat(folder, name, flags, Mode::empty()).map_err(io::Error::from);
    place.and_then(|place| own(&place, Some(device)).map(|(folder, _)| folder))
}

/// Gives `place` the rights `mode`: what was opened, whatever has its name or is mounted on it by now.
pub(crate) fn set_mode(place: &OwnedFd, mode: u32) -> io::Result<()> {
    let itself = format!("/proc/self/fd/{}", place.as_raw_fd());
    set_permissions(itself, Permissions::from_mode(mode))
}

/// The way to read the folder that `place` stands for, with every right of its owner, and its file system, which has to
/// be `expected`.
fn own(place: &OwnedFd, expected: Option<Dev>) -> io::Result<(OwnedFd, Dev)> {
    fstat(place)
        .map_err(io::Error::from)
        .and_then(|info| own_known(place, &info, expected))
}

fn own_known(place: &OwnedFd, info: &Stat, expected: Option<Dev>) -> io::Result<(OwnedFd, Dev)> {
    if expected.is_some_and(|expected| expected != info.st_dev) {
        return Err(other_file_system());
    }
    let mode = info.st_mode & 0o7777;
    let owned = if mode & 0o700 == 0o700 {
        Ok(())
    } else {
        set_mode(place, mode | 0o700)
    };
    owned.and_then(|()| {
        let flags = OFlags::RDONLY | OFlags::DIRECTORY | OFlags::CLOEXEC;
        let folder = openat(place, c".", flags, Mode::empty());
        folder.map(|folder| (folder, info.st_dev)).map_err(io::Error::from)
    })
}
