//! What only some forges can do. [`Forge`](crate::Forge) has an accessor for each trait.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Arc;

use async_trait::async_trait;

use crate::{ForgeError, JobCorrelation, JobOutcome, ResourceUsage, RuntimeId, Secret, Timestamp};

/// Runners register with a generated config instead of a registration token (GitHub scale sets).
#[async_trait]
pub trait JitForge: Send + Sync {
    /// The config for one runner; `None` when the forge returns none.
    async fn jit_runner_config(&self, name: &str, labels: &[String]) -> Result<Option<Secret<String>>, ForgeError>;

    /// One config per named runner. Runners the forge returns no config for are left out.
    async fn jit_configs(
        &self,
        names: &[String],
        labels: &[String],
    ) -> Result<BTreeMap<String, Secret<String>>, ForgeError> {
        let mut configs = BTreeMap::new();
        for name in names {
            if let Some(config) = self.jit_runner_config(name, labels).await? {
                configs.insert(name.clone(), config);
            }
        }
        Ok(configs)
    }
}

/// The runner API separates queued from running work, so queued jobs can be pushed back or dropped.
#[async_trait]
pub trait QueueActionsForge: Send + Sync {
    /// Cancels the queued jobs matching the fleet's labels and queues them again.
    async fn requeue_queued_jobs(&self) -> Result<(), ForgeError>;

    /// Drops the queued jobs matching the fleet's labels as skipped.
    async fn skip_queued_jobs(&self) -> Result<(), ForgeError>;
}

/// A long-lived connection a forge receives demand over. The engine starts it with the fleet, stops it with the fleet, and
/// stops a replaced forge's listeners.
#[async_trait]
pub trait ForgeListener: Send + Sync {
    /// Opens the connection.
    async fn start(&self);

    /// Closes it.
    async fn stop(&self);
}

/// Demand arrives over listeners instead of a polled query (GitHub scale sets).
#[async_trait]
pub trait ListenerForge: Send + Sync {
    /// Every listener this forge owns, started and stopped together.
    fn listeners(&self) -> Vec<Arc<dyn ForgeListener>>;

    /// Says how many jobs each runtime can have at once, running ones included. The forge gets no more than that; until the
    /// first call, and for a runtime that is missing, none. Nor for the VM images in `closed`, from which nothing can start
    /// now: what the forge gives out for one waits for this fleet alone.
    fn offer(&self, slots: &BTreeMap<RuntimeId, usize>, closed: &BTreeSet<String>);

    /// Has `wake` called when the jobs change. It must not wait.
    fn notify(&self, wake: Arc<dyn Fn() + Send + Sync>);

    /// Starts them in order.
    async fn start_listeners(&self) {
        for listener in self.listeners() {
            listener.start().await;
        }
    }

    /// Stops them in order.
    async fn stop_listeners(&self) {
        for listener in self.listeners() {
            listener.stop().await;
        }
    }
}

/// The forge can issue a credential good for one job it names (Buildkite's job acquisition tokens). A `strict` runner
/// registers with it instead of the shared registration token, which could take any job.
#[async_trait]
pub trait JobAcquisitionForge: Send + Sync {
    /// Reserves a waiting job that a runner with the pool's `labels` can take and returns its credential; `None` when no
    /// such job waits.
    async fn acquire_job(
        &self,
        runner_name: &str,
        labels: Option<&[String]>,
    ) -> Result<Option<JobAcquisition>, ForgeError>;

    /// What the forge says about an unfinished job, for telemetry; `None` when it is not listed.
    async fn job_correlation(&self, job_id: &str) -> Result<Option<JobCorrelation>, ForgeError>;
}

/// One job's credential.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct JobAcquisition {
    /// The job.
    pub job_id: String,
    /// The credential.
    pub token: Secret<String>,
}

/// The forge never says which runner ran a job (Bitbucket), and the runner writes it to its own log in the guest. The log
/// tells a runner that has worked, and must be replaced, from one that has only waited.
pub trait GuestJobsForge: Send + Sync {
    /// A guest script that prints what `runners` logged about their jobs, for
    /// [`guest_jobs_from_output`](GuestJobsForge::guest_jobs_from_output).
    fn guest_jobs_script(&self, runners: &[String]) -> String;

