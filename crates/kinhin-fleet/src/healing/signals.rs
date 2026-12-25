//! What is wrong with the fleet now. The signals of `FleetEngine+Healing.swift` and `FleetEngine+IdleReclaim.swift`.
//!
//! The pressure on CPU and memory is not among them: this engine does not measure it.

use std::collections::{BTreeMap, BTreeSet};
use std::time::Duration;

use kinhin_config::IdleReclaim;
use kinhin_domain::{RuntimeHealth, RuntimeId, VmPhase, VmRecord, counted};
use kinhin_plan::cadence::IDLE_INTERVAL;
use kinhin_plan::healing::{Evidence, IdleClock, Signal, SignalKind, is_auth_failure};
use tokio::time::Instant;

use crate::fleet::Fleet;
use crate::lock::lock;
use crate::status::Alert;

/// What was found out by asking, and when. Asking again costs processes, so it counts for a while.
#[derive(Default)]
pub(super) struct Probes {
    setup: Option<(Instant, Vec<Signal>)>,
    health: BTreeMap<RuntimeId, (Instant, Option<Evidence>)>,
    pub(super) idle: IdleClock,
}

impl Probes {
    /// Nothing counts any more.
    pub(super) fn forget(&mut self) {
        self.setup = None;
        self.health.clear();
    }
}

impl Fleet {
    /// Every problem there is now, each once.
    pub(super) async fn signals(&self) -> Vec<Signal> {
        let alerts = self.board.read().alerts;
        let mut signals: Vec<_> = alerts.iter().filter_map(of_alert).collect();
        signals.extend(self.store.all().iter().filter_map(stuck));
        let failing = self.failing_starts().await;
        let is_failing = !failing.is_empty();
        signals.extend(failing);
        signals.extend(self.idle_too_long());
        signals.extend(self.stale_images());
        signals.extend(self.setup_problems(is_failing).await);
        let mut seen = BTreeSet::new();
        signals.retain(|signal| seen.insert(signal.key()));
        for signal in &mut signals {
            signal.detail = self.redacted(&signal.detail).to_string();
        }
        signals
    }

    /// The runtimes where runners keep failing to start, with what each says about itself.
    async fn failing_starts(&self) -> Vec<Signal> {
        let failing: Vec<_> = lock(&self.backoff)
            .failing()
            .map(|(runtime, count, reason)| (runtime, count, reason.clone()))
            .collect();
        let mut signals = Vec::new();
        for (runtime, count, reason) in failing {
            let name = runtime.as_str();
            let detail = format!("{name} runners failed to start {count} times: {reason}");
            let mut signal = Signal::new(SignalKind::SpawnFailures, detail).about(name);
            signal.evidence = self.health(runtime).await;
            signals.push(signal);
        }
        signals
    }

    async fn health(&self, id: RuntimeId) -> Option<Evidence> {
        let last = lock(&self.healer.probes).health.get(&id).copied();
        if let Some((_, evidence)) = last.filter(|(asked, _)| self.still_counts(*asked)) {
            return evidence;
        }
        let repairs = self.healer.repairs();
        let evidence = match self.runtime(id).health().await {
            // One that is only slow says nothing about its install, so it must not lead to a new one.
            RuntimeHealth::Ready | RuntimeHealth::TimedOut(_) => None,
            RuntimeHealth::Missing { .. } => Some(Evidence::RuntimeMissing),
            RuntimeHealth::Broken(_) => Some(Evidence::RuntimeBroken),
        };
        let answer = (Instant::now(), evidence);
        self.note_probe(repairs, |probes| {
            probes.health.insert(id, answer);
        });
        evidence
    }

    /// What the setup lacks. It is checked once, and again only while something is missing or runners fail to start.
    async fn setup_problems(&self, is_failing: bool) -> Vec<Signal> {
        let last = lock(&self.healer.probes).setup.clone();
        if let Some((asked, problems)) = last {
            let is_settled = problems.is_empty() && !is_failing;
            if is_settled || self.still_counts(asked) {
                return problems;
            }
        }
        let repairs = self.healer.repairs();
        let problems = self.parts.healing.repairs.setup_problems().await;
        let answer = Some((Instant::now(), problems.clone()));
        self.note_probe(repairs, |probes| probes.setup = answer);
        problems
    }

