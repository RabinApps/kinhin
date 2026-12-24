//! Scheduled scripts and checks: `tasks:` in the config. Ported from `Sources/KinhinKit/Tasks`.

mod artifacts;
mod docker;
mod executor;
mod glob;
mod host;
mod log_buffer;
mod placement;
mod reason;
mod record;
mod run_folder;
mod runner;
mod schedule;
mod scheduler;
mod store;
mod timetable;

pub use docker::{DockerExecutor, DockerPlace, DockerSource, image_reference};
pub use executor::{Attempt, Execution, Executor, LostError, StartError, TaskSecrets};
pub use host::HostExecutor;
pub use placement::{PlacedExecutor, Placement, placement};
pub use reason::{Failure, MissingSecret, RunReason, RuntimeProblem, SandboxProblem, Seconds, SkipReason, TaskProblem};
pub use record::{PendingRun, RunRecord, RunRequest, RunStatus, RunTrigger, ScheduleState};
pub use runner::{OnEvent, RunEvent, TaskRunner};
pub use schedule::{count_runs, describe_schedule, describe_seconds, next_run};
pub use scheduler::{Schedule, Scheduler, TaskSource};
pub use store::{StoreError, TaskStore};
pub use timetable::RunRefusal;

#[cfg(test)]
mod samples;
