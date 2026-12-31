//! RPC server, client and service lifecycle. The protocol is `docs/rpc-protocol.md`.
//!
//! [`Daemon`] is the whole daemon: it loads the config, runs the fleet engine and serves the RPC. [`Terminal`] runs the
//! engine without the RPC, for `kinhin start` with no daemon. [`InstalledDaemon`] is the daemon as a service of the user's.
//!
//! Underneath, a daemon takes its [`DaemonLock`], [`bind`]s the socket and runs a [`Server`] until its token is cancelled:
//!
//! ```
//! use std::sync::Arc;
//!
//! use async_trait::async_trait;
//! use kinhin_core::log::Log;
//! use kinhin_core::os::SystemOs;
//! use kinhin_core::paths::Paths;
//! use kinhin_daemon::{Answer, Call, DaemonLock, Error, Handler, Refusal, Server, Stopped, bind, lock_path, socket_path};
//! use tokio_util::sync::CancellationToken;
//!
//! struct Engine;
//!
//! #[async_trait]
//! impl Handler for Engine {
//!     async fn handle(&self, call: Call) -> Result<Answer, Refusal> {
//!         match call {
//!             Call::Pause | Call::Resume => Ok(Answer::empty()),
//!             _ => Err(Refusal::new("not yet")),
//!         }
//!     }
//! }
//!
//! async fn run(paths: &Paths, log: Log, stop: CancellationToken) -> Result<Stopped, Error> {
//!     let _lock = DaemonLock::acquire(&SystemOs, &lock_path(paths))?;
//!     let listener = bind(Arc::new(SystemOs), &socket_path(paths)).await?;
//!     Ok(Server::new(Arc::new(Engine), log, "1.0.0").serve(listener, stop).await)
//! }
//! ```
//!
//! | Module | What it does |
//! |---|---|
//! | `transport` | The Unix socket, or the named pipe on Windows, behind the traits [`Listen`] and [`Connect`] |
//! | `wire` | One JSON line each way, with its size limits |
//! | `call` | Turns a request into a [`Call`] with its parameters checked |
//! | `dispatch` | Runs calls: reads at once, changes in order, each with a time limit |
//! | `server` | Accepts connections and shuts down |
//! | `client` | Calls a daemon |
//! | `relay` | Carries the calls of the app to the daemon on Windows |
//! | `lock` | Lets one daemon run per support directory |
//! | `workshop` | Turns the config file into an engine |
//! | `service` | Carries out calls with that engine, or says why there is none |
//! | `doctor` | Turns what was found on the machine into the doctor's report |
//! | `fleet_status` | The engine's status on the wire |
//! | `fresh_tokens` | Reads the stored tokens in a new process |
//! | `eta` | The estimates of how long jobs take on the wire |
//! | `healing` | The setup checks and the model that the healing of the fleet uses, and its state on the wire |
//! | `handoff` | What a restart passes on |
//! | `installed` | Installs, restarts and removes the service that runs the daemon |
//! | `alerting` | Tells the webhooks of `alerts:` about the problems of the fleet |
//! | `bench` | The benchmarks that clients start, follow and cancel |
//! | `cache_sweep` | Keeps what Tart pulled within `tart_cache:`, once a day |
//! | `cleanup` | Removes what the fleet and the images left behind |
//! | `reset` | Removes what kinhin keeps on this machine |
//! | `tasks` | Gives the scheduler of `tasks:` the config, the secrets and Docker |
//! | `library` | Shows and changes the image library of Kinhin Pro, and signs in to it |
//! | `run` | The daemon from its start to its end |
//! | `without_commands` | Leaves what to type out of messages, for a client that has buttons |
//! | `toolchains` | Says which toolchains and images each repository of `projects:` has, and what its files need |
//! | `tools` | Says what runs jobs on this machine, and how to install what is missing |
//! | `machine_jobs` | Long work on this machine that a client starts, follows and cancels |
//! | `signals` | Hears that the process has to end |
#![forbid(unsafe_code)]

mod alerting;
mod bench;
mod cache_sweep;
mod call;
mod cleanup;
mod client;
mod dispatch;
mod doctor;
mod error;
mod eta;
mod fleet_status;
mod fresh_tokens;
mod handler;
mod handoff;
mod healing;
mod installed;
mod library;
mod lock;
mod machine_jobs;
mod relay;
mod reset;
mod run;
mod server;
mod service;
mod signals;
mod tasks;
mod telemetry;
mod toolchains;
mod tools;
mod transport;
mod wire;
mod without_commands;
mod workshop;

