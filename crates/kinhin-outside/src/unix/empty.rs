//! Emptying a folder where it is, for the folders that a guest could write to: the runner's sandbox has each of them
//! mounted, and would keep the old one under a new name. `OutsideRunnerShares+InPlace.swift`.
//!
//! Nothing is followed. The folder is opened by a path with no link in it, everything below it by the folder it is in.
//! A link is removed as a link. A folder that its owner may not read is given back to its owner, never through a link.
//! Another file system is refused: what is on it is not the step's. A tree deeper than [`DEEPEST`] is moved up bit by
//! bit, so it needs no more open folders than that, and the names are read in portions, so it needs little memory.

use std::ffi::{CStr, CString};
use std::io;
use std::os::fd::{AsFd, OwnedFd};

use kinhin_core::os::{Os, SystemOs};
use rustix::fs::{AtFlags, Dev, Dir, renameat, unlinkat};
use rustix::io::Errno;

#[cfg(target_os = "linux")]
use crate::linux::empty as system;
#[cfg(not(target_os = "linux"))]
use crate::mac::empty as system;

use system::{open_child, open_top};
pub(crate) use system::{open_folder, open_without_links};

const DEEPEST: usize = 64;
/// How many names are read at once.
const PORTION: usize = 1024;

/// Empties the folder at `path` and leaves the folder itself.
pub(crate) fn empty_in_place(path: &str) -> io::Result<()> {
    open_top(path).and_then(|(top, device)| {
        let emptying = Emptying { top: &top, device };
        emptying.empty(&top, 1)
    })
}

/// What is on it is not the step's.
pub(crate) fn other_file_system() -> io::Error {
    io::Error::other("a file system is mounted in a folder of the step")
}

struct Emptying<'a> {
    top: &'a OwnedFd,
    device: Dev,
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
        let child = open_child(folder, name, self.device)?;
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
        let (top, device) = open_top(folder.to_str().unwrap()).unwrap();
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
        let path = folder.join("file");
        let file = fs::File::create(&path).unwrap();
        names(&file).unwrap_err();
    }
}
