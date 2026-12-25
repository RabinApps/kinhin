//! What the status shows besides the instances. `FleetStatusBox` in Swift.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};

use kinhin_core::redact::LogRedactor;
use kinhin_domain::{RedactedText, Timestamp};
use tokio::sync::watch;

use crate::healing::HealingStatus;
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
    /// Why the token of an account cannot be used, by account. They share one alert.
    tokens: BTreeMap<String, String>,
}

/// The source of the alert about tokens that are missing or cannot be read. Healing and the alert rules know it by this
/// name, as in Swift.
const CREDENTIALS: &str = "credentials";

/// What keeps an account from its forge.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Obstacle<'a> {
    /// Its token is missing or cannot be read.
    Token(&'a str),
    /// Its forge refused it or did not answer.
    Forge(&'a str),
}

impl State {
    /// Raises the alert of `source` as the newest, or clears it with `None`.
    fn alert(&mut self, source: &str, message: Option<RedactedText>) {
        let alerts = &mut self.status.alerts;
        alerts.retain(|alert| alert.source != source);
        alerts.extend(message.map(|message| Alert {
            source: source.to_owned(),
            message,
        }));
    }

    /// Lists `jobs` by the pins. Returns the pinned ones, in their order.
    fn list(&mut self, jobs: Vec<QueuedJob>) -> Vec<QueuedJob> {
        self.status.queued_jobs = self.pins.arrange(jobs);
        self.status.queued_jobs.truncate(LISTED);
        let pinned = self.status.queued_jobs.iter().take_while(|job| job.pinned);
        pinned.cloned().collect()
    }
}

impl Board {
    /// The board of a fleet that is stopped.
    pub(crate) fn new(settings: &Settings, now: Timestamp, redactor: Arc<LogRedactor>) -> Self {
        let status = FleetStatus {
            running: false,
            start_retry_at: None,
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
            job_capacity: settings.job_capacity(&settings.systems),
            capacity_by_runtime: settings.shares.caps.clone(),
            runtime: settings.pools.default().runtime,
            forges: Vec::new(),
            records: Vec::new(),
            alerts: Vec::new(),
            image_notice: None,
            disk_pressure_notice: None,
            // The engine fills it in.
            healing: HealingStatus {
                enabled: settings.healing.enabled,
                automatic: false,
                advisor: None,
                events: Vec::new(),
            },
            updated_at: now,
        };
        Self {
            state: Mutex::new(State {
                status,
                pins: Pins::default(),
                tokens: BTreeMap::new(),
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

    /// Whether a start that no forge answered is going to be tried again.
    pub(crate) fn is_waiting(&self) -> bool {
        lock(&self.state).status.start_retry_at.is_some()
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
        let message = message.map(|message| self.redacted(&message));
        lock(&self.state).alert(source, message);
        self.touch();
    }

    /// Shows what keeps `account` from its forge; with `None`, nothing does any more. The accounts whose token cannot be
    /// used share an alert, which stays until each of them has one.
    pub(crate) fn show_account(&self, account: &str, obstacle: Option<Obstacle<'_>>) {
        let (token, forge) = match obstacle {
            Some(Obstacle::Token(problem)) => (Some(problem), None),
            Some(Obstacle::Forge(problem)) => (None, Some(problem)),
            None => (None, None),
        };
        let mut state = lock(&self.state);
        state.tokens.remove(account);
        state
            .tokens
            .extend(token.map(|problem| (account.to_owned(), problem.to_owned())));
        let problems: Vec<_> = state.tokens.values().map(String::as_str).collect();
        let all = (!problems.is_empty()).then(|| self.redacted(&problems.join("; ")));
        state.alert(CREDENTIALS, all);
        state.alert(
            &format!("account:{account}"),
            forge.map(|problem| self.redacted(problem)),
        );
        drop(state);
        self.touch();
    }

    fn redacted(&self, text: &str) -> RedactedText {
        RedactedText::new(text, &*self.redactor)
    }

    /// Shows `jobs`, which wait, with the pinned ones first. When they are all there are (`is_complete`), the pins of
    /// others are forgotten. `change` changes the rest of the status with it. Returns the pinned ones.
    pub(crate) fn show_queue(
        &self,
        jobs: Vec<QueuedJob>,
        is_complete: bool,
        change: impl FnOnce(&mut FleetStatus),
    ) -> Vec<QueuedJob> {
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

    /// The pinned jobs, as the last look at the queue left them.
    pub(crate) fn pins(&self) -> Pins {
        lock(&self.state).pins.clone()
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
