//! The files that kinhin keeps where only an administrator can write, and what root does with them.
//!
//! Every path is walked from the top, one open folder after the other. A link anywhere is refused, and so is a folder that
//! another user than root owns or can write: whoever can write a folder can put something else in it while root looks away.

use std::ffi::OsStr;
use std::fs::File;
use std::io::{self, ErrorKind, Read, Write};
use std::path::Path;
use std::sync::Arc;

use kinhin_core::os::FileKind;
use kinhin_core::tree::{Held, OpenIn, Tree};

/// Who root is.
pub(super) const ROOT: u32 = 0;
/// Nobody but the owner may have these bits.
const WRITABLE_BY_OTHERS: u32 = 0o022;
/// No file of kinhin's is larger.
const LARGEST: u64 = 4 * 1024 * 1024;

/// Why something with the files or users of root did not work. For people.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
#[error("{0}")]
pub struct UsersError(pub String);

pub(super) type Done<T = ()> = Result<T, UsersError>;

pub(super) fn refused<T>(why: impl Into<String>) -> Done<T> {
    Err(UsersError(why.into()))
}

/// For `map_err`.
pub(super) fn failed(what: String) -> impl FnOnce(io::Error) -> UsersError {
    move |error| UsersError(format!("{what}: {error}"))
}

/// What a command works with that may run as root.
#[derive(Clone)]
pub struct RootHost {
    /// The disk.
    pub tree: Arc<dyn Tree>,
    /// Who runs the command.
    pub effective_user: u32,
}

impl RootHost {
    /// Whether this is root. `command` is what to run as root instead.
    pub(super) fn require(&self, command: &str) -> Result<(), String> {
        if self.effective_user == ROOT {
            return Ok(());
        }
        Err(format!(r#"this needs root: sudo "$(command -v kinhin)" {command}"#))
    }
}

/// Who a file belongs to, and what they and others may do with it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct Access {
    pub(super) owner: u32,
    pub(super) group: u32,
    pub(super) mode: u32,
}

impl Access {
    pub(super) const fn of_root(mode: u32) -> Self {
        Self {
            owner: ROOT,
            group: ROOT,
            mode,
        }
    }
}

/// Whether only root can change it.
pub(super) const fn is_roots(held: &Held) -> bool {
    held.owner == ROOT && held.mode & WRITABLE_BY_OTHERS == 0
}

/// The files of root on one disk.
#[derive(Clone, Copy)]
pub(super) struct RootFiles<'a>(pub(super) &'a dyn Tree);

/// The folder and the name of an absolute path.
fn split(path: &str) -> (&str, &OsStr) {
    let (folder, name) = path.rsplit_once('/').unwrap_or_default();
    (folder, OsStr::new(name))
}

