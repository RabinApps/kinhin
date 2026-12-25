//! The downloads of toolchains that projects with `share_cache` keep on the Mac, and keeping them within bounds.
//! `ToolchainCachePruner.swift`.
//!
//! Each folder in the cache is what one image has: the bake fills it, and VMs get copies. Under `isolation: none` jobs write to a
//! folder of their own beside it. So names, times and links in there can be anything, and what is removed is looked up
//! without following links.

mod disk;

use std::collections::{BTreeMap, BTreeSet};
use std::ffi::OsStr;
use std::path::{Component, Path, PathBuf};
use std::time::{Duration, SystemTime};

use disk::Stamp;

use crate::tart::JOBS;

const DAY: Duration = Duration::from_hours(24);
const GB: u64 = 1024 * 1024 * 1024;
/// A file that changed this short a time ago stays: it may be a download that still goes on.
const GRACE: Duration = Duration::from_hours(1);
/// A time that is further ahead than this comes from no clock, but from someone who wants the file to stay.
const SKEW: Duration = Duration::from_mins(5);

/// What `toolchain_cache:` allows.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct CacheBounds {
    /// The most GB; 0 is no bound.
    pub max_gb: u64,
    /// After how many days a file that did not change goes; 0 is never.
    pub max_age_days: u32,
}

/// What a prune removed, or would remove.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct CachePrune {
    /// The number of files and their bytes, by the folder of the cache.
    pub removed: BTreeMap<String, (usize, u64)>,
    /// How many files could not be removed.
    pub failed: usize,
    /// The bytes that are left.
    pub left: u64,
}

impl CachePrune {
    /// The number of files that are gone, and their bytes.
    #[must_use]
    pub fn total(&self) -> (usize, u64) {
        let add =
            |(files, bytes): (usize, u64), (more, size): &(usize, u64)| (files + more, bytes.saturating_add(*size));
        self.removed.values().fold((0, 0), add)
    }
}

/// The cache at a folder of this machine. Its methods read the disk, so they block.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ToolchainCache {
    root: PathBuf,
}

/// A file of the cache.
struct Entry {
    /// Its place below the root.
    path: PathBuf,
    size: u64,
    /// When it changed last.
    used: SystemTime,
    stamp: Stamp,
}

impl ToolchainCache {
    /// The cache at `root`, which may be missing.
    #[must_use]
    pub const fn new(root: PathBuf) -> Self {
        Self { root }
    }

    /// Where it is.
    #[must_use]
    pub fn root(&self) -> &Path {
        &self.root
    }

    /// The bytes of its files. `None` when there is no such folder.
    #[must_use]
    pub fn size(&self) -> Option<u64> {
        self.root.is_dir().then(|| total(&self.files(SystemTime::now())))
    }

    /// Removes what is older than `bounds` allow, and then what did not change for the longest until the rest fits. With
    /// `is_dry` it only says what would go.
    #[must_use]
    pub fn prune(&self, bounds: CacheBounds, now: SystemTime, is_dry: bool) -> CachePrune {
        let files = self.files(now);
        let total = total(&files);
        self.remove(doomed(files, total, bounds, now), total, is_dry)
    }

    /// Removes every file in the folders that `is_ours` accepts, however new. It gets the name of the folder without what the
    /// one for jobs has at its end. The folders stay, as a VM can have one as its share. With `is_dry` it only says what would
    /// go.
    #[must_use]
    pub fn clear(&self, is_ours: impl Fn(&str) -> bool, is_dry: bool) -> CachePrune {
        let mut files = self.files(SystemTime::now());
        files.retain(|file| {
            let folder = folder_of(&file.path);
            is_ours(folder.strip_suffix(JOBS).unwrap_or(&folder))
        });
        let total = total(&files);
        self.remove(files, total, is_dry)
    }

    /// Removes `files` from a cache of `total` bytes.
    fn remove(&self, files: Vec<Entry>, total: u64, is_dry: bool) -> CachePrune {
        let mut done = CachePrune {
            left: total,
            ..CachePrune::default()
        };
        let mut emptied = BTreeSet::new();
        for Entry { path, size, stamp, .. } in files {
            let removed = if is_dry {
                Ok(true)
            } else {
                disk::remove(&self.root, &path, &stamp)
            };
            match removed {
                Ok(true) => {
                    done.left = done.left.saturating_sub(size);
                    let folder = done.removed.entry(folder_of(&path)).or_default();
                    *folder = (folder.0 + 1, folder.1.saturating_add(size));
                    emptied.extend(path.ancestors().skip(1).map(Path::to_path_buf));
                }
                // It was written since.
                Ok(false) => {}
                Err(_) => done.failed += 1,
            }
        }
        if !is_dry {
            self.remove_empty(&emptied);
        }
        done
    }

    /// Removes those of `folders` that are empty now, the inner ones first. Never one that a VM can have as its share.
    fn remove_empty(&self, folders: &BTreeSet<PathBuf>) {
        for folder in folders.iter().rev().filter(|folder| folder.components().count() > 1) {
            // One that is not empty stays.
            let _ = disk::remove_folder(&self.root, folder);
        }
    }

    /// Every file. What cannot be read is as good as not there.
    fn files(&self, now: SystemTime) -> Vec<Entry> {
        let (mut files, mut folders) = (Vec::new(), vec![PathBuf::new()]);
        while let Some(folder) = folders.pop() {
            let entries = std::fs::read_dir(self.root.join(&folder))
                .into_iter()
                .flatten()
                .flatten();
            // It does not follow a link.
            let entries = entries.filter_map(|entry| entry.metadata().ok().map(|info| (entry.file_name(), info)));
            for (name, info) in entries {
                let path = folder.join(name);
                if info.is_dir() {
                    folders.push(path);
                    continue;
                }
                let changed = info.modified().unwrap_or(now);
                let is_forged = changed > now + SKEW;
                files.push(Entry {
                    path,
                    size: info.len(),
                    used: if is_forged { disk::changed(&info, now) } else { changed },
                    stamp: disk::stamp(&info),
                });
            }
        }
        files
    }
}

/// Those of `files`, which take `total` bytes, that `bounds` do not allow, the oldest first.
fn doomed(mut files: Vec<Entry>, total: u64, bounds: CacheBounds, now: SystemTime) -> Vec<Entry> {
    files.sort_by(|one, other| (one.used, &one.path).cmp(&(other.used, &other.path)));
    let (most, oldest) = (bounds.max_gb.saturating_mul(GB), DAY * bounds.max_age_days);
    let mut left = total;
    files.retain(|file| {
        let age = now.duration_since(file.used).unwrap_or_default();
        let is_old = bounds.max_age_days > 0 && age > oldest;
        let is_too_much = bounds.max_gb > 0 && left > most;
        let goes = age > GRACE && (is_old || is_too_much);
        if goes {
            left = left.saturating_sub(file.size);
        }
        goes
    });
    files
}

/// The first folder of `path`.
fn folder_of(path: &Path) -> String {
    let first = path.components().next().map_or(OsStr::new(""), Component::as_os_str);
    // The names are those that kinhin gave. Anything else must not reach a terminal as it is.
    first
        .to_string_lossy()
        .chars()
        .filter(|sign| !sign.is_control())
        .collect()
}

fn total(files: &[Entry]) -> u64 {
    files.iter().fold(0, |sum, file| sum.saturating_add(file.size))
}

#[cfg(test)]
mod tests;
