//! What the status shows besides the instances. `FleetStatusBox` in Swift.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};

use kinhin_core::redact::LogRedactor;
use kinhin_domain::{RedactedText, Timestamp};
use tokio::sync::watch;

use crate::lock::lock;
use crate::settings::Settings;
use crate::status::{Alert, FleetStatus};

/// Holds the status and tells when it changes.
pub(crate) struct Board {
    status: Mutex<FleetStatus>,
    redactor: Arc<LogRedactor>,
    changes: watch::Sender<u64>,
}

impl Board {
    /// The board of a fleet that is stopped.
    pub(crate) fn new(settings: &Settings, now: Timestamp, redactor: Arc<LogRedactor>) -> Self {
        let status = FleetStatus {
            running: false,
            paused: false,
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
            forges: Vec::new(),
            records: Vec::new(),
            alerts: Vec::new(),
            disk_pressure_notice: None,
            updated_at: now,
        };
        Self {
            status: Mutex::new(status),
            redactor,
            changes: watch::Sender::new(0),
        }
    }

    /// What is on it now.
    pub(crate) fn read(&self) -> FleetStatus {
        lock(&self.status).clone()
    }

    /// Whether the engine looks after the fleet.
    pub(crate) fn is_running(&self) -> bool {
        lock(&self.status).running
    }

    /// Whether new instances are held back.
    pub(crate) fn is_paused(&self) -> bool {
        lock(&self.status).paused
    }

    /// Changes the status.
    pub(crate) fn change(&self, change: impl FnOnce(&mut FleetStatus)) {
        change(&mut lock(&self.status));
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

    /// Tells that something the status shows has changed.
    pub(crate) fn touch(&self) {
        self.changes.send_modify(|count| *count = count.wrapping_add(1));
    }

    /// Counts the changes.
    pub(crate) fn changes(&self) -> watch::Receiver<u64> {
        self.changes.subscribe()
    }
}
