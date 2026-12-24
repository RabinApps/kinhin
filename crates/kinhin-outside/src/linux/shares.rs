//! The folders of the runner that a guest may have: `work/<runner>/{tmp,build,artifact,cache,ssh}`.
//! `OutsideRunnerShares.swift`. All of this blocks.

use std::fs::{self, File};
use std::io::{self, Read as _};
use std::os::unix::fs::{DirBuilderExt as _, MetadataExt as _, OpenOptionsExt as _, PermissionsExt as _, symlink};
use std::path::Path;

use rustix::fs::OFlags;

use super::empty::{empty_in_place, open_without_links};
use crate::Error;
use crate::layout::Layout;
use crate::request::{SHARE_NAMES, Share};
use crate::step::SharedFolder;
use crate::text::shown;

/// The share that the runner's own scripts are in.
const TEMPORARY: &str = "tmp";
/// The most of a log that is given to the runner.
const LOG_LIMIT: u64 = 4 << 20;
/// How deep the runner's `tmp` may go.
const DEEPEST: u32 = 64;

/// The folders of one runner.
#[derive(Clone, Debug)]
pub struct Shares {
    layout: Layout,
    runner_work: String,
}

impl Shares {
    /// Those of the runner whose folder is `runner_folder`.
    #[must_use]
    pub fn new(layout: Layout, runner_folder: &str) -> Self {
        let runner_work = format!("{}/{runner_folder}", layout.work());
        Self { layout, runner_work }
    }

    /// The runner's own folder below its work.
    #[must_use]
    pub fn runner_work(&self) -> &str {
        &self.runner_work
    }

    /// The real folders behind `shares`, in their order.
    ///
    /// The guest gets a copy of `tmp`, not the folder: the runner's scripts for this machine are in there, a shell reads
    /// them as it goes, and a guest that rewrote one would run its own commands here.
    ///
    /// # Errors
    /// [`Error::Refused`] for a folder that is not the one place it belongs to.
    pub fn open(&self, shares: &[Share]) -> Result<Vec<SharedFolder>, Error> {
        let mut folders = Vec::new();
        for share in shares {
            let mut folder = self.folder(share)?;
            if share.name == TEMPORARY {
                let copy = self.layout.guest_temporary();
                let copied = self.discard_copy().and_then(|()| copy_folder(&folder.path, &copy, 0));
                copied.map_err(Error::from)?;
                folder.path = copy;
            }
            folders.push(folder);
        }
        Ok(folders)
    }

    /// The path has to be the one place where the share belongs, spelled as the runner spells it, and nothing on the way
    /// to it a link.
    fn folder(&self, share: &Share) -> Result<SharedFolder, Error> {
        let runner_folder = self.runner_work.rsplit('/').next().unwrap_or_default();
        let expected = format!("{}/{runner_folder}/{}", self.layout.linked_work(), share.name);
        let is_known = SHARE_NAMES.contains(&share.name.as_str()) && share.path == expected;
        let path = format!("{}/{}", self.runner_work, share.name);
        let inode = own_folder(&path).filter(|_| is_known);
        let inode = inode.ok_or_else(|| Error::refused(format!("sharing '{}'", shown(&share.path, 200))))?;
        Ok(SharedFolder {
            name: share.name.clone(),
            path,
            inode,
        })
    }

    /// Which folder is there now under `name`.
    #[must_use]
    pub fn inode(&self, name: &str) -> Option<u64> {
        own_folder(&format!("{}/{name}", self.runner_work))
    }

    /// Empties what a step left in the folders that its guest could write to. `tmp` stays: the guest had only a copy,
    /// and the runner's scripts are in it.
    ///
    /// # Errors
    /// Something cannot be removed.
    pub fn discard(&self) -> io::Result<()> {
        let mut names = SHARE_NAMES.iter().filter(|name| **name != TEMPORARY);
        names.try_for_each(|name| match self.inode(name) {
            Some(_) => empty_in_place(&format!("{}/{name}", self.runner_work)),
            None => Ok(()),
        })
    }