    /// What the script's output says, or `None` when it found no runner log.
    fn guest_jobs_from_output(&self, output: &str) -> Option<GuestJobs>;

    /// The same from a runner log on this host. `time_zone` is the IANA name of the zone its times are in.
    fn guest_jobs_from_log(&self, log: &[u8], time_zone: &str) -> Option<GuestJobs>;
}

/// The jobs an instance's runners have taken since they started.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct GuestJobs {
    /// Some runner took a job, finished or not.
    pub ran_job: bool,
    /// The last finished job's times and result, when the log has them.
    pub last_outcome: Option<JobOutcome>,
}

/// The forge lists jobs that finished a while ago, with their times. A rebuild of the `eta:` history reads them.
#[async_trait]
pub trait FinishedJobsForge: Send + Sync {
    /// The newest jobs of the scope that finished at `since` or later, at most `limit`. `None` when this server cannot
    /// list them, such as an older version.
    async fn finished_jobs(&self, since: Timestamp, limit: usize) -> Result<Option<Vec<FinishedJob>>, ForgeError>;
}

/// A job from a forge's history.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct FinishedJob {
    /// Which job it was.
    pub correlation: JobCorrelation,
    /// How it went.
    pub outcome: JobOutcome,
}

/// `strict` runners hold their job before any of its code runs, until the host has closed the runner to further jobs (Azure
/// DevOps): the job can read the runner's credential, which would otherwise take another one.
#[async_trait]
pub trait HeldJobsForge: Send + Sync {
    /// Closes the runner to new jobs if it has one, and reports what the forge then says, read afresh.
    async fn close_runner_holding_job(&self, runner_name: &str) -> Result<HeldJobState, ForgeError>;

    /// The guest script that lets the held job run. Exits with [`not_held_exit`](HeldJobsForge::not_held_exit) when the
    /// runner holds none.
    fn release_held_job_script(&self) -> String;

    /// See [`release_held_job_script`](HeldJobsForge::release_held_job_script).
    fn not_held_exit(&self) -> i32;
}

/// What a forge says about a runner that holds its job.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum HeldJobState {
    /// The forge confirms that the runner has a job and gets no other.
    Closed,
    /// No job, or not confirmed yet: ask again.
    Open,
    /// The runner has already finished a job, so this one is not its first.
    SecondJob,
}

/// The forge sends each job together with the config of its runner (Kinhin Relay), so an instance is only started for a job
/// that is there. The forge has no list of these runners. The fleet asks the instance how its runner is doing, and tells
/// the forge.
#[async_trait]
pub trait PushedRunsForge: Send + Sync {
    /// Gives the job that waits longest for `runtime` to `runner`, and returns the config of the runner. `None` when none
    /// waits. Asked again for the same runner, it is the same job.
    fn claim_run(&self, runner: &str, runtime: RuntimeId) -> Option<Secret<String>>;

    /// The runner works on its job now, in an instance with `cpus` cores and `memory_mb` of memory.
    fn run_started(&self, runner: &str, cpus: u32, memory_mb: u32);

    /// What the instance of the runner uses now.
    fn run_uses(&self, runner: &str, usage: &ResourceUsage);

    /// The runner is gone, and whether it ended well by itself. The forge sends a job elsewhere whose runner never started.
    /// Only the first call for a runner counts, and one for a runner that has no job does nothing.
    fn run_ended(&self, runner: &str, succeeded: bool, message: Option<String>);

    /// A guest script that prints how the runner is doing, for
    /// [`runner_process_from_output`](PushedRunsForge::runner_process_from_output).
    fn runner_process_script(&self) -> String;

    /// What the script's output says; `None` when that is nothing it prints.
    fn runner_process_from_output(&self, output: &str) -> Option<RunnerProcess>;

    /// Has the forge send no more jobs, or send them again.
    async fn set_paused(&self, is_paused: bool) -> Result<(), ForgeError>;
}

/// How a runner is doing that no forge lists.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RunnerProcess {
    /// It runs.
    Running,
    /// It ended with this status, if that can be read.
    Exited(Option<i32>),
    /// It ended without a word, such as when the instance started again.
    Gone,
}
