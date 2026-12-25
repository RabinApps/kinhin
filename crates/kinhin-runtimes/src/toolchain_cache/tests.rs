use std::fs::{File, FileTimes, create_dir_all, write};

use super::*;

const DAYS_30: CacheBounds = CacheBounds {
    max_gb: 0,
    max_age_days: 30,
};
const ONE_GB: CacheBounds = CacheBounds {
    max_gb: 1,
    max_age_days: 0,
};

struct Disk {
    folder: tempfile::TempDir,
    now: SystemTime,
}

impl Disk {
    fn new() -> Self {
        Self {
            folder: tempfile::tempdir().unwrap(),
            now: SystemTime::now(),
        }
    }

    fn cache(&self) -> ToolchainCache {
        ToolchainCache::new(self.folder.path().join("cache"))
    }

    /// A file of `size` bytes, without its blocks on the disk, that changed `hours` ago.
    fn file(&self, path: &str, size: u64, hours: u64) {
        self.file_at(path, size, self.now - Duration::from_hours(hours));
    }

    fn file_at(&self, path: &str, size: u64, at: SystemTime) {
        let path = self.cache().root().join(path);
        create_dir_all(path.parent().unwrap()).unwrap();
        let file = File::create(path).unwrap();
        file.set_len(size).unwrap();
        file.set_times(FileTimes::new().set_modified(at)).unwrap();
    }

    fn has(&self, path: &str) -> bool {
        self.cache().root().join(path).exists()
    }
}

fn removed(done: &CachePrune) -> Vec<(&str, usize, u64)> {
    let folders = done.removed.iter();
    folders
        .map(|(folder, (files, bytes))| (folder.as_str(), *files, *bytes))
        .collect()
}

#[test]
fn what_did_not_change_in_a_long_time_goes() {
    let disk = Disk::new();
    disk.file("p1/npm/deep/old", 10, 31 * 24);
    disk.file("p1/npm/new", 5, 29 * 24);
    disk.file("p2/go/old", 20, 31 * 24);
    let cache = disk.cache();
    let planned = cache.prune(DAYS_30, disk.now, true);
    assert_eq!(removed(&planned), [("p1", 1, 10), ("p2", 1, 20)]);
    assert!(disk.has("p1/npm/deep/old") && cache.size() == Some(35));

    let done = cache.prune(DAYS_30, disk.now, false);
    assert_eq!(done, planned);
    assert_eq!((done.total(), done.left, done.failed), ((2, 30), 5, 0));
    assert!(disk.has("p1/npm/new") && !disk.has("p1/npm/deep") && !disk.has("p2/go"));
    assert!(disk.has("p2"), "a VM can have it as its share");
}

#[test]
fn what_is_too_much_goes_from_the_oldest_on() {
    let disk = Disk::new();
    for (path, hours) in [("p1/a", 4), ("p1/b", 3), ("p1/c", 2)] {
        disk.file(path, GB / 2, hours);
    }
    let done = disk.cache().prune(ONE_GB, disk.now, false);
    assert_eq!((removed(&done), done.left), (vec![("p1", 1, GB / 2)], GB));
    assert!(!disk.has("p1/a") && disk.has("p1/b") && disk.has("p1/c"));
    let without = CacheBounds {
        max_gb: 0,
        max_age_days: 0,
    };
    assert_eq!(disk.cache().prune(without, disk.now, false).total(), (0, 0));
}

/// Such a file can be a download that goes on, however little place there is.
#[test]
fn what_changed_a_moment_ago_stays() {
    let disk = Disk::new();
    disk.file("p1/a", 3 * GB, 0);
    let done = disk.cache().prune(ONE_GB, disk.now, false);
    assert_eq!((done.total(), done.left), ((0, 0), 3 * GB));
}

/// A job can give its files any time. Then the day on which it did so counts.
#[test]
fn a_time_in_the_future_keeps_no_file() {
    let disk = Disk::new();
    let now = disk.now;
    disk.file_at("p1-jobs/forged", 8, now + DAY * 4000);
    let later = now + DAY * 31;
    let done = disk.cache().prune(DAYS_30, later, false);
    // Only Unix knows when a file changed in truth. Elsewhere there are no such jobs.
    assert_eq!(done.total().0, usize::from(cfg!(unix)));
}

#[test]
fn what_was_written_or_went_away_since_the_look_is_left_alone() {
    let disk = Disk::new();
    for path in ["p1/a", "p1/b", "p1/c"] {
        disk.file(path, 8, 31 * 24);
    }
    let cache = disk.cache();
    let files = cache.files(disk.now);
    write(cache.root().join("p1/a"), "in use again").unwrap();
    std::fs::remove_file(cache.root().join("p1/b")).unwrap();
    let done = cache.remove(files, 24, false);
    assert_eq!((removed(&done), done.failed, done.left), (vec![("p1", 1, 8)], 1, 16));
    assert!(disk.has("p1/a") && !disk.has("p1/c"));
}

#[test]
fn a_cache_that_is_not_there_is_empty() {
    let disk = Disk::new();
    assert_eq!(disk.cache().size(), None);
    assert_eq!(disk.cache().prune(DAYS_30, disk.now, false), CachePrune::default());
    write(disk.cache().root(), "a file").unwrap();
    assert_eq!(disk.cache().size(), None);
    assert_eq!(folder_of(Path::new("")), "");
    assert_eq!(folder_of(Path::new("\u{1b}[2Jp1/file")), "[2Jp1");
}

/// A file is not too new to go here, and what is not a folder of the cache is left alone.
#[test]
fn a_cache_is_cleared_of_its_own_folders() {
    let disk = Disk::new();
    for file in ["p1/npm/new", "p1-jobs/go/new", "photos/cat", "note"] {
        disk.file(file, 5, 0);
    }
    let cache = disk.cache();
    let is_ours = |folder: &str| folder == "p1";
    let planned = cache.clear(is_ours, true);
    assert_eq!(removed(&planned), [("p1", 1, 5), ("p1-jobs", 1, 5)]);
    assert!(disk.has("p1/npm/new"));

    let done = cache.clear(is_ours, false);
    assert_eq!((&done, done.total(), done.left), (&planned, (2, 10), 0));
    assert!(disk.has("p1") && !disk.has("p1/npm") && !disk.has("p1-jobs/go"));
    assert!(disk.has("photos/cat") && disk.has("note"));
}
