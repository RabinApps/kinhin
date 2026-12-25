//! What a client asks the engine to do with one instance, account or job. `FleetEngine+Control.swift`.

use std::time::Duration;

use kinhin_domain::{ForgeId, PipelineDetail, PipelineLog, Secret};

use super::Engine;
use crate::error::ActionError;
use crate::eta::EtaStatus;
use crate::healing::HealingStatus;
use crate::lock::lock;
use crate::status::QueuedJob;

impl Engine {
    /// Removes one instance, busy or not, and its runners. Returns when that has ended; what fails is in the instance's
    /// record and is tried again by the next pass. Returns at once when the instance is being removed already.
    ///
    /// The next pass starts another one if a job still waits. [`pause`](Self::pause) first to prevent that.
    ///
    /// # Errors
    /// [`ActionError::UnknownVm`] when no instance has this name.
    pub async fn delete_vm(&self, id: &str) -> Result<(), ActionError> {
        let fleet = &self.fleet;
        // Runners and containers are removed by this name, so it must not be just any.
        let known = fleet.parts.naming.instance_id(id).ok();
        let known = known.filter(|id| fleet.store.get(id.as_str()).is_some());
        let id = known.ok_or_else(|| ActionError::UnknownVm(id.to_owned()))?;
        // Not during a start, which reads the records anew, nor during an end, which waits for the teardowns there are.
        let control = self.control.lock().await;
        if fleet.store.get(id.as_str()).is_none() {
            return Ok(());
        }
        fleet.info("engine", &format!("manual delete of {id}"));
        lock(&fleet.ordered).insert(id.clone());
        let teardown = fleet.schedule_teardown(&id, "manual delete");
        drop(control);
        if let Some(ended) = teardown {
            ended.cancelled().await;
        }
        Ok(())
    }

    /// Starts no new instance for `lease`, because a restart is waited for. Call it again within that time to go on. Jobs
    /// that run go on. [`undrain`](Self::undrain) and [`resume`](Self::resume) end it.
    pub fn drain(&self, lease: Duration) {
        if self.fleet.hold.take(lease, self.fleet.now.clock()) {
            self.fleet
                .info("engine", "draining (no new VMs while a restart is due)");
            self.fleet.offer_room();
        }
        self.fleet.board.touch();
    }

    /// Ends what [`drain`](Self::drain) began, and looks at the queue at once.
    pub fn undrain(&self) {
        if self.fleet.hold.lift(self.fleet.now.clock()) {
            self.fleet.info("engine", "drain lifted");
        }
        self.fleet.board.touch();
        self.poll_now();
    }

    /// Attaches `account` again with a new token, for the instances that run too. The caller stores the token. An account
    /// that is not configured is ignored.
    ///
    /// # Errors
    /// [`ActionError::NotAttached`] when the forge does not accept the token or does not answer. The account then goes on
    /// with what it had, and the status has an alert.
    pub async fn replace_token(&self, account: &str, token: Secret<String>) -> Result<(), ActionError> {
        let _control = self.control.lock().await;
        let Some(settings) = self.fleet.parts.settings.account(account) else {
            let text = format!("token replaced for unknown account '{account}' — ignoring");
            self.fleet.warn("engine", &text);
            return Ok(());
        };
        self.fleet.attach_again(settings.clone(), token).await?;
        if self.fleet.board.is_waiting() {
            self.poll_now();
        }
        Ok(())
    }

    /// Makes the next instance one for the waiting job `id`, after those of the jobs pinned before. `id` may be the start
    /// of the job's id when that is clear. The forge still decides which job a runner takes.
    ///
    /// # Errors
    /// [`ActionError::UnknownQueuedJob`] when `id` names no job, or several.
    pub fn pin_job(&self, id: &str) -> Result<(), ActionError> {
        self.pin(id, None)
    }

    /// Like [`pin_job`](Self::pin_job), at the place `index` among the pinned jobs, from 0. One outside the list is moved
    /// to its nearer end. A job that is pinned already moves there.
    ///
    /// # Errors
    /// Those of [`pin_job`](Self::pin_job).
    pub fn pin_job_at(&self, id: &str, index: i64) -> Result<(), ActionError> {
        self.pin(id, Some(usize::try_from(index.max(0)).unwrap_or(usize::MAX)))
    }

    fn pin(&self, id: &str, index: Option<usize>) -> Result<(), ActionError> {
        let pinned = self.fleet.board.pin(id, index);
        let QueuedJob { id, name, pool, .. } = pinned.ok_or_else(|| ActionError::UnknownQueuedJob(id.to_owned()))?;
        let text = format!("pinned queued job {id} ({name}) to run next on {}", pool.as_str());
        self.fleet.info("engine", &text);
        self.poll_now();
        Ok(())
    }

    /// Clears the pin of a job. One that is not pinned, or does not wait any more, is no error.
    ///
    /// # Errors
    /// [`ActionError::UnknownQueuedJob`] when `id` is empty or the start of several pinned ids.
    pub fn unpin_job(&self, id: &str) -> Result<(), ActionError> {
        if !self.fleet.board.unpin(id) {
            return Err(ActionError::UnknownQueuedJob(id.to_owned()));
        }
        self.poll_now();
        Ok(())
    }

