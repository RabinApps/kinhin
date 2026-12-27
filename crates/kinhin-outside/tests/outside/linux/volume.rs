//! `OutsideRunnerVolumeTests` with made-up tools: nothing is mounted.

use std::collections::VecDeque;
use std::fs;
use std::io;
use std::os::unix::fs::MetadataExt as _;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandError, CommandRunner, OnText};
use kinhin_domain::ShellResult;
use kinhin_outside::disk::image_bytes;
use kinhin_outside::layout::Layout;
use kinhin_outside::linux::volume::{FuseDisks, Mounts, SystemMounts, Volume, VolumeTools};
use kinhin_outside::unix::cage::Disks as _;
use kinhin_testkit::command::{FakeRunner, Reply};
use tempfile::TempDir;
use tokio_util::sync::CancellationToken;

use crate::unix::scratch;

/// Answers in the order of the questions; the last answer stays.
struct Table {
    tables: Mutex<VecDeque<io::Result<String>>>,
    left: Mutex<VecDeque<io::Result<Option<u64>>>>,
}

impl Mounts for Table {
    fn table(&self) -> io::Result<String> {
        self.tables
            .lock()
            .unwrap()
            .pop_front()
            .unwrap_or_else(|| Ok(String::new()))
    }

    fn left(&self, _volume: &str, _root: &str) -> io::Result<Option<u64>> {
        self.left.lock().unwrap().pop_front().unwrap_or(Ok(None))
    }
}

struct Bench {
    _folder: TempDir,
    layout: Layout,
    runner: Arc<FakeRunner>,
    volume: Volume,
}

impl Bench {
    fn new(tables: impl IntoIterator<Item = io::Result<String>>, left: impl IntoIterator<Item = Option<u64>>) -> Self {
        let (folder, layout) = scratch();
        let runner = Arc::new(FakeRunner::new());
        let volume = Volume {
            layout: layout.clone(),
            tools: VolumeTools {
                make: PathBuf::from("mkfs"),
                mount: PathBuf::from("fuse2fs"),
                unmount: PathBuf::from("fusermount"),
            },
            runner: runner.clone(),
            mounts: Arc::new(Table {
                tables: Mutex::new(tables.into_iter().collect()),
                left: Mutex::new(left.into_iter().map(Ok).collect()),
            }),
        };
        Self {
            _folder: folder,
            layout,
            runner,
            volume,
        }
    }

    fn unavailable(&self, reason: &str) -> String {
        format!("{} keeps its runner outside the VM: {reason}", self.layout.instance())
    }

    /// The first two words of each command.
    fn ran(&self) -> Vec<String> {
        self.runner
            .calls()
            .iter()
            .map(|words| words[..words.len().min(3)].join(" "))
            .collect()
    }
}

fn silent() -> io::Error {
    io::ErrorKind::NotConnected.into()
}

#[tokio::test]
async fn a_disk_is_made_new_and_mounted() {
    let bench = Bench::new([], [None, Some(5)]);
    // What a start before it left on the machine's disk.
    fs::create_dir(bench.layout.volume()).unwrap();
    fs::write(format!("{}/old", bench.layout.volume()), "").unwrap();
    fs::write(bench.layout.image(), "old").unwrap();
    bench.volume.create(1 << 30).await.unwrap();
    let image = fs::metadata(bench.layout.image()).unwrap();
    assert_eq!((image.len(), image.mode() & 0o777), (1 << 30, 0o600));
    assert!(image.blocks() < 100);
    let folder = fs::metadata(bench.layout.volume()).unwrap();
    assert_eq!(folder.mode() & 0o777, 0o700);
    assert!(!Path::new(&format!("{}/old", bench.layout.volume())).exists());
    assert_eq!(bench.ran().len(), 2);
}

