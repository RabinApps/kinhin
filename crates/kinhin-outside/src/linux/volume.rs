//! The instance's own disk: a sparse file with an ext4 file system that `fuse2fs` mounts as this user, so that no start
//! needs root. `OutsideRunnerVolume+Fuse2fs.swift`. What the machine needs once, as root: `fuse2fs`, and
//! `user_allow_other` in `/etc/fuse.conf`.
//!
//! Every folder that a guest or the runner can write to is on it, so a write past the limit fails with "No space left on
//! device" instead of reaching the machine's disk, however fast the step is. It does not give back what is deleted on it.

use std::fs::{self, File, Permissions};
use std::io;
use std::os::unix::fs::{DirBuilderExt as _, OpenOptionsExt as _, PermissionsExt as _};
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandRunner};
use rustix::process::{getegid, geteuid};
use tokio_util::sync::CancellationToken;

use super::empty::{open_folder, set_mode};
use crate::Error;
use crate::disk::{image_bytes, make_file_system_arguments, mount_arguments};
use crate::layout::Layout;
use crate::mount_table::{Mount, parse};
use crate::prerequisite::Find;
use crate::unix::cage::Disks;
use crate::unix::empty::empty_in_place;
use crate::unix::host::left_on;

const MAKE_TIME: Duration = Duration::from_mins(2);
const UNMOUNT_TIME: Duration = Duration::from_mins(1);
/// The rights of the folder that the disk is mounted on, while it is and while it is not.
const OPEN: u32 = 0o700;
const CLOSED: u32 = 0o500;
/// The most of a tool's answer that a reason shows.
const EXCERPT: usize = 500;

/// What the machine says about its mounts.
pub trait Mounts: Send + Sync {
    /// The mount table of this process.
    ///
    /// # Errors
    /// It cannot be read.
    fn table(&self) -> io::Result<String>;

    /// What is left on the disk that is mounted at `volume`; `None` when nothing is, but the folder is on the disk of
    /// `root` or missing.
    ///
    /// # Errors
    /// The disk does not answer.
    fn left(&self, volume: &str, root: &str) -> io::Result<Option<u64>>;
}

/// Those of this machine.
#[derive(Clone, Copy, Debug)]
pub struct SystemMounts;

impl Mounts for SystemMounts {
    fn table(&self) -> io::Result<String> {
        fs::read_to_string("/proc/self/mountinfo")
    }

    fn left(&self, volume: &str, root: &str) -> io::Result<Option<u64>> {
        left_on(volume, root)
    }
}

/// The programs that make, mount and unmount the disk.
#[derive(Clone, Debug)]
pub struct VolumeTools {
    /// `mkfs.ext4`.
    pub make: PathBuf,
    /// `fuse2fs`.
    pub mount: PathBuf,
    /// `fusermount3`.
    pub unmount: PathBuf,
}

impl VolumeTools {
    /// Those of this machine. One that is not there keeps its name, for the error of whoever runs it.
    #[must_use]
    pub fn of_machine(find: &Find) -> Self {
        let tool = |name: &str| find(name).unwrap_or_else(|| name.into());
        Self {
            make: tool("mkfs.ext4"),
            mount: tool("fuse2fs"),
            unmount: tool("fusermount3"),
        }
    }
}

/// The disks of the instances of this machine.
#[derive(Clone)]
pub struct FuseDisks {
    /// The programs.
    pub tools: VolumeTools,
    /// Runs them.
    pub runner: Arc<dyn CommandRunner>,
    /// What is mounted.
    pub mounts: Arc<dyn Mounts>,
}

impl FuseDisks {
    fn of(&self, layout: &Layout) -> Volume {
        Volume {
            layout: layout.clone(),
            tools: self.tools.clone(),
            runner: Arc::clone(&self.runner),
            mounts: Arc::clone(&self.mounts),
        }
    }
}

#[async_trait]
impl Disks for FuseDisks {
    async fn create(&self, layout: &Layout, limit: u64) -> Result<(), Error> {
        self.of(layout).create(image_bytes(limit)).await
    }

    async fn remove(&self, layout: &Layout) -> Result<(), Error> {
        self.of(layout).remove().await
    }

    fn left(&self, layout: &Layout) -> io::Result<Option<u64>> {
        self.mounts.left(&layout.volume(), layout.root())
    }
}

/// The disk of one instance.
#[derive(Clone)]
pub struct Volume {
    /// Where it is.
    pub layout: Layout,
    /// The programs.
    pub tools: VolumeTools,
    /// Runs them.
    pub runner: Arc<dyn CommandRunner>,
    /// What is mounted.
    pub mounts: Arc<dyn Mounts>,
}

