//! Opening folders that others can write to on a Mac, where a folder that its owner may not read cannot be opened first and
//! given back afterwards. It is given back by its name in the folder it is in, never through a link. What has the name by
//! then is in the same folder of the step, and a guest cannot put anything of this Mac there but a link.

use std::ffi::{CStr, CString};
use std::io;
use std::os::fd::OwnedFd;

use rustix::fs::{AtFlags, CWD, Dev, Mode, OFlags, chmodat, fstat, openat, statat};

use crate::unix::empty::other_file_system;

/// Opens `path`, an absolute one, and fails when any part of it is a link.
pub(crate) fn open_without_links(path: &str, flags: OFlags) -> io::Result<OwnedFd> {
    let flags = flags | OFlags::NOFOLLOW_ANY | OFlags::CLOEXEC;
    Ok(openat(CWD, path, flags, Mode::empty())?)
}

/// The folder at `path`, which its owner has to be allowed to read, when no part of the path is a link.
pub(crate) fn open_folder(path: &str) -> io::Result<OwnedFd> {
    open_without_links(path, OFlags::RDONLY | OFlags::DIRECTORY)
}

/// The folder at `path` with every right of its owner, to read its names, and its file system.
pub(crate) fn open_top(path: &str) -> io::Result<(OwnedFd, Dev)> {
    let (parent, name) = path.rsplit_once('/').unwrap_or_default();
    let name = CString::new(name).map_err(io::Error::from);
    name.and_then(|name| open_folder(parent).and_then(|parent| open_owned(&parent, &name)))
}

/// The folder `name` in `folder` with every right of its owner, to read its names. It has to be on the file system `device`.
pub(crate) fn open_child(folder: &OwnedFd, name: &CStr, device: Dev) -> io::Result<OwnedFd> {
    open_owned(folder, name).and_then(|(child, found)| {
        if found == device {
            Ok(child)
        } else {
            Err(other_file_system())
        }
    })
}

fn open_owned(folder: &OwnedFd, name: &CStr) -> io::Result<(OwnedFd, Dev)> {
    let opened = statat(folder, name, AtFlags::SYMLINK_NOFOLLOW).and_then(|info| {
        let mode = Mode::from_raw_mode(info.st_mode);
        let owned = if mode.contains(Mode::RWXU) {
            Ok(())
        } else {
            chmodat(folder, name, mode | Mode::RWXU, AtFlags::SYMLINK_NOFOLLOW)
        };
        owned.and_then(|()| {
            let flags = OFlags::RDONLY | OFlags::DIRECTORY | OFlags::NOFOLLOW | OFlags::CLOEXEC;
            let child = openat(folder, name, flags, Mode::empty());
            child.and_then(|child| fstat(&child).map(|info| (child, info.st_dev)))
        })
    });
    opened.map_err(io::Error::from)
}