impl RootFiles<'_> {
    /// Opens the folder at `path`, which only root can change, as every one on the way. `None` when it is not there.
    fn find_folder(&self, path: &str) -> Done<Option<File>> {
        let mut folder = self.0.start(Path::new("/")).map_err(failed("opening /".to_owned()))?;
        let mut walked = String::new();
        for name in path.split('/').filter(|name| !name.is_empty()) {
            walked = format!("{walked}/{name}");
            folder = match self.0.open(&folder, OsStr::new(name), OpenIn::Folder) {
                Err(error) if error.kind() == ErrorKind::NotFound => return Ok(None),
                opened => opened.map_err(failed(format!("opening the folder {walked}")))?,
            };
            let held = self
                .0
                .describe(&folder)
                .map_err(failed(format!("looking at {walked}")))?;
            if !is_roots(&held) {
                return refused(format!(
                    "{walked} is not a folder only root can change, so it is not used"
                ));
            }
        }
        Ok(Some(folder))
    }

    fn folder(&self, path: &str) -> Done<File> {
        let found = self.find_folder(path)?;
        found.ok_or_else(|| UsersError(format!("{path} is missing")))
    }

    /// What is at `path`, itself and not what a link leads to. `None` when nothing is.
    pub(super) fn look(&self, path: &str) -> Done<Option<Held>> {
        let (folder, name) = split(path);
        let Some(folder) = self.find_folder(folder)? else {
            return Ok(None);
        };
        match self.0.look(&folder, name) {
            Err(error) if error.kind() == ErrorKind::NotFound => Ok(None),
            found => found.map(Some).map_err(failed(format!("looking at {path}"))),
        }
    }

    /// The names in the folder at `path`, and none when it is not there.
    pub(super) fn names(&self, path: &str) -> Done<Vec<String>> {
        let Some(folder) = self.find_folder(path)? else {
            return Ok(Vec::new());
        };
        let names = self.0.names(&folder).map_err(failed(format!("listing {path}")))?;
        let mut names: Vec<_> = names.iter().map(|name| name.to_string_lossy().into_owned()).collect();
        names.sort();
        Ok(names)
    }

    /// The text of the file at `path`. It has to be one that only root can change.
    pub(super) fn read(&self, path: &str) -> Done<Option<String>> {
        let (folder, name) = split(path);
        let Some(folder) = self.find_folder(folder)? else {
            return Ok(None);
        };
        let file = match self.0.open(&folder, name, OpenIn::Read) {
            Err(error) if error.kind() == ErrorKind::NotFound => return Ok(None),
            opened => opened.map_err(failed(format!("opening {path}")))?,
        };
        let held = self.0.describe(&file).map_err(failed(format!("looking at {path}")))?;
        if held.kind != FileKind::Regular || !is_roots(&held) {
            return refused(format!(
                "{path} is not a file only root can change, so it is not trusted"
            ));
        }
        let mut text = String::new();
        // One that is cut off there makes no sense any more, and is refused by whoever reads it.
        let read = file.take(LARGEST).read_to_string(&mut text);
        read.map(|_| Some(text)).map_err(failed(format!("reading {path}")))
    }

    /// Makes the folder at `path`, or gives the one that is there these rights.
    pub(super) fn make_folder(&self, path: &str, access: Access) -> Done {
        let (parent, name) = split(path);
        let parent = self.folder(parent)?;
        match self.0.create_folder(&parent, name) {
            Err(error) if error.kind() != ErrorKind::AlreadyExists => {
                return Err(failed(format!("creating {path}"))(error));
            }
            _ => {}
        }
        let made = self.0.open(&parent, name, OpenIn::Folder);
        let made = made.and_then(|folder| self.hand_over(&folder, access));
        made.map_err(failed(format!("preparing the folder {path}")))
    }

    /// The owner comes first: giving a file away takes some of its rights.
    fn hand_over(&self, file: &File, access: Access) -> io::Result<()> {
        let given = self.0.give(file, access.owner, access.group);
        given.and_then(|()| self.0.set_mode(file, access.mode))
    }

    /// Makes an empty file that only root can use. It fails when there is one, so that only one caller gets it.
    pub(super) fn claim(&self, path: &str) -> Done {
        let (folder, name) = split(path);
        let folder = self.folder(folder)?;
        let made = self.0.open(&folder, name, OpenIn::CreateNew);
        let made = made.and_then(|file| self.hand_over(&file, Access::of_root(0o600)));
        made.map_err(failed(format!("claiming {path}")))
    }

    /// Writes the file at `path` as a whole: a reader never sees a part of it, and a link in its place is replaced.
    pub(super) fn write(&self, path: &str, content: &mut dyn Read, access: Access) -> Done {
        self.staged(path, content, access, |_| Ok(()))
    }

    /// The same, and `check` gets the path of the new file before it is in its place.
    pub(super) fn staged(
        &self,
        path: &str,
        content: &mut dyn Read,
        access: Access,
        check: impl FnOnce(&str) -> Done,
    ) -> Done {
        let (parent, name) = split(path);
        let folder = self.folder(parent)?;
        // `sudo` reads no file whose name has a dot, so a rule that is half written does not count.
        let staging = format!(".{}.kinhin.tmp", name.display());
        let staged = OsStr::new(&staging);
        self.discard(&folder, staged);
        let written = self.0.open(&folder, staged, OpenIn::CreateNew).and_then(|mut file| {
            let copied = io::copy(content, &mut file).and_then(|_| file.flush());
            let given = copied.and_then(|()| self.hand_over(&file, access));
            given.and_then(|()| file.sync_all())
        });
        let done = written
            .map_err(failed(format!("writing {path}")))
            .and_then(|()| check(&format!("{parent}/{staging}")))
            .and_then(|()| {
                let renamed = self.0.rename(&folder, staged, name);
                renamed.map_err(failed(format!("replacing {path}")))
            });
        if done.is_err() {
            self.discard(&folder, staged);
        }
        done
    }

    /// What is left of a file that did not get to its place. The next one replaces it, so it does not matter when it stays.
    fn discard(&self, folder: &File, name: &OsStr) {
        let _ = self.0.remove_file(folder, name);
    }

    /// Removes the file or link at `path`, if there is one.
    pub(super) fn remove_file(&self, path: &str) -> Done {
        self.remove(path, |folder, name| self.0.remove_file(folder, name))
    }

    /// Removes the folder at `path`, if there is one and nothing is in it.
    pub(super) fn remove_empty_folder(&self, path: &str) -> Done {
        self.remove(path, |folder, name| match self.0.remove_folder(folder, name) {
            Err(error) if error.kind() == ErrorKind::DirectoryNotEmpty => Ok(()),
            removed => removed,
        })
    }

    fn remove(&self, path: &str, remove: impl FnOnce(&File, &OsStr) -> io::Result<()>) -> Done {
        let (folder, name) = split(path);
        let Some(folder) = self.find_folder(folder)? else {
            return Ok(());
        };
        match remove(&folder, name) {
            Err(error) if error.kind() == ErrorKind::NotFound => Ok(()),
            removed => removed.map_err(failed(format!("removing {path}"))),
        }
    }
}