#[tokio::test]
async fn a_disk_that_cannot_be_made_is_said() {
    let bench = Bench::new([], [None, None]);
    // By an argument that only this tool has.
    bench
        .runner
        .on("-F", [Reply::fails(1, " no space \n"), Reply::Missing, Reply::says("")]);
    let silent_failure = Reply::fails(0, " no write access \n");
    bench.runner.on("-o", [Reply::fails(1, "bad"), silent_failure]);
    let why = bench.volume.create(1).await.unwrap_err().to_string();
    assert_eq!(why, bench.unavailable("making the runner's disk failed: no space"));
    let closed = fs::metadata(bench.layout.volume()).unwrap();
    assert_eq!(closed.mode() & 0o777, 0o500);

    let why = bench.volume.create(1).await.unwrap_err().to_string();
    assert!(
        why.contains("making the runner's disk failed: ") && why.contains("os error 2"),
        "{why}"
    );
    let why = bench.volume.create(1).await.unwrap_err().to_string();
    assert_eq!(why, bench.unavailable("mounting the runner's disk failed: bad"));
    let why = bench.volume.create(1).await.unwrap_err().to_string();
    assert_eq!(why, bench.unavailable("its disk was not mounted: no write access"));
    let closed = fs::metadata(bench.layout.volume()).unwrap();
    assert_eq!(closed.mode() & 0o777, 0o500);

    let bench = Bench::new([], []);
    fs::remove_dir(bench.layout.root()).unwrap();
    bench.volume.create(1).await.unwrap_err();
    // The one of an earlier start is still there.
    let why = Bench::new([], [Some(1)])
        .volume
        .create(1)
        .await
        .unwrap_err()
        .to_string();
    assert!(why.ends_with("its disk could not be unmounted"), "{why}");
    // The disk does not say what is left: before it is made, and after.
    for left in [vec![Err(silent())], vec![Ok(None), Err(silent())]] {
        let bench = Bench::new([], []);
        let volume = Volume {
            mounts: Arc::new(Table {
                tables: Mutex::default(),
                left: Mutex::new(left.into()),
            }),
            ..bench.volume.clone()
        };
        volume.create(1).await.unwrap_err();
    }
}

/// Notes the rights of the folder while each command runs, and removes that folder when asked.
struct Rights {
    folder: String,
    seen: Mutex<Vec<u32>>,
    removes: bool,
}

#[async_trait]
impl CommandRunner for Rights {
    async fn stream(
        &self,
        _command: &Command,
        _cancel: &CancellationToken,
        _on_stdout: &mut OnText<'_>,
    ) -> Result<ShellResult, CommandError> {
        let mode = fs::metadata(&self.folder).unwrap().mode() & 0o777;
        self.seen.lock().unwrap().push(mode);
        if self.removes {
            fs::remove_dir(&self.folder).unwrap();
        }
        Ok(ShellResult::default())
    }
}

/// `fusermount3` mounts for an ordinary user only where that one may write.
#[tokio::test]
async fn the_folder_of_the_disk_is_open_only_for_the_mount() {
    for (removes, seen) in [(false, vec![0o500, 0o700]), (true, vec![0o500])] {
        let bench = Bench::new([], [None, Some(5)]);
        let rights = Arc::new(Rights {
            folder: bench.layout.volume(),
            seen: Mutex::default(),
            removes,
        });
        let volume = Volume {
            runner: rights.clone(),
            ..bench.volume.clone()
        };
        assert_eq!(volume.create(1).await.is_err(), removes);
        assert_eq!(*rights.seen.lock().unwrap(), seen);
    }
}

