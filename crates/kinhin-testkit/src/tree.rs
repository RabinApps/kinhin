//! A disk in a temporary folder, on which a test decides who owns what and which call fails.

use std::collections::BTreeMap;
use std::ffi::{OsStr, OsString};
use std::fmt;
use std::fs::File;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Mutex;

use kinhin_core::tree::{Held, OpenIn, SystemTree, Tree};

use crate::control::lock;

type Action = Box<dyn FnOnce() + Send>;

#[derive(Default)]
struct State {
    /// The calls so far, each as its method and the name it was given.
    calls: Vec<String>,
    /// How many calls work until one fails.
    failure: Option<usize>,
    /// What happens before the call that is written like this.
    actions: Vec<(String, Action)>,
    /// Who owns what was given away, by the number of the file.
    owners: BTreeMap<u64, (u32, u32)>,
}

/// The real disk below one folder, which stands for `/`. Nobody has to be root to give files away: it only remembers who has
/// them. What nobody gave away belongs to `usual_owner`.
pub struct FakeTree {
    top: PathBuf,
    usual_owner: Option<(u32, u32)>,
    state: Mutex<State>,
}

impl fmt::Debug for FakeTree {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("FakeTree")
            .field("top", &self.top)
            .finish_non_exhaustive()
    }
}

impl FakeTree {
    /// The disk below `top`. Without `usual_owner` files belong to who really has them.
    #[must_use]
    pub fn new(top: &Path, usual_owner: Option<(u32, u32)>) -> Self {
        Self {
            top: top.to_owned(),
            usual_owner,
            state: Mutex::default(),
        }
    }

    /// Makes the call after `working` others from now fail.
    pub fn fail_after(&self, working: usize) {
        lock(&self.state).failure = Some(working);
    }

    /// Whether a planned failure has not come yet. It is off afterwards.
    pub fn take_failure(&self) -> bool {
        lock(&self.state).failure.take().is_some()
    }

    /// Runs `action` just before the next `call`, such as `open passwd`.
    pub fn before(&self, call: &str, action: impl FnOnce() + Send + 'static) {
        lock(&self.state).actions.push((call.to_owned(), Box::new(action)));
    }

    /// Every call so far, such as `open passwd`.
    #[must_use]
    pub fn calls(&self) -> Vec<String> {
        lock(&self.state).calls.clone()
    }

    /// A new file can have the number of one that is gone.
    fn forget(&self, made: Held) {
        lock(&self.state).owners.remove(&made.inode);
    }

    fn with_owner(&self, held: Held) -> Held {
        let given = lock(&self.state).owners.get(&held.inode).copied();
        let (owner, group) = given.or(self.usual_owner).unwrap_or((held.owner, held.group));
        Held { owner, group, ..held }
    }

    fn enter(&self, method: &str, name: &OsStr) -> io::Result<()> {
        let call = format!("{method} {}", name.display());
        let mut state = lock(&self.state);
        state.calls.push(call.clone());
        let failure = state.failure.take();
        state.failure = failure.and_then(|working| working.checked_sub(1));
        let position = state.actions.iter().position(|(due, _)| *due == call);
        let action = position.map(|position| state.actions.remove(position).1);
        // It may look at this disk itself.
        drop(state);
        if let Some(action) = action {
            action();
        }
        if failure == Some(0) {
            return Err(io::Error::other(format!("planned failure of {call}")));
        }
        Ok(())
    }
}

impl Tree for FakeTree {
    fn start(&self, path: &Path) -> io::Result<File> {
        let inside = path.strip_prefix("/").unwrap_or(path);
        self.enter("start", path.as_os_str())
            .and_then(|()| SystemTree.start(&self.top.join(inside)))
    }

    fn open(&self, folder: &File, name: &OsStr, how: OpenIn) -> io::Result<File> {
        self.enter("open", name)
            .and_then(|()| SystemTree.open(folder, name, how))
            .inspect(|file| {
                let made = SystemTree.describe(file).ok().filter(|_| how == OpenIn::CreateNew);
                let _ = made.map(|made| self.forget(made));
            })
    }

    fn names(&self, folder: &File) -> io::Result<Vec<OsString>> {
        self.enter("names", OsStr::new(""))
            .and_then(|()| SystemTree.names(folder))
    }

    fn look(&self, folder: &File, name: &OsStr) -> io::Result<Held> {
        self.enter("look", name)
            .and_then(|()| SystemTree.look(folder, name))
            .map(|held| self.with_owner(held))
    }

