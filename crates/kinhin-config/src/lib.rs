//! Loading and checking `config.yaml`.
//!
//! [`load`] takes the text of the file and the [`Facts`] it is checked against, and gives a [`Config`] or the first
//! thing that is wrong. It reads no file, clock or environment: what it cannot know it asks the caller's [`HostProbe`].
//! It accepts what the Swift loader accepts, and refuses the rest with the same words.
#![forbid(unsafe_code)]

#[macro_use]
mod error;
#[macro_use]
mod value;
#[macro_use]
mod yaml;

mod accounts;
mod alerts;
mod caches;
mod catalog;
mod config;
mod containers;
mod cron;
mod detect;
mod docker;
mod edit;
mod eta;
mod facts;
mod findings;
mod fleet;
mod healing;
mod hyperv;
mod image_updates;
mod images;
mod isolation;
mod job_resources;
mod machine;
mod min_idle;
mod oci;
mod placement;
mod project_file;
mod projects;
mod read_rules;
mod run_flags;
mod runtimes;
mod schema;
mod shown;
mod storage;
mod suggestion;
mod tart_image;
mod task_draft;
mod task_hosts;
mod tasks;
mod telemetry;
mod template;
mod text;
mod toolchains;
mod transfer;
mod url;
mod vm;
mod written;

pub use accounts::{Account, ScaleSet};
pub use alerts::{AlertEventKind, AlertSeverity, Alerts, Webhook, WebhookFormat, token_name};
pub use caches::{TartCache, ToolchainCache};
pub use catalog::{Category, Stack, Tool, ToolchainPlatform, catalog, find_tool, stacks};
pub use config::{Config, Loaded, check_change, load, outline};
pub use containers::{Container, InnerDocker, Pool, is_pool_name};
pub use cron::{CronError, CronExpression, CronField, CronFieldProblem};
pub use detect::{Detection, Finding, MOST_FILE_BYTES, ProjectFiles, RepositoryFiles, XCODE_IMAGE, XcodeNeed, detect};
pub use docker::{ContainerSandbox, Docker};
pub use edit::{
    Edit, EditError, EntryList, LINUX_IMAGE, Migration, NewSize, Setting, Values, WINDOWS_IMAGE, edit, migrate, resize,
};
pub use error::ConfigError;
pub use eta::Eta;
pub use facts::{Facts, FileId, HostProbe, expand_home};
pub use fleet::Fleet;
pub use healing::{AiMode, AutoMode, Healing, IdleReclaim, Ollama};
pub use hyperv::HyperV;
pub use image_updates::{ImageUpdateMode, ImageUpdates};
pub use images::{DEFAULT_IMAGE, Image};
pub use job_resources::JobResourceLimits;
pub use machine::Machine;
pub use min_idle::MACOS_VMS;
pub use placement::{Placement, Size};
pub use project_file::{PROJECT_FILE_MAX_BYTES, PROJECT_FILE_PATHS, read_project_file};
pub use projects::Project;
pub use read_rules::ReadRules;
pub use runtimes::{Route, Runtimes};
pub use shown::{Document, RestoreError, Restored, Secrets, Shown};
pub use storage::Storage;
pub use tart_image::LINUX_VM_IMAGES;
pub use task_draft::{ScheduleDraft, TaskDraft, duration_seconds};
pub use tasks::{
    MissedRuns, SandboxProfile, Task, TaskConcurrency, TaskIsolation, TaskRuntime, TaskSchedule, TaskSecret,
};
pub use telemetry::{CaFileError, JobAttribute, ListenAddress, LogFormat, LogLevel, OtlpProtocol, Signal, Telemetry};
pub use template::template;
pub use toolchains::{advertised_labels, split_spec, tool_labels};
pub use transfer::{redirected_tokens, review, with_export_header, without_export_header};
pub use vm::{Guest, Reserve, Tart, Vm, bake_timeout};
pub use yaml::SyntaxError;

/// Ends an error about a key that an older version had.
const CONFIG_MIGRATE: &str = "`kinhin config migrate` translates the old keys";