#[tokio::test]
async fn a_disk_goes_with_every_mount_of_it() {
    let bench = Bench::new([], []);
    // Nothing is there.
    bench.volume.remove().await.unwrap();
    assert_eq!(bench.ran(), Vec::<String>::new());

    let (volume, image) = (bench.layout.volume(), bench.layout.image());
    let line = |point: &str, kind: &str, source: &str| format!("1 2 0:1 / {point} rw - {kind} {source} rw\n");
    let table = [
        line(&volume, "tmpfs", "tmpfs"),
        line("/elsewhere", "fuse.fuse2fs", &image),
        line("/other", "fuse.fuse2fs", "/other.image"),
        line("/copy", "ext4", &image),
    ];
    let volume_of = |table: io::Result<String>| Volume {
        mounts: Arc::new(Table {
            tables: Mutex::new([table].into()),
            left: Mutex::default(),
        }),
        ..bench.volume.clone()
    };
    // The one on top first. It is busy, and goes once nothing uses it.
    bench.runner.on("-u", [Reply::fails(1, "busy"), Reply::says("")]);
    volume_of(Ok(table.concat())).remove().await.unwrap();
    let words = |words: &str| words.split(' ').map(str::to_owned).collect::<Vec<_>>();
    assert_eq!(
        bench.runner.calls(),
        [
            words("fusermount -u -q /elsewhere"),
            words("fusermount -u -z -q /elsewhere"),
            words(&format!("fusermount -u -q {volume}")),
        ]
    );
    let bench = Bench::new([], []);
    let own = line(&bench.layout.volume(), "tmpfs", "tmpfs");
    let volume = Volume {
        mounts: Arc::new(Table {
            tables: Mutex::new([Ok(own)].into()),
            left: Mutex::default(),
        }),
        ..bench.volume.clone()
    };
    bench.runner.on("-u", [Reply::Missing]);
    let why = volume.remove().await.unwrap_err().to_string();
    assert!(why.contains("os error 2"), "{why}");
}

#[tokio::test]
async fn a_disk_that_stays_mounted_keeps_its_image() {
    let bench = Bench::new([], [Some(1)]);
    fs::write(bench.layout.image(), "").unwrap();
    let why = bench.volume.remove().await.unwrap_err().to_string();
    assert_eq!(why, bench.unavailable("its disk could not be unmounted"));
    assert!(Path::new(&bench.layout.image()).exists());

    // An image that is a folder cannot be removed as a file.
    let bench = Bench::new([], []);
    fs::create_dir(bench.layout.image()).unwrap();
    bench.volume.remove().await.unwrap_err();
    for tables in [vec![Err(silent())], vec![Ok(String::new()), Err(silent())]] {
        Bench::new(tables, []).volume.remove().await.unwrap_err();
    }
}

#[test]
fn the_mounts_of_this_machine() {
    let table = SystemMounts.table().unwrap();
    assert!(table.contains(" /proc "));
    let folder = tempfile::tempdir().unwrap();
    let root = folder.path().to_str().unwrap();
    let left = |volume: &str| SystemMounts.left(volume, root).unwrap();
    assert_eq!(left(&format!("{root}/missing")), None);
    assert_eq!(left(root), None);
    assert!(left("/proc").is_some());
}

#[test]
fn a_program_that_is_not_there_keeps_its_name() {
    let tools = VolumeTools::of_machine(&|name| (name == "fuse2fs").then(|| "/usr/bin/fuse2fs".into()));
    let paths = [tools.make, tools.mount, tools.unmount];
    assert_eq!(
        paths,
        ["mkfs.ext4", "/usr/bin/fuse2fs", "fusermount3"].map(std::path::PathBuf::from)
    );
}

/// As a helper and whoever removes an instance use them.
#[tokio::test]
async fn the_disks_of_the_instances() {
    let bench = Bench::new([], [None, Some(5), Some(6), None]);
    let disks = FuseDisks {
        tools: bench.volume.tools.clone(),
        runner: bench.runner.clone(),
        mounts: Arc::clone(&bench.volume.mounts),
    };
    disks.create(&bench.layout, 1 << 30).await.unwrap();
    let image = fs::metadata(bench.layout.image()).unwrap();
    assert_eq!(image.len(), image_bytes(1 << 30));
    assert_eq!(disks.left(&bench.layout).unwrap(), Some(6));
    disks.remove(&bench.layout).await.unwrap();
    assert!(!Path::new(&bench.layout.image()).exists());
}
