//! How much of this machine's disk a step may use. The limit itself is the instance's own disk, on Linux an ext4 image that
//! `fuse2fs` mounts as this user and on a Mac one of `hdiutil`: a write past it fails, however fast or short the step.
//!
//! What is watched is what that disk cannot answer: that the machine keeps its reserve free, since the image takes its
//! space as it is written, and that the disk is still mounted, since without it the folders would be on the machine's own
//! disk.

use std::fmt;

use kinhin_domain::StepEnvironmentKind;

use crate::layout::Layout;
use crate::spec::Spec;

const GIGABYTE: u64 = 1 << 30;
/// `reserve.disk_gb` when a spec does not name it.
const DEFAULT_RESERVE_GB: u32 = 10;
/// Less than this left on the disk is a full disk.
const FULL_MARGIN: u64 = 128 << 20;

/// How much a step may use, in bytes.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct DiskLimit {
    /// The size of the instance's disk.
    pub limit: u64,
    /// What has to stay free on this machine.
    pub floor: u64,
    /// What the steps run in, which decides how the machine and the setting are called.
    pub environment: StepEnvironmentKind,
}

/// What the machine says about its disks.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct DiskLook {
    /// What is free on this machine.
    pub free: u64,
    /// What is left on the instance's disk; `None` when it is not mounted.
    pub left: Option<u64>,
}

/// Why a step has to end.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Excess {
    /// The machine has less free than it has to keep.
    LowSpace {
        /// How people call the machine.
        machine: &'static str,
        /// What it has.
        free: u64,
        /// What it has to keep.
        floor: u64,
    },
    /// The disk is gone.
    Unmounted {
        /// Its size.
        limit: u64,
        /// The key of the config that sets it.
        setting: &'static str,
    },
    /// What cannot be measured could be any size.
    Unknown(String),
}

impl fmt::Display for Excess {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::LowSpace { machine, free, floor } => write!(
                formatter,
                "{machine} has {} of free disk space, less than the {} to keep (reserve.disk_gb)",
                size(*free),
                size(*floor)
            ),
            Self::Unmounted { limit, setting } => write!(
                formatter,
                "the step's disk of {} ({setting}) is no longer mounted",
                size(*limit)
            ),
            Self::Unknown(why) => write!(formatter, "the disk space the step uses cannot be measured: {why}"),
        }
    }
}

impl DiskLimit {
    /// A step may take as much of the machine through its folders as its environment has for a disk, or as much as the
    /// fleet plans with. What stays free is the fleet's own reserve.
    #[must_use]
    pub fn new(spec: &Spec) -> Self {
        let gigabytes = |count: u32| u64::from(count) * GIGABYTE;
        let planned = spec.environment().planned_disk_gb();
        Self {
            limit: gigabytes(spec.disk_gb.unwrap_or(planned)),
            floor: gigabytes(spec.reserve_disk_gb.unwrap_or(DEFAULT_RESERVE_GB)),
            environment: spec.environment(),
        }
    }

    /// How people call the machine.
    const fn machine(&self) -> &'static str {
        match self.environment {
            StepEnvironmentKind::Docker => "this Linux host",
            StepEnvironmentKind::TartVm | StepEnvironmentKind::AppleContainer => "this Mac",
        }
    }

    /// The key of the config that sets the limit.
    const fn setting(&self) -> &'static str {
        match self.environment {
            StepEnvironmentKind::Docker => "docker.disk_gb",
            StepEnvironmentKind::TartVm => "vm.disk_gb",
            StepEnvironmentKind::AppleContainer => "container.disk_gb",
        }
    }

    /// Why a step must not go on now; `None` when it may.
    #[must_use]
    pub const fn excess(&self, look: DiskLook) -> Option<Excess> {
        let (limit, floor, machine, setting) = (self.limit, self.floor, self.machine(), self.setting());
        match look {
            DiskLook { free, .. } if free < floor => Some(Excess::LowSpace { machine, free, floor }),
            DiskLook { left: None, .. } => Some(Excess::Unmounted { limit, setting }),
            DiskLook { .. } => None,
        }
    }

    /// What to tell a step whose command failed with its disk full: it saw only "No space left on device". `None` while
    /// there is room.
    #[must_use]
    pub fn full_message(&self, look: DiskLook) -> Option<String> {
        let is_full = look.left.is_some_and(|left| left < FULL_MARGIN);
        is_full.then(|| {
            format!(
                "kinhin: the step's folders on {} are full: together they hold at most {} ({})\n",
                self.machine(),
                size(self.limit),
                self.setting()
            )
        })
    }
}

/// The size of the file system for a disk that may take `limit` bytes, so that its image never takes more than that. The
/// machine's own map of the pieces of the file comes on top: ext4 needs one block of 4 KB for 340.
#[must_use]
pub const fn image_bytes(limit: u64) -> u64 {
    limit.saturating_sub(limit / 256 + (1 << 20))
}

/// The arguments of `mkfs.ext4`. No blocks are kept for root, no journal, which `fuse2fs` cannot write, and nothing for a
/// growth that never comes. The top folder is this user's. The file is new and all holes, which read as zeros, so
/// zeroing or discarding anything would only fill it.
#[must_use]
pub fn make_file_system_arguments(layout: &Layout, user: u32, group: u32) -> Vec<String> {
    let mut arguments = ["-q", "-F", "-m", "0", "-O", "^has_journal,^resize_inode", "-E"]
        .map(str::to_owned)
        .to_vec();
    arguments.push(format!("root_owner={user}:{group},lazy_itable_init=1,nodiscard"));
    arguments.push(layout.image());
    arguments
}

/// The arguments of `fuse2fs`.
///
/// - `allow_other`: Docker's daemon, which is root, binds the folders into a step's container. Without it a FUSE mount
///   refuses every user but its own.
/// - `default_permissions`: the kernel checks modes and owners, as on any disk. Without it `fuse2fs` lets user 0 do
///   anything.
/// - Not `fakeroot`, nor `uid=`: owners must be what they are, for handing a step's files back to matter.
/// - `noexec,nosuid,nodev`: nothing on it runs in the runner's sandbox, not even through `ld.so ./file`, which Landlock
///   does not stop.
#[must_use]
pub fn mount_arguments(layout: &Layout) -> Vec<String> {
    let options = "allow_other,default_permissions,noexec,nosuid,nodev";
    vec![layout.image(), layout.volume(), "-o".to_owned(), options.to_owned()]
}

/// A size for people, with one digit after the point.
fn size(bytes: u64) -> String {
    let tenths = u128::from(bytes) * 10 + u128::from(GIGABYTE / 2);
    let tenths = tenths / u128::from(GIGABYTE);
    format!("{}.{} GB", tenths / 10, tenths % 10)
}
