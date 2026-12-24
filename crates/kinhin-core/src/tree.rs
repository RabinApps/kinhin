//! Files by an open folder and a name in it, for folders that somebody else can change meanwhile.
//!
//! A path is looked up anew at each call, so a link that is put in the place of one of its folders leads elsewhere. Here every
//! step opens one name below a folder that is already open, and never follows a link. What was checked is then what is used.

use std::ffi::{CStr, OsStr, OsString};
use std::fs::{File, Permissions};
use std::io;
use std::os::unix::ffi::{OsStrExt, OsStringExt};
use std::os::unix::fs::{MetadataExt, PermissionsExt, fchown};
use std::path::Path;

use rustix::fs::{AtFlags, CWD, Dir, FileType, Mode, OFlags};

use crate::os::FileKind;

/// How to open a name in a folder. A link is an error with each.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum OpenIn {
    /// A folder.
    Folder,
    /// Read a file, without waiting for a writer when it is a FIFO.
    Read,
    /// Write a new file that only its owner can use. There must be nothing with this name.
    CreateNew,
}

/// What a file or a folder is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Held {
    /// What kind it is. Only [`Tree::look`] finds a link.
    pub kind: FileKind,
    /// The user id of its owner.
    pub owner: u32,
    /// The id of its group.
    pub group: u32,
    /// Its permission bits (`0o7777`).
    pub mode: u32,
    /// Its number on its disk.
    pub inode: u64,
}

/// Files by their folder. [`SystemTree`] is the real one.
#[allow(
    clippy::missing_errors_doc,
    reason = "each method fails when the machine refuses the call"
)]
pub trait Tree: Send + Sync {
    /// Opens the folder at `path`, which is no link itself.
    fn start(&self, path: &Path) -> io::Result<File>;
    /// Opens `name` in `folder`.
    fn open(&self, folder: &File, name: &OsStr, how: OpenIn) -> io::Result<File>;
    /// The names in `folder`, in no particular order.
    fn names(&self, folder: &File) -> io::Result<Vec<OsString>>;
    /// Describes `name` in `folder` without opening it, also when it is a link.
    fn look(&self, folder: &File, name: &OsStr) -> io::Result<Held>;
    /// Describes an open file or folder.
    fn describe(&self, file: &File) -> io::Result<Held>;
    /// Makes the folder `name` that only its owner can use. There must be nothing with this name.
    fn create_folder(&self, folder: &File, name: &OsStr) -> io::Result<()>;
    /// Makes the link `name` to `target`.
    fn create_link(&self, folder: &File, name: &OsStr, target: &OsStr) -> io::Result<()>;
    /// Where the link `name` leads.
    fn read_link(&self, folder: &File, name: &OsStr) -> io::Result<OsString>;
    /// Renames `from` to `to` in the same folder, and replaces what is there.
    fn rename(&self, folder: &File, from: &OsStr, to: &OsStr) -> io::Result<()>;
    /// Removes a file or a link.
    fn remove_file(&self, folder: &File, name: &OsStr) -> io::Result<()>;
    /// Removes an empty folder.
    fn remove_folder(&self, folder: &File, name: &OsStr) -> io::Result<()>;
    /// Gives an open file or folder to a user and a group.
    fn give(&self, file: &File, owner: u32, group: u32) -> io::Result<()>;
    /// Sets the permission bits of an open file or folder.
    fn set_mode(&self, file: &File, mode: u32) -> io::Result<()>;
}

/// The disk of this machine.
#[derive(Clone, Copy, Debug, Default)]
pub struct SystemTree;

const FOLDER: OFlags = OFlags::RDONLY
    .union(OFlags::DIRECTORY)
    .union(OFlags::NOFOLLOW)
    .union(OFlags::CLOEXEC);

impl Tree for SystemTree {
    fn start(&self, path: &Path) -> io::Result<File> {
        let opened = rustix::fs::openat(CWD, path, FOLDER, Mode::empty());
        opened.map(File::from).map_err(io::Error::from)
    }