    /// Everything healing remembers. [`status`](Self::status) has the open events and the newest others only.
    #[must_use]
    pub fn healing(&self) -> HealingStatus {
        self.fleet.healing_status(true)
    }

    /// Begins the repair that waits for approval as the event `id`. Returns at once: it may take minutes, and
    /// [`healing`](Self::healing) shows how it ends.
    ///
    /// # Errors
    /// [`ActionError::HealingStopped`] while the engine does not run, [`ActionError::UnknownHealingEvent`], and
    /// [`ActionError::HealingEventClosed`] when the event does not wait for approval.
    pub async fn approve_healing(&self, id: &str) -> Result<(), ActionError> {
        // Neither during a start nor during an end, which waits for the tasks there are.
        let _control = self.control.lock().await;
        if !self.fleet.board.is_running() {
            return Err(ActionError::HealingStopped);
        }
        self.fleet.approve_healing(id)
    }

    /// Closes the event `id`. Its problem is left alone until it has gone away.
    ///
    /// # Errors
    /// [`ActionError::UnknownHealingEvent`], and [`ActionError::HealingEventClosed`] when the event does not wait for the
    /// user.
    pub async fn dismiss_healing(&self, id: &str) -> Result<(), ActionError> {
        let _control = self.control.lock().await;
        self.fleet.dismiss_healing(id)
    }

    /// When the queue will be clear, from how long finished jobs took. Without `eta: {enabled: true}` it says only that.
    pub async fn eta_status(&self) -> EtaStatus {
        self.fleet.eta_status().await
    }

    /// Whether finished jobs are recorded.
    #[must_use]
    pub fn records_jobs(&self) -> bool {
        self.fleet.parts.settings.eta.enabled
    }

    /// Forgets how long finished jobs took. Does nothing while `eta:` is off.
    ///
    /// # Errors
    /// [`ActionError::Eta`] when the file could not be changed.
    pub async fn eta_clear(&self) -> Result<(), ActionError> {
        Ok(self.fleet.eta_clear().await?)
    }

    /// Adds the jobs to the history that are missing there: those this engine recorded since it was made, and those the
    /// forges list. Returns `false`, and changes nothing, when there is no job at all or `eta:` is off.
    ///
    /// # Errors
    /// [`ActionError::Eta`] when the file could not be changed. A forge that does not answer is left out.
    pub async fn eta_rebuild(&self) -> Result<bool, ActionError> {
        Ok(self.fleet.eta_rebuild().await?)
    }

    /// Cancels the waiting jobs of a forge and queues them again. As in Swift this is for the account that is named like
    /// the forge.
    ///
    /// # Errors
    /// [`ActionError::NoQueueActions`] when that forge cannot do it, as Gitea and Forgejo; [`ActionError::Forge`] when it
    /// fails.
    pub async fn requeue_queued_jobs(&self, forge: ForgeId) -> Result<(), ActionError> {
        let attached = self.fleet.forge(forge.as_str());
        let actions = attached.as_deref().and_then(|forge| forge.queue_actions());
        let actions = actions.ok_or(ActionError::NoQueueActions(forge))?;
        Ok(actions.requeue_queued_jobs().await?)
    }

    /// Drops the waiting jobs of a forge as skipped, for the same account.
    ///
    /// # Errors
    /// Those of [`requeue_queued_jobs`](Self::requeue_queued_jobs).
    pub async fn skip_queued_jobs(&self, forge: ForgeId) -> Result<(), ActionError> {
        let attached = self.fleet.forge(forge.as_str());
        let actions = attached.as_deref().and_then(|forge| forge.queue_actions());
        let actions = actions.ok_or(ActionError::NoQueueActions(forge))?;
        Ok(actions.skip_queued_jobs().await?)
    }

    /// The pipeline the instance `id` works on; `None` when it has no job or its forge cannot tell. The answer may be two
    /// seconds old.
    ///
    /// # Errors
    /// [`ActionError::UnknownVm`] when no instance has this name; [`ActionError::Forge`] when the forge fails.
    pub async fn pipeline_detail(&self, id: &str) -> Result<Option<PipelineDetail>, ActionError> {
        self.fleet.pipeline_detail(id).await
    }

    /// The output so far of a job of the instance's pipeline, or of one of its steps; `None` when there is none. `job` is
    /// its id in [`pipeline_detail`](Self::pipeline_detail), `step` the place of the step there, from 0.
    ///
    /// # Errors
    /// Those of [`pipeline_detail`](Self::pipeline_detail), and [`ActionError::UnknownPipelineJob`] when the pipeline has
    /// no such job or step.
    pub async fn pipeline_log(
        &self,
        id: &str,
        job: &str,
        step: Option<&str>,
    ) -> Result<Option<PipelineLog>, ActionError> {
        self.fleet.pipeline_log(id, job, step).await
    }
}
