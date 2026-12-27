//! The loop that keeps the instances in step with the queues. `FleetReconcile.swift`.

mod attribution;
mod demand;
mod general;
mod guest;
mod queue;
mod replacement;
mod scale;
mod spare;
mod unbuilt;
mod waiting;

use std::sync::Arc;
use std::time::Duration;

use kinhin_domain::VmPhase;
use kinhin_plan::cadence::{Activity, PollCadence, tightest};
use tokio::time::sleep;
use tokio_util::sync::CancellationToken;

use crate::fleet::{Fleet, supervised};
use crate::isolation::runtime_of;
use crate::lock::lock;
use crate::warm::is_pooled;

pub(crate) use attribution::forget_jobs;
pub(crate) use replacement::Replacement;
pub(crate) use unbuilt::Unbuilt;

impl Fleet {
    /// Runs one pass after another until `run` is cancelled. A pass that began is finished.
    pub(crate) async fn reconcile(self: &Arc<Self>, run: &CancellationToken) {
        let mut cadence = PollCadence::default();
        while !run.is_cancelled() {
            let (fleet, token) = (Arc::clone(self), run.clone());
            let began = self.now.clock().elapsed();
            let pass = supervised(&self.tasks, async move { fleet.pass(&token).await }).await;
            let seconds = self.now.clock().elapsed().saturating_sub(began).as_secs_f64();
            self.count_pass(seconds, pass.is_ok());
            self.show_gauges();
            self.measure();
            let is_idle = pass.as_ref().is_ok_and(|is_idle| *is_idle);
            let problem = pass.err().map(|panic| format!("reconcile failed: {panic}"));
            if let Some(problem) = &problem {
                self.error("engine", problem);
            }
            self.board.alert("reconcile", problem);
            let wait = self.next_wait(&mut cadence, is_idle);
            tokio::select! {
                () = run.cancelled() => {}
                () = self.wake.notified() => {}
                () = sleep(wait) => {}
            }
        }
    }

    /// Looks at everything once. Returns whether nothing waits and nothing runs.
    async fn pass(self: &Arc<Self>, run: &CancellationToken) -> bool {
        self.retry_accounts();
        self.look_at_guests().await;
        self.settle().await;
        self.retire_unfit().await;
        self.retire_warm().await;
        self.record_slots().await;
        self.clean_up().await;
        self.offer_room();
        // Before the queue is asked for, so that no job is sent to an image that goes.
        self.prune_project_images(run).await;
        // A job that may run anywhere goes where an image is.
        self.find_unbuilt_pools().await;
        let is_paused = self.board.is_paused();
        let demand = self.poll_demand(is_paused, run).await;
        // Asking for the queue may have shown what a server can do now.
        self.show_refusals();
        if !is_paused {
            self.show_waiting(&demand);
        }
        let plan = self.plan(&demand);
        // Paused or not.
        self.yield_to_task().await;
        // Asked again: a pause or a stop may have come while the forges were asked.
        if !is_paused && !self.starts_nothing(run) {
            self.scale_up(&plan, demand.depth, run).await;
            self.scale_down(&plan, &demand).await;
        } else {
            self.keep_places(0).await;
        }
        self.sweep().await;
        !is_paused && demand.depth == 0 && plan.active == 0
    }

    /// Whether no instance may be started now, by a pause, a drain or the end of `run`.
    fn starts_nothing(&self, run: &CancellationToken) -> bool {
        self.board.is_paused() || self.is_held_back() || run.is_cancelled()
    }

    /// Removes what is built with less isolation than its jobs need now, and the VMs of an image that is not configured any
    /// more. A busy one ends its job first.
    async fn retire_unfit(self: &Arc<Self>) {
        let (refusals, systems) = (self.refusals(), self.systems());
        for (id, record) in self.records() {
            let is_held = lock(&self.held).contains_key(&id);
            let is_open = record.phase.is_active() && record.phase != VmPhase::Busy && !is_pooled(&record);
            let misfit = self.parts.settings.misfit(&record, &refusals, &systems);
            let Some(reason) = misfit.filter(|_| is_open && !is_held) else {
                continue;
            };
            if record.phase != VmPhase::Ready || self.may_remove(&id, &record).await {
                self.schedule_teardown(&id, reason);
            }
        }
    }

    /// Removes the instances that failed, and tries again the teardowns that did.
    async fn clean_up(self: &Arc<Self>) {
        self.retry_teardowns().await;
        for (id, record) in self.records() {
            if record.phase == VmPhase::Failed {
                let runtime = runtime_of(&record);
                let problem = record
                    .error
                    .map_or_else(|| "unknown".to_owned(), |error| error.to_string());
                // Counted once: from here on it is `deleting`.
                self.schedule_teardown(&id, format!("failed: {problem}"));
                self.start_failed(runtime, &problem);
            }
        }
    }

    fn next_wait(&self, cadence: &mut PollCadence, is_idle: bool) -> Duration {
        let activity = if self.board.is_paused() {
            Activity::Paused
        } else if is_idle {
            Activity::Idle
        } else {
            Activity::Active
        };
        let budget = tightest(self.forges().values().filter_map(|forge| forge.rate_limit()));
        let wait = cadence.next(self.parts.settings.poll_interval, activity, budget, self.now.get());
        self.board.change(|status| {
            status.current_poll_interval = Some(wait.seconds);
            status.slowdown = wait.slowdown;
        });
        Duration::from_secs(wait.seconds.into())
    }
}