    fn open(&self, folder: &File, name: &OsStr, how: OpenIn) -> io::Result<File> {
        let flags = match how {
            OpenIn::Folder => FOLDER,
            OpenIn::Read => OFlags::RDONLY | OFlags::NONBLOCK | OFlags::NOFOLLOW | OFlags::CLOEXEC,
            OpenIn::CreateNew => OFlags::WRONLY | OFlags::CREATE | OFlags::EXCL | OFlags::NOFOLLOW | OFlags::CLOEXEC,
        };
        let opened = rustix::fs::openat(folder, name, flags, Mode::RUSR | Mode::WUSR);
        opened.map(File::from).map_err(io::Error::from)
    }

    fn names(&self, folder: &File) -> io::Result<Vec<OsString>> {
        let name = |name: &CStr| OsStr::from_bytes(name.to_bytes()).to_owned();
        let listed: Result<Vec<_>, _> = Dir::read_from(folder).and_then(|entries| {
            entries
                .map(|entry| entry.map(|entry| name(entry.file_name())))
                .collect()
        });
        listed.map_err(io::Error::from).map(|mut names| {
            names.retain(|name| name != "." && name != "..");
            names
        })
    }

    #[allow(
        clippy::useless_conversion,
        reason = "the numbers of macOS are smaller than those of Linux"
    )]
    fn look(&self, folder: &File, name: &OsStr) -> io::Result<Held> {
        let found = rustix::fs::statat(folder, name, AtFlags::SYMLINK_NOFOLLOW);
        found.map_err(io::Error::from).map(|found| Held {
            kind: match FileType::from_raw_mode(found.st_mode) {
                FileType::RegularFile => FileKind::Regular,
                FileType::Directory => FileKind::Directory,
                FileType::Symlink => FileKind::Symlink,
                _ => FileKind::Other,
            },
            owner: found.st_uid,
            group: found.st_gid,
            mode: u32::from(found.st_mode) & 0o7777,
            inode: found.st_ino,
        })
    }

    fn describe(&self, file: &File) -> io::Result<Held> {
        file.metadata().map(|found| Held {
            kind: if found.is_dir() {
                FileKind::Directory
            } else if found.is_file() {
                FileKind::Regular
            } else {
                FileKind::Other
            },
            owner: found.uid(),
            group: found.gid(),
            mode: found.mode() & 0o7777,
            inode: found.ino(),
        })
    }

    fn create_folder(&self, folder: &File, name: &OsStr) -> io::Result<()> {
        rustix::fs::mkdirat(folder, name, Mode::RWXU).map_err(io::Error::from)
    }

    fn create_link(&self, folder: &File, name: &OsStr, target: &OsStr) -> io::Result<()> {
        rustix::fs::symlinkat(target, folder, name).map_err(io::Error::from)
    }

    fn read_link(&self, folder: &File, name: &OsStr) -> io::Result<OsString> {
        let target = rustix::fs::readlinkat(folder, name, Vec::new());
        let target = target.map(|target| OsString::from_vec(target.into_bytes()));
        target.map_err(io::Error::from)
    }

    fn rename(&self, folder: &File, from: &OsStr, to: &OsStr) -> io::Result<()> {
        rustix::fs::renameat(folder, from, folder, to).map_err(io::Error::from)
    }

    fn remove_file(&self, folder: &File, name: &OsStr) -> io::Result<()> {
        rustix::fs::unlinkat(folder, name, AtFlags::empty()).map_err(io::Error::from)
    }

    fn remove_folder(&self, folder: &File, name: &OsStr) -> io::Result<()> {
        rustix::fs::unlinkat(folder, name, AtFlags::REMOVEDIR).map_err(io::Error::from)
    }

    fn give(&self, file: &File, owner: u32, group: u32) -> io::Result<()> {
        fchown(file, Some(owner), Some(group))
    }

    fn set_mode(&self, file: &File, mode: u32) -> io::Result<()> {
        file.set_permissions(Permissions::from_mode(mode))
    }
}