use std::path::PathBuf;

use kinhin_core::paths::Paths;

pub use alerting::{AlertTestError, Tested};
pub use bench::fleet_load;
pub use cache_sweep::BoundedCache;
pub use call::{
    Call, ConfigChange, ContainerAction, ContainerCall, DRAIN_LEASE, LibraryCall, MachineJob, ProbeTarget, TaskChange,
    TokenOwner, VideoCall,
};
pub use cleanup::{Cleanup, CleanupPlan, CleanupTargets, LeftInstance, Orphans};
pub use client::{Client, document};
pub use doctor::CommandLineTools;
pub use error::Error;
pub use fresh_tokens::{TokenRow, tokens_of_new_process};
pub use handler::{Answer, Handler, Refusal};
pub use installed::{
    HandoffError, InstalledDaemon, Patience, ProgramInUse, ServiceError, ServiceHost, ServiceVariables, TartHome,
    service_binary, service_variables,
};
pub use library::{LibraryAddress, SaveAsked, UseAsked};
pub use lock::DaemonLock;
pub use machine_jobs::{JobOutput, SandboxPart};
pub use relay::{RELAY_ARGUMENT, relay};
pub use reset::{RESET_WORD, Reset, ResetError, ResetPlan, ResetReport, ResetScope, UsersUninstall};
pub use run::{Daemon, Doorway, SocketDoorway, Terminal, TerminalError};
pub use server::{Limits, Server, Stopped};
pub use service::{
    AccountToken, ConfigExport, ConfigMigration, ImportPlan, MAX_IMPORT_BYTES, Room, RuntimesOverview, TokenKey,
    TransferError,
};
pub use signals::EndRequests;
pub use toolchains::{
    AddError, AddedTools, ImageOutcome, NotUpdated, ProjectError, ProjectToolchains, ToolchainsOrigin,
};
pub use tools::{
    FindProgram, InstallableTool, Installation, LinuxDockerPlan, LinuxDockerSteps, LinuxHost, Programs,
    ToolInstallError, ToolInstaller,
};
pub use transport::{Connect, DaemonSocket, Incoming, Listen, Stream, bind};
// What a [`Workshop`] needs of the engine.
pub use kinhin_fleet::Timings;
pub use kinhin_fleet::healing::HealingTimings;
pub use kinhin_fleet::{ImageSource, RuntimePlace};
// For `kinhin image`, which needs no daemon.
pub use kinhin_images::{
    AppleBake, BaseImage, Candidate, DockerBake, ImageError, InstalledImage, ProjectBake, Refusal as ImageRefusal,
    Registry, RunnerFeeds, TartBake, TartBase, UpdateStatus, base_image_problem, plan_prune, toolchain_helper,
    toolchain_summary,
};
// For the program of the daemon, which also has to be the process that looks after a runner.
pub use kinhin_runtimes::{CachePrune, HOST_SUPERVISOR_ARGUMENT, supervise_host_runner};
// For the same program, which on Linux and on a Mac also looks after a runner that stays outside its guests.
#[cfg(unix)]
pub use kinhin_outside as outside;
// For the same program, which on Windows also has to be the process that looks after a task.
#[cfg(windows)]
pub use kinhin_features::tasks::{TASK_SUPERVISOR_ARGUMENT, supervise_task};
// For the commands that install the runner agent of host mode and make images, which need no daemon.
pub use healing::host_agents;
pub use kinhin_runtimes::{
    HostAgentInstaller, HostAgentSource, InstallError, Launch, Launched, Launcher, NewDisk, Outcome, SwapGate,
    SystemLauncher, VmSource,
};
pub use workshop::{
    ALERT_INTERVAL, Built, ContainerFindings, DiskError, DockerFindings, EntryChange, FollowedImage, ImageFound,
    Images, NoRollback, Outside, RecipePlace, RecipePlan, RecipeTrouble, Repositories, RepositoryFile, Rollback,
    ScriptChange, SetupError, TartFindings, TartImage, ThisMachine, WantedContainers, Workshop, instance_ledger,
    megabytes,
};

/// The daemon's socket.
#[must_use]
pub fn socket_path(paths: &Paths) -> PathBuf {
    paths.support().join("daemon.sock")
}

/// The file whose lock lets one daemon run.
#[must_use]
pub fn lock_path(paths: &Paths) -> PathBuf {
    paths.support().join("daemon.lock")
}
