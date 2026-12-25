//! Emptying a folder where it is, for the folders that a guest could write to: the runner's sandbox has each of them
//! mounted, and would keep the old one under a new name. `OutsideRunnerShares+InPlace.swift`.
//!
//! Nothing is followed. The folder is opened by a path with no link in it, everything below it by the folder it is in. A
//! link is removed as a link. A folder that its owner may not read is given back to its owner by what was opened, never
//! by a name. Another file system is refused: what is on it is not the step's. A tree deeper than [`DEEPEST`] is moved up
//! bit by bit, so it needs no more open folders than that, and the names are read in portions, so it needs little memory.

use std::ffi::{CStr, CString};
use std::fs::{Permissions, set_permissions};
use std::io;
use std::os::fd::{AsFd, AsRawFd, OwnedFd};
use std::os::unix::fs::PermissionsExt;

use kinhin_core::os::{Os, SystemOs};
use rustix::fs::{AtFlags, CWD, Dir, Mode, OFlags, ResolveFlags, Stat, fstat, openat, openat2, renameat, unlinkat};
use rustix::io::Errno;

const DEEPEST: usize = 64;
/// How many names are read at once.
const PORTION: usize = 1024;

/// Opens `path`, an absolute one, and fails when any part of it is a link. Fails on a kernel before 5.6 too.
pub(super) fn open_without_links(path: &str, flags: OFlags) -> io::Result<OwnedFd> {
    let flags = flags | OFlags::CLOEXEC;
    Ok(openat2(CWD, path, flags, Mode::empty(), ResolveFlags::NO_SYMLINKS)?)
}

/// Empties the folder at `path` and leaves the folder itself.
pub(super) fn empty_in_place(path: &str) -> io::Result<()> {
    let place = open_without_links(path, OFlags::PATH | OFlags::DIRECTORY);
    place.and_then(|place| own(&place, None)).and_then(|(top, device)| {
        let emptying = Emptying { top: &top, device };
        emptying.empty(&top, 1)
    })
}

/// Gives `place` the rights `mode`: what was opened, whatever has its name or is mounted on it by now.
pub(super) fn set_mode(place: &OwnedFd, mode: u32) -> io::Result<()> {
    let itself = format!("/proc/self/fd/{}", place.as_raw_fd());
    set_permissions(itself, Permissions::from_mode(mode))
}

/// The way to read the folder that `place` stands for, with every right of its owner, and its file system, which has to
/// be `expected`.
fn own(place: &OwnedFd, expected: Option<u64>) -> io::Result<(OwnedFd, u64)> {
    fstat(place)
        .map_err(io::Error::from)
        .and_then(|info| own_known(place, &info, expected))
}

fn own_known(place: &OwnedFd, info: &Stat, expected: Option<u64>) -> io::Result<(OwnedFd, u64)> {
    if expected.is_some_and(|expected| expected != info.st_dev) {
        return Err(io::Error::other("a file system is mounted in a folder of the step"));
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

struct Emptying<'a> {
    top: &'a OwnedFd,
    device: u64,
}

impl Emptying<'_> {
    fn empty(&self, folder: &OwnedFd, depth: usize) -> io::Result<()> {
        loop {
            let removed = names(folder).and_then(|names| {
                let mut each = names.iter();
                let all = each.try_for_each(|name| unless_gone(self.remove(folder, name, depth)));
                all.map(|()| names.len())
            });
            if removed? == 0 {
                return Ok(());
            }
        }
    }

    fn remove(&self, folder: &OwnedFd, name: &CStr, depth: usize) -> io::Result<()> {
        if unlinkat(folder, name, AtFlags::empty()).is_ok() {
            return Ok(());
        }
        let flags = OFlags::PATH | OFlags::DIRECTORY | OFlags::NOFOLLOW | OFlags::CLOEXEC;
        let place = openat(folder, name, flags, Mode::empty())?;
        let (child, _) = own(&place, Some(self.device))?;
        if depth >= DEEPEST {
            return fresh_name().and_then(|fresh| renameat(folder, name, self.top, fresh).map_err(io::Error::from));
        }
        let emptied = self.empty(&child, depth + 1);
        emptied.and_then(|()| unlinkat(folder, name, AtFlags::REMOVEDIR).map_err(io::Error::from))
    }
}

/// Some names in `folder`, as the bytes they are: a guest can give one that is no text.
fn names(folder: impl AsFd) -> io::Result<Vec<CString>> {
    let names = Dir::read_from(folder).and_then(|entries| {
        let names = entries.map(|entry| entry.map(|entry| entry.file_name().to_owned()));
        let is_real = |name: &Result<CString, Errno>| !name.as_deref().is_ok_and(|name| [c".", c".."].contains(&name));
        names.filter(is_real).take(PORTION).collect()
    });
    Ok(names?)
}

/// One that a guest cannot have taken before.
fn fresh_name() -> io::Result<String> {
    let mut bytes = [0; 16];
    let made = SystemOs.random(&mut bytes);
    made.map(|()| format!(".kinhin-up-{:032x}", u128::from_ne_bytes(bytes)))
}

/// Something that went by itself is removed too.
fn unless_gone(removed: io::Result<()>) -> io::Result<()> {
    match removed {
        Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(()),
        other => other,
    }
}

#[cfg(test)]
mod tests {
    use std::fs;

    use super::*;

    #[test]
    fn another_file_system_and_what_cannot_go_stop_it() {
        let folder = tempfile::tempdir().unwrap();
        fs::create_dir_all(folder.path().join("a/b")).unwrap();
        let folder = folder.path().canonicalize().unwrap();
        let place = open_without_links(folder.to_str().unwrap(), OFlags::PATH).unwrap();
        let (top, device) = own(&place, None).unwrap();
        let emptying = Emptying {
            top: &top,
            device: device + 1,
        };
        let refused = emptying.empty(&top, 1).unwrap_err();
        assert_eq!(refused.to_string(), "a file system is mounted in a folder of the step");
        assert!(folder.join("a/b").exists());

        let gone = |kind: io::ErrorKind| unless_gone(Err(kind.into())).map_err(|error| error.kind());
        assert_eq!(gone(io::ErrorKind::NotFound), Ok(()));
        assert_eq!(gone(io::ErrorKind::ResourceBusy), Err(io::ErrorKind::ResourceBusy));
        // A name that is neither a file nor a folder of `top`.
        let error = emptying.remove(&top, c"missing", 1).unwrap_err();
        assert_eq!(error.kind(), io::ErrorKind::NotFound);
        // Not a folder: it has no names.
        let file = open_without_links("/proc/version", OFlags::RDONLY).unwrap();
        names(&file).unwrap_err();
    }
}