#[cfg(test)]
mod tests {
    use std::fs;
    use std::io::{Read, Write};
    use std::os::unix::fs::symlink;
    use std::os::unix::net::UnixListener;

    use tempfile::TempDir;

    use super::*;

    const TREE: SystemTree = SystemTree;

    fn name(text: &str) -> &OsStr {
        OsStr::new(text)
    }

    #[test]
    fn files_and_folders_are_made_used_and_removed() {
        let place = TempDir::new().unwrap();
        let top = TREE.start(place.path()).unwrap();
        TREE.create_folder(&top, name("a")).unwrap();
        let folder = TREE.open(&top, name("a"), OpenIn::Folder).unwrap();
        let mut file = TREE.open(&folder, name("f"), OpenIn::CreateNew).unwrap();
        file.write_all(b"text").unwrap();
        TREE.set_mode(&file, 0o640).unwrap();
        let made = TREE.describe(&file).unwrap();
        TREE.give(&file, made.owner, made.group).unwrap();
        assert_eq!((made.kind, made.mode), (FileKind::Regular, 0o640));
        assert!(TREE.open(&folder, name("f"), OpenIn::CreateNew).is_err());
        TREE.rename(&folder, name("f"), name("g")).unwrap();
        let mut text = String::new();
        let mut file = TREE.open(&folder, name("g"), OpenIn::Read).unwrap();
        file.read_to_string(&mut text).unwrap();
        assert_eq!(text, "text");
        assert_eq!(TREE.names(&folder).unwrap(), ["g"]);
        assert_eq!(TREE.describe(&folder).unwrap().kind, FileKind::Directory);
        assert!(TREE.remove_folder(&top, name("a")).is_err());
        TREE.remove_file(&folder, name("g")).unwrap();
        TREE.remove_folder(&top, name("a")).unwrap();
        assert!(TREE.names(&top).unwrap().is_empty());
    }

    #[test]
    fn no_link_is_followed() {
        let place = TempDir::new().unwrap();
        fs::create_dir(place.path().join("folder")).unwrap();
        fs::write(place.path().join("file"), "").unwrap();
        symlink("folder", place.path().join("to-folder")).unwrap();
        let top = TREE.start(place.path()).unwrap();
        TREE.create_link(&top, name("to-file"), name("file")).unwrap();
        assert_eq!(TREE.read_link(&top, name("to-file")).unwrap(), "file");
        assert!(TREE.open(&top, name("to-folder"), OpenIn::Folder).is_err());
        assert!(TREE.open(&top, name("to-file"), OpenIn::Read).is_err());
        assert!(TREE.open(&top, name("to-file"), OpenIn::CreateNew).is_err());
        assert!(TREE.start(&place.path().join("to-folder")).is_err());
    }

    #[test]
    fn every_kind_is_told() {
        // A socket has a short path only.
        let place = TempDir::new_in("/tmp").unwrap();
        fs::create_dir(place.path().join("folder")).unwrap();
        fs::write(place.path().join("file"), "").unwrap();
        symlink("nowhere", place.path().join("link")).unwrap();
        let _socket = UnixListener::bind(place.path().join("socket")).unwrap();
        let top = TREE.start(place.path()).unwrap();
        for (entry, kind) in [
            ("folder", FileKind::Directory),
            ("file", FileKind::Regular),
            ("link", FileKind::Symlink),
            ("socket", FileKind::Other),
        ] {
            assert_eq!(TREE.look(&top, name(entry)).unwrap().kind, kind);
        }
        let file = TREE.open(&top, name("file"), OpenIn::Read).unwrap();
        assert_eq!(TREE.look(&top, name("file")).unwrap(), TREE.describe(&file).unwrap());
        assert!(TREE.look(&top, name("none")).is_err());
        let null = File::open("/dev/null").unwrap();
        assert_eq!(TREE.describe(&null).unwrap().kind, FileKind::Other);
    }
}