impl Volume {
    /// A new, empty disk of `bytes`, mounted. What an earlier one held is gone.
    ///
    /// # Errors
    /// The disk cannot be made or mounted.
    pub async fn create(&self, bytes: u64) -> Result<(), Error> {
        self.remove().await?;
        self.make_files(bytes)?;
        let (user, group) = (geteuid().as_raw(), getegid().as_raw());
        let make = make_file_system_arguments(&self.layout, user, group);
        self.run(&self.tools.make, make, "making the runner's disk").await?;
        let volume = self.layout.volume();
        // `fusermount3` mounts only where an ordinary user may write. Nothing of the runner runs yet.
        let folder = open_folder(&volume).and_then(|folder| set_mode(&folder, OPEN).map(|()| folder))?;
        let mount = mount_arguments(&self.layout);
        // It returns once the disk is mounted and goes on in the background.
        let mounted = self.run(&self.tools.mount, mount, "mounting the runner's disk").await;
        // The folder below the disk, which has the name now.
        let closed = set_mode(&folder, CLOSED).map_err(Error::from);
        let said = mounted.and_then(|said| closed.map(|()| said))?;
        match self.mounts.left(&volume, self.layout.root())? {
            Some(_) => fs::set_permissions(volume, Permissions::from_mode(OPEN)).map_err(Error::from),
            // It ends well all the same.
            None => Err(self.unavailable(format!("its disk was not mounted: {said}"))),
        }
    }

    /// The folder that the disk is mounted on, and its image, which takes only what is written.
    fn make_files(&self, bytes: u64) -> io::Result<()> {
        let volume = self.layout.volume();
        // What was written into the folder while nothing was mounted on it.
        let emptied = match fs::symlink_metadata(&volume) {
            Ok(_) => empty_in_place(&volume),
            // Closed while nothing is mounted on it, so that nothing lands on the machine's disk through it: the runner
            // may write below it, and could not open it again.
            Err(_) => fs::DirBuilder::new().mode(CLOSED).create(&volume),
        };
        emptied
            .and_then(|()| fs::set_permissions(&volume, Permissions::from_mode(CLOSED)))
            .and_then(|()| {
                let mut new = File::options();
                new.write(true).create_new(true).mode(0o600).open(self.layout.image())
            })
            .and_then(|image| image.set_len(bytes))
    }

    /// Unmounts the disk and deletes it. Nothing when there is none.
    ///
    /// # Errors
    /// It is still mounted. Its image stays then.
    pub async fn remove(&self) -> Result<(), Error> {
        // The last mounted first: it is the one on top. One at a time, for two on the same folder.
        for mount in self.own_mounts()?.into_iter().rev() {
            self.unmount(&mount.point).await?;
        }
        let left = self.mounts.left(&self.layout.volume(), self.layout.root())?;
        if left.is_some() || !self.own_mounts()?.is_empty() {
            return Err(self.unavailable("its disk could not be unmounted"));
        }
        match fs::remove_file(self.layout.image()) {
            Err(error) if error.kind() != io::ErrorKind::NotFound => Err(error.into()),
            _ => Ok(()),
        }
    }

    /// Where the image is mounted, also by a `fuse2fs` that was killed, and what else is on its folder.
    fn own_mounts(&self) -> io::Result<Vec<Mount>> {
        let (volume, image) = (self.layout.volume(), self.layout.image());
        let is_own = |mount: &Mount| mount.point == volume || (mount.kind.starts_with("fuse") && mount.source == image);
        let table = self.mounts.table();
        table.map(|table| parse(&table).into_iter().filter(is_own).collect())
    }

    async fn unmount(&self, point: &str) -> Result<(), Error> {
        // A file that a process of the runner still had open keeps it busy for a moment. Without waiting for that, it
        // goes once the file is closed.
        let ways: [&[&str]; 2] = [&["-u", "-q", point], &["-u", "-z", "-q", point]];
        for way in ways {
            let command = Command {
                timeout: UNMOUNT_TIME,
                ..Command::new(&self.tools.unmount, way.iter().copied())
            };
            // Not cancelled: a disk that stays mounted takes its space for good.
            let done = self.runner.run(&command, &CancellationToken::new()).await;
            if done.map_err(|error| self.unavailable(error.to_string()))?.succeeded() {
                break;
            }
        }
        // Whether it is gone, the table says.
        Ok(())
    }

    /// Returns what `program` complained about.
    async fn run(&self, program: &PathBuf, arguments: Vec<String>, what: &str) -> Result<String, Error> {
        let command = Command {
            timeout: MAKE_TIME,
            ..Command::new(program, arguments)
        };
        let done = self.runner.run(&command, &CancellationToken::new()).await;
        let (is_well, said) = match done {
            Ok(result) => (result.succeeded(), result.stderr.trim().chars().take(EXCERPT).collect()),
            Err(error) => (false, error.to_string()),
        };
        if is_well {
            Ok(said)
        } else {
            Err(self.unavailable(format!("{what} failed: {said}")))
        }
    }

    fn unavailable(&self, reason: impl Into<String>) -> Error {
        Error::unavailable(self.layout.instance().as_str(), reason)
    }
}