    /// Gives the runner the logs that the guest wrote for it into `tmp`, those of packing the caches, and removes the
    /// guest's copy.
    ///
    /// # Errors
    /// The copy cannot be removed.
    pub fn take_back(&self) -> io::Result<()> {
        // No copy, or one that cannot be read: the step shows no log of its caches.
        let entries = fs::read_dir(self.layout.guest_temporary());
        for name in entries
            .into_iter()
            .flatten()
            .flatten()
            .filter_map(|entry| entry.file_name().into_string().ok())
        {
            if name.starts_with("cacheTeardown") && name.strip_suffix(".log").is_some() {
                // A log less is no reason to fail the step.
                let _ = self.return_log(&name);
            }
        }
        self.discard_copy()
    }

    /// Into the file that the runner made, never through a link, and only so much of it.
    fn return_log(&self, name: &str) -> io::Result<u64> {
        // A FIFO of the guest must not hold this up.
        let from = open_file(&format!("{}/{name}", self.layout.guest_temporary()), OFlags::RDONLY)?;
        let to = open_file(&format!("{}/{TEMPORARY}/{name}", self.runner_work), OFlags::WRONLY);
        to.and_then(|mut to| {
            to.set_len(0)
                .and_then(|()| io::copy(&mut from.take(LOG_LIMIT), &mut to))
        })
    }

    fn discard_copy(&self) -> io::Result<()> {
        let copy = self.layout.guest_temporary();
        if fs::symlink_metadata(&copy).is_err() {
            return Ok(());
        }
        empty_in_place(&copy).and_then(|()| fs::remove_dir(&copy))
    }
}

/// The number of the folder at `path`, if it is one of this user's and nothing on the way to it is a link.
fn own_folder(path: &str) -> Option<u64> {
    let place = open_without_links(path, OFlags::PATH | OFlags::DIRECTORY).ok()?;
    let info = File::from(place).metadata().ok();
    let own = info.filter(|info| info.uid() == rustix::process::geteuid().as_raw());
    own.map(|info| info.ino())
}

/// Opens a plain file whose path has no link in it.
fn open_file(path: &str, flags: OFlags) -> io::Result<File> {
    let file = open_without_links(path, flags | OFlags::NONBLOCK).map(File::from)?;
    let is_plain = file.metadata().is_ok_and(|info| info.is_file());
    if is_plain {
        Ok(file)
    } else {
        Err(io::ErrorKind::InvalidInput.into())
    }
}

/// Copies the folder `from` to the new folder `to`. A link is copied as a link. Anything but a file, a folder and a link
/// is left out.
fn copy_folder(from: &str, to: &str, depth: u32) -> io::Result<()> {
    if depth > DEEPEST {
        return Err(io::Error::other("the runner's tmp is too deep"));
    }
    fs::DirBuilder::new()
        .mode(0o700)
        .create(to)
        .and_then(|()| fs::read_dir(from))
        .and_then(|mut entries| {
            entries.try_for_each(|entry| {
                let entry = entry.and_then(|entry| entry.file_type().map(|kind| (entry, kind)));
                entry.and_then(|(entry, kind)| {
                    let name = entry.file_name().into_string();
                    let name = name.map_err(|_| io::Error::other("a name in the runner's tmp is no text"))?;
                    let (from, to) = (format!("{from}/{name}"), format!("{to}/{name}"));
                    if kind.is_dir() {
                        copy_folder(&from, &to, depth + 1)
                    } else if kind.is_symlink() {
                        fs::read_link(from).and_then(|target| symlink(target, to))
                    } else if kind.is_file() {
                        copy_file(&from, Path::new(&to))
                    } else {
                        Ok(())
                    }
                })
            })
        })
}

fn copy_file(from: &str, to: &Path) -> io::Result<()> {
    let from = open_file(from, OFlags::RDONLY).and_then(|from| from.metadata().map(|info| (from, info)));
    from.and_then(|(mut from, info)| {
        let mode = info.permissions().mode() & 0o777;
        let to = File::options().write(true).create_new(true).mode(mode).open(to);
        to.and_then(|mut to| io::copy(&mut from, &mut to)).map(|_| ())
    })
}
