//! `job_start`: long work on this machine.

use std::sync::Arc;

use kinhin_schema::rpc::JobStartReply;

use super::Service;
use crate::{Answer, MachineJob, Refusal};

impl Service {
    /// Starts `job` unless something is in the way, which the client is told now and not later.
    pub(super) async fn start_job(&self, job: MachineJob) -> Result<Answer, Refusal> {
        if self.tasks.scheduler.is_draining() {
            return Err(Refusal::new("the daemon is about to restart, so it starts nothing new"));
        }
        let work = self.workshop.prepare(job, &self.daemon).await?;
        let (subject, output) = (work.subject.clone(), Arc::clone(&work.output));
        let id = self.jobs.start(subject, output, |cancel| work.carry_out(cancel))?;
        Answer::with(&JobStartReply { id })
    }
}
