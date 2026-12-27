//! The disks of the instances on a Mac: a sparse APFS disk image each, made and mounted with `hdiutil`.
//! `OutsideRunnerVolume+HDIUtil.swift`.

use std::collections::BTreeSet;
use std::fs::{self, DirBuilder, Permissions};
use std::io;
use std::os::unix::fs::{DirBuilderExt as _, PermissionsExt as _};
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::command::{Command, CommandRunner};
use kinhin_core::log::Log;
use kinhin_domain::ShellResult;
use serde::Deserialize;
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use crate::Error;
use crate::layout::Layout;
use crate::unix::cage::Disks;
use crate::unix::empty::empty_in_place;
use crate::unix::host::left_on;

/// Makes, mounts and unmounts disk images.
pub const HDIUTIL: &str = "/usr/bin/hdiutil";
const MAKE_TIME: Duration = Duration::from_mins(2);
const SHORT: Duration = Duration::from_mins(1);
/// `hdiutil` now and then fails on a busy Mac, and does it when it is asked again.
const ATTEMPTS: u32 = 3;
const RETRY_PAUSE: Duration = Duration::from_secs(1);
/// The rights of the folder that the disk is mounted on, while it is and while it is not.
const OPEN: u32 = 0o700;
const CLOSED: u32 = 0o500;
/// The most of an answer that a reason shows.
const EXCERPT: usize = 500;

/// What is mounted on a folder of an instance: what is left there, and the file system of the instance's folder. A test
/// answers without a disk.
pub type Left = dyn Fn(&str, &str) -> io::Result<Option<u64>> + Send + Sync;

/// The disks of the instances of this Mac.
#[derive(Clone)]
pub struct MacDisks {
    /// [`HDIUTIL`].
    pub hdiutil: PathBuf,
    /// Runs it.
    pub runner: Arc<dyn CommandRunner>,
    /// What is left on the disk that is mounted on the first folder; `None` when that is on the same disk as the second.
    pub left: Arc<Left>,
    /// Gets what had to be tried again.
    pub log: Log,
}

/// What `hdiutil info -plist` says.
#[derive(Deserialize)]
struct Info {
    images: Vec<Image>,
}

/// An image that is attached.
#[derive(Deserialize)]
#[serde(rename_all = "kebab-case")]
struct Image {
    #[serde(default)]
    image_path: String,
    #[serde(default)]
    system_entities: Vec<Entity>,
}

#[derive(Deserialize)]
#[serde(rename_all = "kebab-case")]
struct Entity {
    dev_entry: Option<String>,
}

impl MacDisks {
    /// Those of this Mac.
    #[must_use]
    pub fn new(runner: Arc<dyn CommandRunner>, log: Log) -> Self {
        Self {
            hdiutil: HDIUTIL.into(),
            runner,
            left: Arc::new(left_on),
            log,
        }
    }

    async fn hdiutil(&self, layout: &Layout, words: &[&str], timeout: Duration) -> Result<ShellResult, Error> {
        let command = Command {
            timeout,
            ..Command::new(&self.hdiutil, words.iter().copied())
        };
        // Not cancelled: a disk that stays mounted takes its space for good.
        let done = self.runner.run(&command, &CancellationToken::new()).await;
        done.map_err(|error| unavailable(layout, error.to_string()))
    }

    async fn require(&self, layout: &Layout, words: &[&str], what: &str) -> Result<(), Error> {
        let done = self.hdiutil(layout, words, MAKE_TIME).await?;
        if done.succeeded() {
            Ok(())
        } else {
            Err(unavailable(layout, format!("{what} failed: {}", excerpt(&done))))
        }
    }

    async fn attach_new(&self, layout: &Layout, megabytes: u64) -> Result<(), Error> {
        let (image, volume, size) = (layout.image(), layout.volume(), format!("{megabytes}m"));
        let name = format!("kinhin-{}", layout.instance());
        let create = [
            "create", "-size", &size, "-type", "SPARSE", "-fs", "APFS", "-volname", &name, &image,
        ];
        self.require(layout, &create, "making the runner's disk").await?;
        // Not `-quiet`, which hides why it fails.
        let attach = [
            "attach",
            "-nobrowse",
            "-noautoopen",
            "-noverify",
            "-owners",
            "on",
            "-mountpoint",
            &volume,
            &image,
        ];
        self.require(layout, &attach, "mounting the runner's disk").await
    }

