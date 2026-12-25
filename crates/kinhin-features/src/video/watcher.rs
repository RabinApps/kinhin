//! Notices when the files of a project's videos change, for `kinhin video build --watch`. `VideoWatcher.swift`.
//!
//! It looks again and again. What a build writes does not count, or each one would start the next.

use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::time::{Duration, SystemTime};

use kinhin_core::os::FileKind;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use super::Repository;

/// How much is looked at each time.
const MOST_ENTRIES: usize = 20_000;

/// The files of a project's videos, and when each one changed.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Snapshot(BTreeMap<String, (Option<SystemTime>, u64)>);

/// What is there after a change, and the paths that changed, in order.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Changes {
    /// All files.
    pub snapshot: Snapshot,
    /// Those that came, went or are different.
    pub paths: Vec<String>,
}

/// How often it looks.
#[derive(Clone, Copy, Debug)]
pub struct WatchPace {
    /// Between two looks.
    pub poll: Duration,
    /// How long nothing may have changed before it counts as done: an editor saves in bursts.
    pub settle: Duration,
}

impl Default for WatchPace {
    fn default() -> Self {
        Self {
            poll: Duration::from_secs(1),
            settle: Duration::from_millis(500),
        }
    }
}

impl Snapshot {
    /// The files of `repository` now. Hidden ones and what builds make are left out.
    #[must_use]
    pub fn of(repository: &Repository) -> Self {
        let mut files = BTreeMap::new();
        let mut left = MOST_ENTRIES;
        let mut folders = vec![(repository.videos_folder(), String::new())];
        while let Some((folder, prefix)) = folders.pop() {
            for (path, name) in repository.entries(&folder).into_iter().take(left) {
                left -= 1;
                let shown = format!("{prefix}{name}");
                if name.starts_with('.') || shown == "out" {
                    continue;
                }
                // One that cannot be seen does not count: the next look may see it.
                let Ok(info) = repository.os.symlink_metadata(&path) else {
                    continue;
                };
                if info.kind == FileKind::Directory {
                    folders.push((path, format!("{shown}/")));
                } else {
                    let changed = fs::metadata(&path).and_then(|info| info.modified());
                    files.insert(shown, (changed.ok(), info.size));
                }
            }
        }
        Self(files)
    }

    /// The paths that are not the same in `later`.
    fn changes(&self, later: &Self) -> Vec<String> {
        let all: BTreeSet<_> = self.0.keys().chain(later.0.keys()).collect();
        let changed = all.into_iter().filter(|path| self.0.get(*path) != later.0.get(*path));
        changed.cloned().collect()
    }
}

/// Waits until something is not as in `since`, and then until nothing changes any more. `None` when it was cancelled.
pub async fn wait_for_change(
    repository: &Repository,
    since: &Snapshot,
    pace: WatchPace,
    cancel: &CancellationToken,
) -> Option<Changes> {
    let mut current = since.clone();
    let mut pause = pace.poll;
    loop {
        tokio::select! {
            () = cancel.cancelled() => return None,
            () = sleep(pause) => {}
        }
        let latest = Snapshot::of(repository);
        let is_still = latest == current;
        current = latest;
        let paths = since.changes(&current);
        if is_still && !paths.is_empty() {
            return Some(Changes {
                snapshot: current,
                paths,
            });
        }
        pause = if paths.is_empty() { pace.poll } else { pace.settle };
    }
}

#[cfg(test)]
mod tests {
    use std::io;

    use kinhin_testkit::os::Call;

    use super::super::projects::tests::Rig;
    use super::*;

    const QUICK: WatchPace = WatchPace {
        poll: Duration::from_millis(1),
        settle: Duration::from_millis(1),
    };

    #[test]
    fn what_a_build_writes_is_no_change() {
        let rig = Rig::new();
        assert_eq!(Snapshot::of(&rig.repository), Snapshot::default());
        for file in [
            "launch.yml",
            "music/a.mp3",
            "social/out/b.yml",
            "out/a.mp4",
            ".cache/x",
            ".gitignore",
        ] {
            rig.write(&format!(".kinhin/videos/{file}"), "");
        }
        let seen = Snapshot::of(&rig.repository);
        let files = ["launch.yml", "music/a.mp3", "social/out/b.yml"];
        assert_eq!(Snapshot::default().changes(&seen), files);
        assert_eq!(seen.changes(&seen), Vec::<String>::new());
        rig.os.fail(Call::SymlinkMetadata, 1, io::ErrorKind::PermissionDenied);
        assert!(Snapshot::of(&rig.repository).0.len() < files.len());
    }

    /// `VideoWatcherTests`: it waits for a change, and for the end of a burst of them.
    #[tokio::test]
    async fn a_change_is_told_once_it_is_over() {
        let rig = Rig::new();
        rig.write(".kinhin/videos/launch.yml", "a");
        rig.write(".kinhin/videos/old.yml", "a");
        let since = Snapshot::of(&rig.repository);
        let cancel = CancellationToken::new();
        let waiting = wait_for_change(&rig.repository, &since, QUICK, &cancel);
        let change = async {
            sleep(Duration::from_millis(5)).await;
            rig.write(".kinhin/videos/launch.yml", "longer");
            fs::remove_file(rig.repository.at(".kinhin/videos/old.yml")).unwrap();
            rig.write(".kinhin/videos/new.yml", "");
        };
        // All three come without a pause, so no look falls between them and finds nothing new.
        let (changes, ()) = tokio::join!(waiting, change);
        let changes = changes.unwrap();
        assert_eq!(changes.paths, ["launch.yml", "new.yml", "old.yml"]);
        assert_eq!(changes.snapshot, Snapshot::of(&rig.repository));
    }

    #[tokio::test]
    async fn it_waits_until_it_is_cancelled() {
        let rig = Rig::new();
        let cancel = CancellationToken::new();
        let since = Snapshot::of(&rig.repository);
        let waiting = wait_for_change(&rig.repository, &since, QUICK, &cancel);
        let end = async {
            sleep(Duration::from_millis(5)).await;
            cancel.cancel();
        };
        assert_eq!(tokio::join!(waiting, end).0, None);
        let usual = WatchPace::default();
        assert!(usual.settle < usual.poll);
    }
}