    /// Keeps an answer that was asked for after `repairs` repairs, unless another one has ended since. It would count long
    /// enough for the repair to seem useless.
    fn note_probe(&self, repairs: usize, note: impl FnOnce(&mut Probes)) {
        let mut probes = lock(&self.healer.probes);
        if self.healer.repairs() == repairs {
            note(&mut probes);
        }
    }

    fn still_counts(&self, asked: Instant) -> bool {
        asked.elapsed() < self.parts.timings.healing.probe
    }

    /// The fleet has had nothing to do for the grace period and has instances to spare. When it has none left, the period
    /// starts again, so that the next ones are not removed at once.
    fn idle_too_long(&self) -> Option<Signal> {
        let healing = self.healing();
        let is_idle = healing.idle_reclaim != IdleReclaim::Off && self.is_idle(false);
        let now = self.now.get();
        let idle_for = lock(&self.healer.probes).idle.look(is_idle, now);
        let grace = u32::try_from(healing.idle_grace).unwrap_or(u32::MAX);
        idle_for.filter(|seconds| *seconds >= f64::from(grace))?;
        if self.reclaimable().is_empty() {
            lock(&self.healer.probes).idle = IdleClock::default();
            return None;
        }
        let minutes = counted(grace / 60, "minute", "minutes");
        let detail = format!("the fleet has been idle for {minutes}; idle instances can be reclaimed");
        self.is_idle(true).then(|| Signal::new(SignalKind::FleetIdle, detail))
    }

    /// Whether no job waits, none runs, and no instance is on its way. What cannot be known counts as work: an account
    /// without a forge, a queue that could not be read, or one that was read too long ago.
    ///
    /// `counts_teardowns` says whether a teardown counts as work too. One that failed never does: it may fail for ever.
    pub(super) fn is_idle(&self, counts_teardowns: bool) -> bool {
        let status = self.board.read();
        let knows_queue = !status.alerts.iter().any(|alert| alert.source.starts_with("queue:"));
        // Three looks, at the pace of a fleet that is idle.
        let limit = self.parts.settings.poll_interval.max(IDLE_INTERVAL).saturating_mul(3);
        let limit = Duration::from_secs(limit.into()).as_secs_f64();
        let now = self.now.get();
        let polled = status.queue_polled_at;
        let is_fresh = polled.is_some_and(|polled| now.seconds_since(polled) < limit);
        let is_working = |record: &VmRecord| match record.phase {
            VmPhase::Deleting => counts_teardowns && record.error.is_none(),
            VmPhase::Busy | VmPhase::Cloning | VmPhase::Booting | VmPhase::Registering => true,
            _ => record.job.is_some() || record.running_jobs.iter().flatten().next().is_some(),
        };
        self.detached().is_empty()
            && knows_queue
            && is_fresh
            && status.queued_jobs.is_empty()
            && !self.store.all().iter().any(is_working)
    }
}

/// The problem an alert is about. The others are about what the engine or the user sees to already.
fn of_alert(alert: &Alert) -> Option<Signal> {
    let message = alert.message.as_str();
    let new = |kind| Signal::new(kind, message);
    match alert.source.split_once(':') {
        None if alert.source == "disk" => Some(new(SignalKind::DiskPressure)),
        None if alert.source == "credentials" => Some(new(SignalKind::Credentials)),
        None if alert.source == "reconcile" => Some(new(SignalKind::ReconcileFailing)),
        Some(("account", account)) => {
            let mut signal = new(SignalKind::AccountDetached).about(account);
            signal.evidence = is_auth_failure(message).then_some(Evidence::AuthRejected);
            Some(signal)
        }
        Some(("queue", account)) => Some(new(SignalKind::QueueUnreadable).about(account)),
        _ => None,
    }
}

/// An instance that could not be removed.
fn stuck(record: &VmRecord) -> Option<Signal> {
    let error = record.error.as_ref().filter(|_| record.phase == VmPhase::Deleting)?;
    let detail = format!("instance {} could not be removed: {error}", record.id);
    Some(Signal::new(SignalKind::TeardownStuck, detail).about(&record.id))
}
