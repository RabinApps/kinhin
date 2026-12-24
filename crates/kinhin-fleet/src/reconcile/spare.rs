//! Trying failed teardowns again without ending a job.

use std::collections::BTreeMap;
use std::sync::Arc;

use kinhin_domain::{InstanceId, InstanceState, VmPhase, VmRecord};
use tokio::time::Instant;

use crate::fleet::Fleet;
use crate::lock::lock;

impl Fleet {
    /// Tries again the teardowns that failed, such as while Docker was away.
    ///
    /// The runner of such an instance can come back with Docker and take the next job, when the forge does not let anyone
    /// remove it (Forgejo before 15 lists none) or was away too. So an instance that may run a job is left alone until it
    /// is idle, at most as long as a job may take. One that a client wants removed is removed all the same, as is every one
    /// when the fleet stops. Swift removes it with the job.
    pub(super) async fn retry_teardowns(self: &Arc<Self>) {
        let before = lock(&self.spared).clone();
        let mut spared = BTreeMap::new();
        for (id, record) in self.records() {
            if record.phase != VmPhase::Deleting || lock(&self.teardowns).contains(&id) {
                continue;
            }
            let since = before.get(&id).copied();
            let is_overdue = since.is_some_and(|since| since.elapsed() >= self.parts.timings.longest_job());
            let is_ordered = lock(&self.ordered).contains(&id);
            if is_ordered || is_overdue || !self.may_work(&id, &record).await {
                self.schedule_teardown(&id, "retrying failed teardown");
                continue;
            }
            if since.is_none() {
                self.info(id.as_str(), "not deleted yet: a job may have started in it");
            }
            spared.insert(id, since.unwrap_or_else(Instant::now));
        }
        // Only the pass uses it, so nothing was added meanwhile.
        *lock(&self.spared) = spared;
    }

    /// Whether `record`'s instance runs and nobody can rule out that it has a job.
    async fn may_work(&self, id: &InstanceId, record: &VmRecord) -> bool {
        // A runtime that does not answer rules out nothing.
        let state = self.runtime_of(record).state(id).await;
        if matches!(state, Ok(InstanceState::Stopped | InstanceState::Gone)) {
            return false;
        }
        let account = record.platform.as_deref().unwrap_or_default();
        if self.parts.settings.account(account).is_none() {
            return false;
        }
        let Some(forge) = self.forge(account) else {
            return true;
        };
        let runners = self.observe(&*forge, record, true).await;
        runners.map_or(true, |runners| runners.iter().any(|runner| runner.busy))
    }
}