    /// The device of the whole disk for each time that the image is attached.
    async fn attachments(&self, layout: &Layout) -> Result<Vec<String>, Error> {
        let info = self.hdiutil(layout, &["info", "-plist"], SHORT).await?;
        if !info.succeeded() {
            return Err(unavailable(layout, format!("hdiutil info failed: {}", excerpt(&info))));
        }
        let told: Result<Info, _> = plist::from_bytes(info.stdout.as_bytes());
        let info = told.map_err(|_| unavailable(layout, "hdiutil info said nothing readable"))?;
        let image = layout.image();
        let real = fs::canonicalize(&image).ok();
        let real = real.and_then(|real| real.into_os_string().into_string().ok());
        let names: BTreeSet<_> = real.into_iter().chain([image]).collect();
        let own = info
            .images
            .into_iter()
            .filter(|image| names.contains(&image.image_path));
        // The first entity is the whole disk, and detaching it detaches the rest.
        let devices = own.filter_map(|image| image.system_entities.into_iter().find_map(|entity| entity.dev_entry));
        Ok(devices.collect())
    }

    async fn detach(&self, layout: &Layout, target: &str) -> Result<(), Error> {
        // A file that a process of the runner still had open keeps it busy for a moment.
        let ways: [&[&str]; 2] = [&["detach", "-quiet", target], &["detach", "-quiet", "-force", target]];
        for way in ways {
            if self.hdiutil(layout, way, SHORT).await?.succeeded() {
                break;
            }
        }
        // Whether it is gone is looked at afterwards.
        Ok(())
    }
}

#[async_trait]
impl Disks for MacDisks {
    async fn create(&self, layout: &Layout, limit: u64) -> Result<(), Error> {
        self.remove(layout).await?;
        let volume = layout.volume();
        make_mount_point(&volume)?;
        let megabytes = image_megabytes(limit);
        let mut attempt = 1;
        while let Err(error) = self.attach_new(layout, megabytes).await {
            if attempt == ATTEMPTS {
                return Err(error);
            }
            attempt += 1;
            self.log
                .warn(layout.instance().as_str(), &format!("{error}; trying again"));
            self.remove(layout).await?;
            sleep(RETRY_PAUSE).await;
        }
        if self.left(layout)?.is_none() {
            return Err(unavailable(layout, "its disk was not mounted"));
        }
        fs::set_permissions(volume, Permissions::from_mode(OPEN)).map_err(Error::from)
    }

    async fn remove(&self, layout: &Layout) -> Result<(), Error> {
        for device in self.attachments(layout).await? {
            self.detach(layout, &device).await?;
        }
        if self.left(layout)?.is_some() {
            self.detach(layout, &layout.volume()).await?;
        }
        if !self.attachments(layout).await?.is_empty() || self.left(layout)?.is_some() {
            return Err(unavailable(layout, "its disk could not be unmounted"));
        }
        match fs::remove_file(layout.image()) {
            Err(error) if error.kind() != io::ErrorKind::NotFound => Err(error.into()),
            _ => Ok(()),
        }
    }

    fn left(&self, layout: &Layout) -> io::Result<Option<u64>> {
        (self.left)(&layout.volume(), layout.root())
    }
}

/// The empty folder that a disk is mounted on. It is closed while nothing is, so that nothing lands on this Mac's own disk
/// through it: the runner may write below it, and could not open it again.
fn make_mount_point(volume: &str) -> io::Result<()> {
    let made = match fs::symlink_metadata(volume) {
        // What was written into it while nothing was mounted on it.
        Ok(_) => empty_in_place(volume),
        Err(_) => DirBuilder::new().mode(CLOSED).create(volume),
    };
    made.and_then(|()| fs::set_permissions(volume, Permissions::from_mode(CLOSED)))
}

/// The size of a disk whose image takes at most `limit` bytes when it is full. The maps and bands of the image come on top:
/// for a full disk of 300 MB they measured 4 MB.
const fn image_megabytes(limit: u64) -> u64 {
    limit.saturating_sub(limit / 64 + (16 << 20)) >> 20
}

fn excerpt(result: &ShellResult) -> String {
    let said = result.stderr.trim();
    if said.is_empty() {
        format!("exit {}", result.exit_code)
    } else {
        said.chars().take(EXCERPT).collect()
    }
}

fn unavailable(layout: &Layout, reason: impl Into<String>) -> Error {
    Error::unavailable(layout.instance().as_str(), reason)
}
