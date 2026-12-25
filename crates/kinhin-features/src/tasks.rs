//! Scheduled scripts and checks: `tasks:` in the config. Ported from `Sources/KinhinKit/Tasks`.

mod analyze;
mod artifacts;
mod check;
mod docker;
mod executor;
mod glob;
mod host;
mod log_buffer;
mod one_command;
mod placement;
mod reason;
mod record;
mod run_folder;
mod runner;
mod sandbox;
#[cfg(unix)]
mod sandbox_user;
mod schedule;
mod scheduler;
mod store;
mod timetable;

pub use analyze::{
    Images, NeededTool, Proposal, ProposalWarning, SourceError, SourceProblem, analyze, detect_toolchains,
};
pub use check::{CHECK_TIMEOUT, CheckReport, CheckedTool, GivenSecrets, ToolState};
pub(crate) use docker::DockerExecution;
pub(crate) use docker::script::PATHS;
pub use docker::{DockerExecutor, DockerPlace, DockerSource, image_reference};
pub use executor::{Attempt, Execution, Executor, LostError, Note, StartError, TaskSecrets};
#[cfg(windows)]
pub use host::supervise_task;
pub use host::{HostExecutor, TASK_SUPERVISOR_ARGUMENT};
pub(crate) use host::{OWNER, SECRETS_VARIABLE, quoted};
pub(crate) use one_command::unlisted;
pub use one_command::{CommandProblem, InvalidCommand, OneCommand};
pub use placement::{PlacedExecutor, Placement, placement};
pub use reason::{Failure, MissingSecret, RunReason, RuntimeProblem, SandboxProblem, Seconds, SkipReason, TaskProblem};
pub use record::{PendingRun, RunRecord, RunRequest, RunStatus, RunTrigger, ScheduleState};
pub(crate) use run_folder::{remove as remove_run_folder, volume_of};
pub use runner::{OnEvent, RunEvent, TaskRunner};
pub use sandbox::SandboxExecutor;
#[cfg(unix)]
pub use sandbox_user::SandboxUserExecutor;
pub use schedule::{count_runs, describe_schedule, describe_seconds, local_time, next_run};
pub use scheduler::{CheckProgress, Schedule, Scheduler, TaskSource};
pub(crate) use store::random_id;
pub use store::{StoreError, TaskStore};
pub use timetable::RunRefusal;

#[cfg(test)]
pub(crate) mod samples;
