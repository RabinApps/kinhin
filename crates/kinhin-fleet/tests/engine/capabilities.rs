//! What only some forges can do: Buildkite names the job of a runner, Azure DevOps lets a runner hold its job until it is
//! closed, and only the log in a Bitbucket instance says whether its runner has worked.

use std::collections::VecDeque;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Mutex, MutexGuard, PoisonError};

use async_trait::async_trait;
use kinhin_domain::{
    ForgeError, GuestJobs, GuestJobsForge, HeldJobState, HeldJobsForge, JobAcquisition, JobAcquisitionForge,
    JobCorrelation, Secret,
};
use kinhin_testkit::control::FakeError;
use tokio::sync::Notify;

/// The script that lets a held job run.
pub const RELEASE: &str = "release the held job";
/// The script that reads the log of runners.
pub const READ: &str = "read the log of";
/// How [`RELEASE`] ends when the runner holds no job.
pub const NOT_HELD: i32 = 75;

/// Each is off until a scenario turns it on.
#[derive(Default)]
pub struct Capabilities {
    pub acquire_jobs: AtomicBool,
    pub hold_jobs: AtomicBool,
    pub read_guests: AtomicBool,
    pub refuse_removal: AtomicBool,
    /// Asking for a job and closing a runner fail.
    pub are_down: AtomicBool,
    /// The next question for a job, or the next runner to close, waits.
    pub is_held: AtomicBool,
    pub reached: Notify,
    pub release: Notify,
    state: Mutex<State>,
}

#[derive(Default)]
struct State {
    offers: VecDeque<String>,
    asked: Vec<(String, Vec<String>)>,
    closing: Option<HeldJobState>,
    closed: Vec<String>,
    log: Option<GuestJobs>,
}

impl Capabilities {
    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// A job that a runner can be made for.
    pub fn offer(&self, id: &str) {
        self.state().offers.push_back(id.to_owned());
    }

    /// Who asked for a job, each with its labels.
    pub fn asked(&self) -> Vec<(String, Vec<String>)> {
        self.state().asked.clone()
    }

    /// What the forge says once it was told to close a runner.
    pub fn close_as(&self, state: HeldJobState) {
        self.state().closing = Some(state);
    }

    /// The runners the forge was told to close.
    pub fn closed(&self) -> Vec<String> {
        self.state().closed.clone()
    }

    /// What the log in each instance says; `None` for no log.
    pub fn log(&self, log: Option<GuestJobs>) {
        self.state().log = log;
    }

    async fn pass(&self) -> Result<(), ForgeError> {
        if self.is_held.swap(false, Ordering::SeqCst) {
            self.reached.notify_one();
            self.release.notified().await;
        }
        if self.are_down.load(Ordering::SeqCst) {
            return Err(FakeError::new("down").into());
        }
        Ok(())
    }
}

#[async_trait]
impl JobAcquisitionForge for Capabilities {
    async fn acquire_job(
        &self,
        runner_name: &str,
        labels: Option<&[String]>,
    ) -> Result<Option<JobAcquisition>, ForgeError> {
        let labels = labels.unwrap_or_default().to_vec();
        self.state().asked.push((runner_name.to_owned(), labels));
        self.pass().await?;
        let job = self.state().offers.pop_front();
        Ok(job.map(|job_id| JobAcquisition {
            token: Secret::new(format!("token-for-{job_id}")),
            job_id,
        }))
    }

    async fn job_correlation(&self, _job_id: &str) -> Result<Option<JobCorrelation>, ForgeError> {
        Ok(None)
    }
}

#[async_trait]
impl HeldJobsForge for Capabilities {
    async fn close_runner_holding_job(&self, runner_name: &str) -> Result<HeldJobState, ForgeError> {
        self.state().closed.push(runner_name.to_owned());
        self.pass().await?;
        Ok(self.state().closing.unwrap_or(HeldJobState::Open))
    }

    fn release_held_job_script(&self) -> String {
        RELEASE.to_owned()
    }

    fn not_held_exit(&self) -> i32 {
        NOT_HELD
    }
}

impl GuestJobsForge for Capabilities {
    fn guest_jobs_script(&self, runners: &[String]) -> String {
        format!("{READ} {}", runners.join(" "))
    }

    fn guest_jobs_from_output(&self, _output: &str) -> Option<GuestJobs> {
        self.state().log.clone()
    }

    fn guest_jobs_from_log(&self, _log: &[u8], _time_zone: &str) -> Option<GuestJobs> {
        None
    }
}
