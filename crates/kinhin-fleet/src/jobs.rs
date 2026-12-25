//! Which jobs each instance runs: when one starts, which one it is, and what became of it. `JobTrace.swift`, and
//! `noteJobPickedUp` and its neighbours in `FleetEngine+Telemetry.swift`.
//!
//! Swift follows only the first job of an instance, and only one whose instance is removed because its work is done. An
//! instance that serves many jobs, as a shared one with `min_idle`, then counts as one job or none. Here each is followed.

mod followed;
mod outcome;

use std::collections::{BTreeMap, BTreeSet};
use std::sync::{Arc, Mutex};

use kinhin_domain::{ForgeJob, InstanceId, JobOutcome, Timestamp};

use self::followed::{Followed, Moment};
use self::outcome::End;
use crate::fleet::Fleet;
use crate::lock::lock;

/// The instances that have or had a job. The lock is a leaf, held to read or change one of them.
#[derive(Default)]
pub(crate) struct Jobs(Mutex<BTreeMap<InstanceId, Followed>>);

impl Jobs {
    fn change<T>(&self, id: &InstanceId, change: impl FnOnce(&mut Followed) -> T) -> T {
        change(lock(&self.0).entry(id.clone()).or_default())
    }

    /// The same for an instance that is still followed.
    fn change_known<T>(&self, id: &InstanceId, change: impl FnOnce(&mut Followed) -> T) -> Option<T> {
        lock(&self.0).get_mut(id).map(change)
    }
}

impl Fleet {
    /// Whether anyone wants to know what becomes of the jobs. When they start is always known: the status shows it.
    fn wants_outcomes(&self) -> bool {
        self.records_jobs() || self.telemetry().is_on()
    }

    fn seen_now(&self) -> Moment {
        Moment {
            elapsed: self.now.clock().elapsed(),
            date: self.now.get(),
        }
    }

    /// This engine just made `id`: every job of it is one that starts from now on.
    pub(crate) fn follow_new(&self, id: &InstanceId) {
        self.jobs.change(id, Followed::watch);
    }

    /// The runner of `id` just took a job.
    pub(crate) fn job_began(&self, id: &InstanceId) {
        let now = self.seen_now();
        let (is_unnamed, taken) = self.jobs.change(id, |followed| (followed.begin(now), followed.taken()));
        self.count_pickups(id, taken);
        // Only a look at the running jobs tells which one it is, and a short job can be over before the next.
        if is_unnamed && self.wants_outcomes() {
            self.wake.notify_one();
        }
    }

    /// The forge of `id` says that `running` are all the jobs its runners have. Returns for each since when this engine
    /// has seen it run; `None` for one that ran before.
    pub(crate) fn jobs_run(self: &Arc<Self>, id: &InstanceId, running: &[&ForgeJob]) -> Vec<Option<Timestamp>> {
        let now = self.seen_now();
        let running: Vec<_> = running.iter().map(|job| job.correlation.as_ref()).collect();
        let (seen, taken, waited) = self.jobs.change(id, |followed| {
            (followed.name(&running, now), followed.taken(), followed.waited())
        });
        self.count_pickups(id, taken);
        let record = self.store.get(id.as_str());
        // An instance that is just being removed has no record any more.
        let waits = record
            .iter()
            .flat_map(|record| waited.iter().map(move |job| (record, job)));
        waits.for_each(|(record, job)| self.record_wait(record, job));
        if let Some((trace, job)) = self.trace(id.as_str()).zip(running.iter().flatten().next()) {
            trace.name_job(job);
        }
        if !self.tells_outcomes(id) {
            let gone = self.jobs.change(id, |followed| followed.without(&running));
            self.finish(id, gone, End::Seen);
        }
        seen
    }

    /// The runners of `id` have no job any more, and wait for the next one.
    pub(crate) fn jobs_ended(self: &Arc<Self>, id: &InstanceId) {
        if !self.tells_outcomes(id) {
            let ended = self.jobs.change(id, Followed::idle);
            self.finish(id, ended, End::Seen);
        }
    }

    /// Whether only the instance itself knows how its job went. It says so before it is removed.
    fn tells_outcomes(&self, id: &InstanceId) -> bool {
        let account = self.store.get(id.as_str()).and_then(|record| record.platform);
        let forge = account.and_then(|account| self.forge(&account));
        forge.is_some_and(|forge| forge.guest_jobs().is_some())
    }

    /// The instance `id` says how its last job went.
    pub(crate) fn job_told(&self, id: &InstanceId, outcome: JobOutcome) {
        self.jobs.change(id, |followed| followed.told = Some(outcome));
    }

    /// The instance `id` is about to be removed, after its work or, unless `is_done`, for another reason. A teardown that
    /// is tried again changes nothing.
    pub(crate) fn jobs_over(self: &Arc<Self>, id: &InstanceId, is_done: bool) {
        let (left, taken) = self
            .jobs
            .change(id, |followed| (followed.leave(is_done), followed.taken()));
        self.count_pickups(id, taken);
        self.finish(id, left, if is_done { End::Done } else { End::Cut });
    }

    /// Forgets the instances that are not in `ids`.
    pub(crate) fn follow_only(&self, ids: &BTreeSet<&str>) {
        lock(&self.jobs.0).retain(|id, _| ids.contains(id.as_str()));
    }
}
