//! Shared types and the runtime and forge traits, without I/O.
//!
//! Nothing here reads a clock, a file, the environment or a random source: callers pass those in as values. The two
//! traits every provider implements are [`Runtime`] (where a job runs) and [`Forge`] (who hands out jobs).
#![forbid(unsafe_code)]

#[macro_use]
mod raw_enum;

mod account;
mod agent_tag;
pub mod bench;
mod capability;
mod counted;
mod error;
mod forge;
mod host;
mod host_sandbox;
mod instance;
mod isolation;
mod job;
mod job_resources;
mod phases;
mod pipeline;
mod platform;
mod record;
mod redacted;
mod registration;
mod route;
mod runtime;
mod secret;
mod shell;
mod step;
mod text;
mod toolchains;
mod usage;

pub use account::{AccountName, InvalidAccountName};
pub use agent_tag::{RUNTIME_TAG, split_agent_tag};
pub use capability::{capability_name, capability_value};
pub use counted::counted;
pub use error::{AccessProblem, CategorizedError, ErrorCategory, ForgeError, ProviderError, RuntimeError};
pub use forge::{
    FinishedJob, FinishedJobsForge, Forge, ForgeCredentials, ForgeExitSemantics, ForgeId, ForgeJob, ForgeListener,
    ForgeRateLimit, ForgeRegistration, ForgeRunner, GuestJobs, GuestJobsForge, HeldJobState, HeldJobsForge, JitForge,
    JobAcquisition, JobAcquisitionForge, ListenerForge, QueueActionsForge, RegistrationToken,
};
pub use host::{HostArch, HostFacts, HostOs, OsVersion};
pub use host_sandbox::HostSandboxMode;
pub use instance::{BuildKind, InstanceId, InstanceNaming, InvalidInstanceId, InvalidInstancePrefix};
pub use isolation::{CacheAccess, IsolationMode, IsolationPolicy, JobOrigin};
pub use job::{JobCorrelation, JobOutcome, JobResult};
pub use job_resources::{JobResources, SizeRequest, is_size_label, size_tag};
pub use kinhin_schema::{DateError, EpochMillisDate, Iso8601Date, ReferenceDate, Timestamp};
pub use phases::VmPhases;
pub use pipeline::{
    PipelineDetail, PipelineGranularity, PipelineJob, PipelineLog, PipelineLogScope, PipelineStep, PipelineStepState,
};
pub use platform::{DockerPlatform, LinuxPlatform};
pub use record::{RunningJobStamp, VmPhase, VmRecord};
pub use redacted::{RedactedText, Redactor};
pub use registration::{RegistrationGuest, RegistrationRequest};
pub use route::{InstanceSize, RepoRoute};
pub use runtime::{InstanceState, OutputSink, Runtime, RuntimeHealth, RuntimeId};
pub use secret::Secret;
pub use shell::ShellResult;
pub use step::{StepEnvironmentKind, StepFrontEnd, StepPairing, StepPairings, StepSystem};
pub use toolchains::{ReleaseSettings, ToolchainsConfig};
pub use usage::{HostUsage, ResourceUsage};