#[cfg(test)]
mod tests {
    use std::fs;
    use std::os::unix::fs::{PermissionsExt, symlink};

    use kinhin_testkit::tree::FakeTree;
    use tempfile::TempDir;

    use super::*;

    /// `/var/k` of root, with a file.
    fn disk() -> (TempDir, FakeTree) {
        let disk = TempDir::new().unwrap();
        for folder in ["var", "var/k"] {
            fs::create_dir(disk.path().join(folder)).unwrap();
            open_to(&disk, folder, 0o755);
        }
        fs::write(disk.path().join("var/k/file"), "text").unwrap();
        open_to(&disk, "var/k/file", 0o644);
        let tree = FakeTree::new(disk.path(), Some((ROOT, ROOT)));
        (disk, tree)
    }

    fn open_to(disk: &TempDir, path: &str, mode: u32) {
        fs::set_permissions(disk.path().join(path), fs::Permissions::from_mode(mode)).unwrap();
    }

    fn all_of(files: RootFiles<'_>, place: &str) -> Vec<bool> {
        let access = Access::of_root(0o644);
        vec![
            files.look(&format!("{place}/file")).is_err(),
            files.names(place).is_err(),
            files.read(&format!("{place}/file")).is_err(),
            files.make_folder(&format!("{place}/new"), access).is_err(),
            files.claim(&format!("{place}/claim")).is_err(),
            files.write(&format!("{place}/file"), &mut &b"x"[..], access).is_err(),
            files.remove_file(&format!("{place}/file")).is_err(),
            files.remove_empty_folder(&format!("{place}/new")).is_err(),
        ]
    }

    #[test]
    fn files_and_folders_get_their_owner_and_rights() {
        let (_disk, tree) = disk();
        let files = RootFiles(&tree);
        let theirs = Access {
            owner: 501,
            group: 20,
            mode: 0o700,
        };
        files.make_folder("/var/k/home", theirs).unwrap();
        files.make_folder("/var/k/home", theirs).unwrap();
        files
            .write("/var/k/new", &mut &b"new"[..], Access::of_root(0o440))
            .unwrap();
        files.claim("/var/k/slot").unwrap();
        assert!(files.claim("/var/k/slot").is_err());
        let seen = |path: &str| {
            files
                .look(path)
                .unwrap()
                .map(|held| (held.kind, held.owner, held.group, held.mode))
        };
        assert_eq!(seen("/var/k/home"), Some((FileKind::Directory, 501, 20, 0o700)));
        assert_eq!(seen("/var/k/new"), Some((FileKind::Regular, 0, 0, 0o440)));
        assert_eq!(seen("/var/k/slot"), Some((FileKind::Regular, 0, 0, 0o600)));
        assert_eq!(files.names("/var/k").unwrap(), ["file", "home", "new", "slot"]);
        assert_eq!(files.read("/var/k/new").unwrap().as_deref(), Some("new"));
        files.remove_empty_folder("/var/k/home").unwrap();
        files.remove_empty_folder("/var/k").unwrap();
        files.remove_file("/var/k/new").unwrap();
        files.remove_file("/var/k/new").unwrap();
        assert_eq!(files.names("/var/k").unwrap(), ["file", "slot"]);
    }