    fn describe(&self, file: &File) -> io::Result<Held> {
        self.enter("describe", OsStr::new(""))
            .and_then(|()| SystemTree.describe(file))
            .map(|held| self.with_owner(held))
    }

    fn create_folder(&self, folder: &File, name: &OsStr) -> io::Result<()> {
        self.enter("create_folder", name)
            .and_then(|()| SystemTree.create_folder(folder, name))
            .and_then(|()| SystemTree.look(folder, name))
            .map(|held| self.forget(held))
    }

    fn create_link(&self, folder: &File, name: &OsStr, target: &OsStr) -> io::Result<()> {
        self.enter("create_link", name)
            .and_then(|()| SystemTree.create_link(folder, name, target))
    }

    fn read_link(&self, folder: &File, name: &OsStr) -> io::Result<OsString> {
        self.enter("read_link", name)
            .and_then(|()| SystemTree.read_link(folder, name))
    }

    fn rename(&self, folder: &File, from: &OsStr, to: &OsStr) -> io::Result<()> {
        self.enter("rename", to)
            .and_then(|()| SystemTree.rename(folder, from, to))
    }

    fn remove_file(&self, folder: &File, name: &OsStr) -> io::Result<()> {
        self.enter("remove_file", name)
            .and_then(|()| SystemTree.remove_file(folder, name))
    }

    fn remove_folder(&self, folder: &File, name: &OsStr) -> io::Result<()> {
        self.enter("remove_folder", name)
            .and_then(|()| SystemTree.remove_folder(folder, name))
    }

    fn give(&self, file: &File, owner: u32, group: u32) -> io::Result<()> {
        self.enter("give", OsStr::new(""))
            .and_then(|()| SystemTree.describe(file))
            .map(|held| {
                lock(&self.state).owners.insert(held.inode, (owner, group));
            })
    }

    fn set_mode(&self, file: &File, mode: u32) -> io::Result<()> {
        self.enter("set_mode", OsStr::new(""))
            .and_then(|()| SystemTree.set_mode(file, mode))
    }
}

#[cfg(test)]
mod tests {
    use std::fs;
    use std::os::unix::fs::MetadataExt;

    use kinhin_core::os::FileKind;
    use tempfile::TempDir;

    use super::*;

    #[test]
    fn it_is_a_disk_of_its_own_with_owners() {
        let place = TempDir::new().unwrap();
        fs::create_dir(place.path().join("etc")).unwrap();
        let name = OsStr::new;
        let tree = FakeTree::new(place.path(), Some((0, 0)));
        let etc = tree.start(Path::new("/etc")).unwrap();
        let file = tree.open(&etc, name("a"), OpenIn::CreateNew).unwrap();
        assert_eq!(tree.describe(&file).unwrap().owner, 0);
        tree.give(&file, 7, 8).unwrap();
        tree.set_mode(&file, 0o600).unwrap();
        let held = tree.describe(&file).unwrap();
        assert_eq!((held.owner, held.group, held.mode), (7, 8, 0o600));
        tree.create_link(&etc, name("l"), name("a")).unwrap();
        assert_eq!(tree.read_link(&etc, name("l")).unwrap(), "a");
        assert_eq!(tree.look(&etc, name("l")).unwrap().kind, FileKind::Symlink);
        tree.rename(&etc, name("a"), name("b")).unwrap();
        tree.create_folder(&etc, name("d")).unwrap();
        assert_eq!(tree.names(&etc).unwrap().len(), 3);
        tree.remove_folder(&etc, name("d")).unwrap();
        tree.remove_file(&etc, name("l")).unwrap();
        assert!(tree.calls().contains(&"rename b".to_owned()));
        assert!(format!("{tree:?}").contains("FakeTree"));
        let real = FakeTree::new(place.path(), None);
        let etc = real.start(Path::new("/etc")).unwrap();
        assert_eq!(real.describe(&etc).unwrap().owner, etc.metadata().unwrap().uid());
    }

    #[test]
    fn a_call_fails_or_finds_a_changed_disk_when_a_test_wants_it() {
        let place = TempDir::new().unwrap();
        let tree = FakeTree::new(place.path(), None);
        tree.fail_after(1);
        let top = tree.start(Path::new("/")).unwrap();
        assert!(tree.names(&top).is_err() && tree.names(&top).is_ok() && !tree.take_failure());
        tree.fail_after(9);
        assert!(tree.names(&top).is_ok() && tree.take_failure());
        let file = place.path().join("late");
        tree.before("look late", move || fs::write(file, "").unwrap());
        assert_eq!(tree.look(&top, OsStr::new("late")).unwrap().kind, FileKind::Regular);
    }
}
