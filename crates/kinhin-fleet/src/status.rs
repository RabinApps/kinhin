//! What the engine says about itself. `FleetStatus.swift`, without what this engine does not do.

use std::collections::BTreeMap;

use kinhin_domain::{ForgeId, JobResources, RedactedText, RuntimeId, Timestamp, VmRecord};
use kinhin_plan::cadence::Slowdown;

use crate::healing::HealingStatus;

/// The fleet at one moment.
#[allow(
    clippy::struct_excessive_bools,
    reason = "each is a flag of its own in the status clients read"
)]
#[derive(Clone, Debug, PartialEq)]
pub struct FleetStatus {
    /// Whether the engine looks after the fleet.
    pub running: bool,
    /// When a start that no forge answered is tried again, while that is so. In the past while it is being tried.
    pub start_retry_at: Option<Timestamp>,
    /// Whether new instances are held back.
    pub paused: bool,
    /// Whether new instances are held back because a restart is waited for. Unlike a pause, an empty queue never ends
    /// this.
    pub draining: bool,
    /// Whether a pause ends by itself once the queue is empty.
    pub auto_resume: bool,
    /// `poll_interval` in seconds.
    pub poll_interval: u32,
    /// The seconds until the next look at the queue; `None` before the first.
    pub current_poll_interval: Option<u32>,
    /// Why that is longer than `poll_interval`, if it is.
    pub slowdown: Option<Slowdown>,
    /// When a forge last answered with its queue.
    pub queue_polled_at: Option<Timestamp>,
    /// How many jobs wait. Not kept up to date during a pause.
    pub queue_depth: usize,
    /// The jobs that wait, by account.
    pub queue_by_forge: BTreeMap<String, usize>,
    /// The jobs that wait, by repository; `None` when every account is one repository.
    pub queue_by_repo: Option<BTreeMap<String, usize>>,
    /// The first jobs in the queue: the pinned ones in the order of the pins, then the others, oldest first.
    pub queued_jobs: Vec<QueuedJob>,
    /// The jobs that run on this fleet, by repository; `None` when every account is one repository.
    pub running_by_repo: Option<BTreeMap<String, usize>>,
    /// How many instances the queue needs.
    pub desired: i64,
    /// The most instances there may be.
    pub capacity_cap: i64,
    /// How many jobs those could run.
    pub job_capacity: i64,
    /// The most instances each runtime has room for. One that is missing has only the limits of the fleet.
    pub capacity_by_runtime: BTreeMap<RuntimeId, i64>,
    /// Where the instances run that no route is about.
    pub runtime: RuntimeId,
    /// The accounts whose forge answers.
    pub forges: Vec<AttachedForge>,
    /// The instances.
    pub records: Vec<VmRecord>,
    /// What needs attention, the newest last.
    pub alerts: Vec<Alert>,
    /// Which images for projects are being made or could not be, while their jobs run in the usual one.
    pub image_notice: Option<String>,
    /// Why the disk holds back new instances, if it does.
    pub disk_pressure_notice: Option<String>,
    /// What healing is doing: the open events, and the newest others.
    pub healing: HealingStatus,
    /// When the engine last looked at everything.
    pub updated_at: Timestamp,
}

impl FleetStatus {
    /// The newest alert.
    #[must_use]
    pub fn last_error(&self) -> Option<&str> {
        self.alerts.last().map(|alert| alert.message.as_str())
    }
}

/// One thing that needs attention.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Alert {
    /// What it is about, such as `queue:main`. There is one alert for each.
    pub source: String,
    /// What is wrong.
    pub message: RedactedText,
}

/// An account whose forge answers.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AttachedForge {
    /// The account.
    pub account: String,
    /// Its forge.
    pub forge: ForgeId,
    /// Whether its jobs come from more than one repository.
    pub attributes_by_repo: bool,
}

/// A job that waits. `FleetJobsReport.Entry` in Swift.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct QueuedJob {
    /// What stays the same between two looks at the queue. No other job in the queue has it.
    pub id: String,
    /// The job's name.
    pub name: String,
    /// The repository, when the forge says.
    pub repo: Option<String>,
    /// The account.
    pub account: String,
    /// When the forge queued it, when it says.
    pub enqueued_at: Option<Timestamp>,
    /// Its place in the queue by age, from 1. A pin does not change it.
    pub position: usize,
    /// Where it is going to run.
    pub pool: RuntimeId,
    /// The image of its VM, when it runs in one that may run it.
    pub image: Option<String>,
    /// Why nothing starts for it: its labels are not on the runners of any one pool, or ask for a size it cannot have. For a label that no pool has at all
    /// only a pinned job in a VM says so, since the forge alone may know it. It is no demand.
    pub unservable: Option<String>,
    /// The CPUs and memory it asks for in its labels. `None` when it takes the configured size.
    pub resources: Option<JobResources>,
    /// Whether the user wants it to run next.
    pub pinned: bool,
}