    #[test]
    fn what_is_not_there_is_nothing() {
        let (_disk, tree) = disk();
        let files = RootFiles(&tree);
        for path in ["/var/none", "/none/file"] {
            assert_eq!((files.look(path), files.read(path)), (Ok(None), Ok(None)));
            assert_eq!((files.names(path), files.remove_file(path)), (Ok(Vec::new()), Ok(())));
        }
        let made = files.make_folder("/none/new", Access::of_root(0o755));
        assert_eq!(made, refused("/none is missing"));
    }

    #[test]
    fn a_folder_that_is_a_link_or_that_others_can_change_is_never_used() {
        for change in ["link", "group", "all", "owner"] {
            let (disk, tree) = disk();
            match change {
                "link" => {
                    fs::rename(disk.path().join("var"), disk.path().join("real")).unwrap();
                    symlink("real", disk.path().join("var")).unwrap();
                }
                "group" => open_to(&disk, "var", 0o775),
                "all" => open_to(&disk, "var/k", 0o757),
                _ => {
                    let folder = File::open(disk.path().join("var")).unwrap();
                    tree.give(&folder, 501, 0).unwrap();
                }
            }
            assert_eq!(all_of(RootFiles(&tree), "/var/k"), [true; 8], "{change}");
            assert_eq!(fs::read_to_string(disk.path().join("var/k/file")).unwrap(), "text");
        }
    }

    #[test]
    fn a_link_is_replaced_and_never_written_through() {
        let (disk, tree) = disk();
        let files = RootFiles(&tree);
        let place = disk.path().join("var/k");
        for name in ["link", ".link.kinhin.tmp"] {
            symlink("file", place.join(name)).unwrap();
        }
        assert!(files.read("/var/k/link").is_err());
        assert!(files.make_folder("/var/k/link", Access::of_root(0o755)).is_err());
        files
            .write("/var/k/link", &mut &b"mine"[..], Access::of_root(0o644))
            .unwrap();
        assert_eq!(fs::read_to_string(place.join("file")).unwrap(), "text");
        assert_eq!(files.read("/var/k/link").unwrap().as_deref(), Some("mine"));
    }

    #[test]
    fn only_a_file_of_root_is_read() {
        let (disk, tree) = disk();
        let files = RootFiles(&tree);
        assert!(files.read("/var/k").is_err());
        open_to(&disk, "var/k/file", 0o664);
        let why = files.read("/var/k/file").unwrap_err().to_string();
        assert_eq!(
            why,
            "/var/k/file is not a file only root can change, so it is not trusted"
        );
    }

    #[test]
    fn a_file_that_is_refused_or_not_written_leaves_the_old_one() {
        let (disk, tree) = disk();
        let files = RootFiles(&tree);
        let access = Access::of_root(0o440);
        let checked = files.staged("/var/k/file", &mut &b"bad"[..], access, |path| {
            assert_eq!(files.read(path).unwrap().as_deref(), Some("bad"));
            refused("no")
        });
        assert_eq!(checked, refused("no"));
        let mut working = 0;
        loop {
            tree.fail_after(working);
            let written = files.write("/var/k/file", &mut &b"new"[..], Access::of_root(0o644));
            let names = fs::read_dir(disk.path().join("var/k")).unwrap().count();
            assert_eq!(names, 1);
            let text = fs::read_to_string(disk.path().join("var/k/file")).unwrap();
            if tree.take_failure() {
                assert_eq!((written, text.as_str()), (Ok(()), "new"));
                break;
            }
            // Only what is left over from the last time may fail to go.
            assert_eq!(written.is_ok(), text == "new");
            fs::write(disk.path().join("var/k/file"), "text").unwrap();
            working += 1;
        }
        assert_eq!(working, 10);
    }

    #[test]
    fn every_failure_of_the_disk_is_told() {
        let mut working = 0;
        loop {
            let (_disk, tree) = disk();
            tree.fail_after(working);
            let failures = all_of(RootFiles(&tree), "/var/k");
            if tree.take_failure() {
                assert_eq!(failures, [false; 8]);
                break;
            }
            let count = failures.iter().filter(|failed| **failed).count();
            assert!(count <= 1, "{working}: {failures:?}");
            working += 1;
        }
        assert!(working > 40);
    }
}
