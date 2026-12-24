//! What the status shows besides the instances. `FleetStatusBox` in Swift.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};

use kinhin_core::redact::LogRedactor;
use kinhin_domain::{RedactedText, RuntimeId, Timestamp};
use tokio::sync::watch;

use crate::lock::lock;
use crate::pins::Pins;
use crate::settings::Settings;
use crate::status::{Alert, FleetStatus, QueuedJob};

/// The most jobs the status lists.
const LISTED: usize = 200;

/// Holds the status and tells when it changes.
pub(crate) struct Board {
    /// The pins are under the lock of the queue they are about, so that the status never shows one without the other.
    state: Mutex<State>,
    redactor: Arc<LogRedactor>,
    changes: watch::Sender<u64>,
}

struct State {
    status: FleetStatus,
    pins: Pins,
}

impl State {
    /// Lists `jobs` by the pins. Returns where the pinned ones run, in their order.
    fn list(&mut self, jobs: Vec<QueuedJob>) -> Vec<RuntimeId> {
        self.status.queued_jobs = self.pins.arrange(jobs);
        self.status.queued_jobs.truncate(LISTED);
        let pinned = self.status.queued_jobs.iter().take_while(|job| job.pinned);
        pinned.map(|job| job.pool).collect()
    }
}

impl Board {
    /// The board of a fleet that is stopped.
    pub(crate) fn new(settings: &Settings, now: Timestamp, redactor: Arc<LogRedactor>) -> Self {
        let status = FleetStatus {
            running: false,
            paused: false,
            draining: false,
            auto_resume: settings.auto_resume,
            poll_interval: settings.poll_interval,
            current_poll_interval: None,
            slowdown: None,
            queue_polled_at: None,
            queue_depth: 0,
            queue_by_forge: BTreeMap::new(),
            queue_by_repo: None,
            queued_jobs: Vec::new(),
            running_by_repo: None,
            desired: 0,
            capacity_cap: settings.bounds.capacity,
            job_capacity: settings.bounds.job_capacity(settings.runners),
            docker_cap: settings.docker_cap,
            runtime: RuntimeId::Docker,
            forges: Vec::new(),
            records: Vec::new(),
            alerts: Vec::new(),
            disk_pressure_notice: None,
            updated_at: now,
        };
        Self {
            state: Mutex::new(State {
                status,
                pins: Pins::default(),
            }),
            redactor,
            changes: watch::Sender::new(0),
        }
    }

    /// What is on it now.
    pub(crate) fn read(&self) -> FleetStatus {
        lock(&self.state).status.clone()
    }

    /// Whether the engine looks after the fleet.
    pub(crate) fn is_running(&self) -> bool {
        lock(&self.state).status.running
    }

    /// Whether new instances are held back.
    pub(crate) fn is_paused(&self) -> bool {
        lock(&self.state).status.paused
    }

    /// Changes the status.
    pub(crate) fn change(&self, change: impl FnOnce(&mut FleetStatus)) {
        change(&mut lock(&self.state).status);
        self.touch();
    }

    /// Raises the alert of `source` as the newest, or clears it with `None`.
    pub(crate) fn alert(&self, source: &str, message: Option<String>) {
        let message = message.map(|message| RedactedText::new(&message, &*self.redactor));
        self.change(|status| {
            status.alerts.retain(|alert| alert.source != source);
            status.alerts.extend(message.map(|message| Alert {
                source: source.to_owned(),
                message,
            }));
        });
    }

    /// Shows `jobs`, which wait, with the pinned ones first. When they are all there are (`is_complete`), the pins of
    /// others are forgotten. `change` changes the rest of the status with it. Returns where the pinned
    /// ones run.
    pub(crate) fn show_queue(
        &self,
        jobs: Vec<QueuedJob>,
        is_complete: bool,
        change: impl FnOnce(&mut FleetStatus),
    ) -> Vec<RuntimeId> {
        let mut state = lock(&self.state);
        change(&mut state.status);
        if is_complete {
            state.pins.keep_only(&jobs);
        }
        let pinned = state.list(jobs);
        drop(state);
        self.touch();
        pinned
    }

    /// Pins the listed job `id` names, see [`Pins::add`].
    pub(crate) fn pin(&self, id: &str, index: Option<usize>) -> Option<QueuedJob> {
        let mut state = lock(&self.state);
        let jobs = std::mem::take(&mut state.status.queued_jobs);
        let job = state.pins.add(id, index, &jobs);
        state.list(jobs);
        drop(state);
        self.touch();
        job
    }

    /// Clears the pin `id` names, see [`Pins::remove`].
    pub(crate) fn unpin(&self, id: &str) -> bool {
        let mut state = lock(&self.state);
        let jobs = std::mem::take(&mut state.status.queued_jobs);
        let is_clear = state.pins.remove(id, &jobs);
        state.list(jobs);
        drop(state);
        self.touch();
        is_clear
    }

    /// Tells that something the status shows has changed.
    pub(crate) fn touch(&self) {
        self.changes.send_modify(|count| *count = count.wrapping_add(1));
    }

    /// Counts the changes.
    pub(crate) fn changes(&self) -> watch::Receiver<u64> {
        self.changes.subscribe()
    }
}
