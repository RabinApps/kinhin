//! Removing files that a guest can swap for links meanwhile. Only a Mac has such guests, so other systems than Unix do it the
//! plain way.

#[cfg(unix)]
pub(super) use unix::{Stamp, changed, remove, remove_folder, stamp};

#[cfg(not(unix))]
pub(super) use other::{Stamp, changed, remove, remove_folder, stamp};

#[cfg(unix)]
mod unix {
    use std::fs::Metadata;
    use std::io;
    use std::os::fd::OwnedFd;
    use std::os::unix::fs::MetadataExt as _;
    use std::path::{Component, Path};
    use std::time::{Duration, SystemTime, UNIX_EPOCH};

    use rustix::fs::{AtFlags, Mode, OFlags, open, openat, statat, unlinkat};

    /// The size and the time of the last change of any kind, which nobody can set.
    #[derive(Debug, PartialEq, Eq)]
    pub(in super::super) struct Stamp(i128, i128, i128);

    pub(in super::super) fn stamp(info: &Metadata) -> Stamp {
        Stamp(info.size().into(), info.ctime().into(), info.ctime_nsec().into())
    }

    /// When the file of `info` changed in truth, but not after `now`.
    pub(in super::super) fn changed(info: &Metadata, now: SystemTime) -> SystemTime {
        let seconds = u64::try_from(info.ctime()).unwrap_or(0);
        now.min(UNIX_EPOCH + Duration::from_secs(seconds))
    }

    /// Opens the folder that `path` is in, one step after the other. Below `root` no link counts.
    fn open_parent(root: &Path, path: &Path) -> io::Result<OwnedFd> {
        let flags = OFlags::RDONLY | OFlags::DIRECTORY | OFlags::CLOEXEC;
        let start = open(root, flags, Mode::empty());
        let parts = path
            .parent()
            .into_iter()
            .flat_map(Path::components)
            .map(Component::as_os_str);
        let next = |folder: OwnedFd, part| openat(&folder, part, flags | OFlags::NOFOLLOW, Mode::empty());
        let opened = parts.fold(start, |folder, part| folder.and_then(|folder| next(folder, part)));
        opened.map_err(io::Error::from)
    }

    /// Removes the file `path` below `root` if it still has `stamp`, and says whether it did.
    pub(in super::super) fn remove(root: &Path, path: &Path, expected: &Stamp) -> io::Result<bool> {
        let folder = open_parent(root, path)?;
        let name = path.file_name().unwrap_or_default();
        let info = statat(&folder, name, AtFlags::SYMLINK_NOFOLLOW)?;
        let found = Stamp(info.st_size.into(), info.st_ctime.into(), info.st_ctime_nsec.into());
        if found != *expected {
            return Ok(false);
        }
        unlinkat(&folder, name, AtFlags::empty())?;
        Ok(true)
    }

    /// Removes the folder `path` below `root` if it is empty.
    pub(in super::super) fn remove_folder(root: &Path, path: &Path) -> io::Result<()> {
        let folder = open_parent(root, path)?;
        Ok(unlinkat(
            &folder,
            path.file_name().unwrap_or_default(),
            AtFlags::REMOVEDIR,
        )?)
    }
}

#[cfg(not(unix))]
mod other {
    use std::fs::{Metadata, remove_dir, remove_file, symlink_metadata};
    use std::io;
    use std::path::Path;
    use std::time::SystemTime;

    /// The size and the time of the last write.
    #[derive(Debug, PartialEq, Eq)]
    pub(in super::super) struct Stamp(u64, Option<SystemTime>);

    pub(in super::super) fn stamp(info: &Metadata) -> Stamp {
        Stamp(info.len(), info.modified().ok())
    }

    pub(in super::super) fn changed(_info: &Metadata, now: SystemTime) -> SystemTime {
        now
    }

    /// Removes the file `path` below `root` if it still has `stamp`, and says whether it did.
    pub(in super::super) fn remove(root: &Path, path: &Path, expected: &Stamp) -> io::Result<bool> {
        let file = root.join(path);
        if stamp(&symlink_metadata(&file)?) != *expected {
            return Ok(false);
        }
        remove_file(&file)?;
        Ok(true)
    }

    /// Removes the folder `path` below `root` if it is empty.
    pub(in super::super) fn remove_folder(root: &Path, path: &Path) -> io::Result<()> {
        remove_dir(root.join(path))
    }
}

#[cfg(test)]
mod tests {
    use std::fs::{create_dir_all, symlink_metadata, write};
    use std::path::Path;

    use super::{remove, remove_folder, stamp};

    #[test]
    fn a_file_goes_only_as_it_was_seen() {
        let cache = tempfile::tempdir().unwrap();
        let (root, path) = (cache.path(), Path::new("p1/npm/file"));
        create_dir_all(root.join("p1/npm")).unwrap();
        write(root.join(path), "old").unwrap();
        let seen = stamp(&symlink_metadata(root.join(path)).unwrap());
        write(root.join(path), "newer").unwrap();
        assert!(!remove(root, path, &seen).unwrap());
        let seen = stamp(&symlink_metadata(root.join(path)).unwrap());
        assert!(remove_folder(root, Path::new("p1/npm")).is_err());
        assert!(remove(root, path, &seen).unwrap());
        assert!(remove(root, path, &seen).is_err(), "it is gone");
        assert!(remove(&root.join("none"), path, &seen).is_err());
        assert!(remove_folder(&root.join("none"), Path::new("p1/npm")).is_err());
        remove_folder(root, Path::new("p1/npm")).unwrap();
        // What is no file is not removed as one.
        let folder = stamp(&symlink_metadata(root.join("p1")).unwrap());
        assert!(remove(root, Path::new("p1"), &folder).is_err());
    }

    #[cfg(unix)]
    #[test]
    fn a_folder_that_became_a_link_is_not_followed() {
        let disk = tempfile::tempdir().unwrap();
        let (root, home) = (disk.path().join("cache"), disk.path().join("home"));
        create_dir_all(root.join("p1-jobs")).unwrap();
        create_dir_all(home.join("empty")).unwrap();
        write(home.join("file"), "mine").unwrap();
        std::os::unix::fs::symlink(&home, root.join("p1-jobs/npm")).unwrap();
        let seen = stamp(&symlink_metadata(home.join("file")).unwrap());
        assert!(remove(&root, Path::new("p1-jobs/npm/file"), &seen).is_err());
        assert!(remove_folder(&root, Path::new("p1-jobs/npm/empty")).is_err());
        assert!(home.join("file").exists() && home.join("empty").exists());
    }
}
