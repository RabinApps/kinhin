// Generated from docs/schema/rpc.schema.json by tests/codegen. Do not edit.
//! The daemon's RPC messages: `docs/schema/rpc.schema.json`, and `rpc-rust.schema.json` for what only the Rust daemon has.
#![allow(clippy::struct_excessive_bools, reason = "the fields mirror the schema")]

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};

use crate::{Base64Json, Iso8601Date, MethodSpec, PayloadSpec, ReferenceDate, SecretText};

/// `AccountTokenReplaceRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct AccountTokenReplaceRequest {
    /// `account`.
    pub account: String,
    /// `token`.
    pub token: SecretText,
}

/// `AlertsTestRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct AlertsTestRequest {
    /// `name`.
    pub name: String,
}

/// `AllowOwnUserSandboxRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct AllowOwnUserSandboxRequest {
    /// `allowed`.
    pub allowed: bool,
}

/// `AttachedForge`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct AttachedForge {
    /// `account`.
    pub account: String,
    /// `attributesByRepo`.
    #[serde(rename = "attributesByRepo")]
    pub attributes_by_repo: bool,
    /// `forge`.
    pub forge: ForgeId,
}

/// `BenchReportEntry`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct BenchReportEntry {
    /// `runID`.
    #[serde(rename = "runID")]
    pub run_id: String,
    /// `startedAt`.
    #[serde(rename = "startedAt")]
    pub started_at: Iso8601Date,
}

/// `BenchReportRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct BenchReportRequest {
    /// `runID`.
    #[serde(rename = "runID")]
    pub run_id: String,
}

/// `BenchReportsReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct BenchReportsReply {
    /// `reports`.
    pub reports: Vec<BenchReportEntry>,
}

/// `BenchStartReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct BenchStartReply {
    /// `runID`.
    #[serde(rename = "runID")]
    pub run_id: String,
}

/// `BenchStatusRequest`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct BenchStatusRequest {
    /// `runID`.
    #[serde(rename = "runID", skip_serializing_if = "Option::is_none")]
    pub run_id: Option<String>,
}

/// `BenchmarkOptions`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct BenchmarkOptions {
    /// `allToolchains`.
    #[serde(rename = "allToolchains")]
    pub all_toolchains: bool,
    /// `confirmed`.
    pub confirmed: bool,
    /// `force`.
    pub force: bool,
    /// `includeHost`.
    #[serde(rename = "includeHost")]
    pub include_host: bool,
    /// `intensity`.
    pub intensity: BenchmarkOptionsIntensity,
    /// `iterations`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub iterations: Option<i64>,
    /// `keep`.
    pub keep: bool,
    /// `networkURL`.
    #[serde(rename = "networkURL", skip_serializing_if = "Option::is_none")]
    pub network_url: Option<String>,
    /// `projectPath`.
    #[serde(rename = "projectPath", skip_serializing_if = "Option::is_none")]
    pub project_path: Option<String>,
    /// `runtimes`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runtimes: Option<Vec<RuntimeId>>,
    /// `suites`.
    pub suites: Vec<BenchmarkOptionsSuite>,
    /// `toolchains`.
    pub toolchains: Vec<String>,
}

/// `BenchmarkOptionsIntensity`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum BenchmarkOptionsIntensity {
    /// `quick`.
    Quick,
    /// `thorough`.
    Thorough,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl BenchmarkOptionsIntensity {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Quick, Self::Thorough];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Quick => "quick",
            Self::Thorough => "thorough",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for BenchmarkOptionsIntensity {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "quick" => Self::Quick,
            "thorough" => Self::Thorough,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<BenchmarkOptionsIntensity> for String {
    fn from(value: BenchmarkOptionsIntensity) -> Self {
        value.as_str().to_owned()
    }
}

/// `BenchmarkOptionsSuite`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum BenchmarkOptionsSuite {
    /// `boot`.
    Boot,
    /// `casual`.
    Casual,
    /// `xcode`.
    Xcode,
    /// `large`.
    Large,
    /// `toolchains`.
    Toolchains,
    /// `video`.
    Video,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl BenchmarkOptionsSuite {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::Boot,
        Self::Casual,
        Self::Xcode,
        Self::Large,
        Self::Toolchains,
        Self::Video,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Boot => "boot",
            Self::Casual => "casual",
            Self::Xcode => "xcode",
            Self::Large => "large",
            Self::Toolchains => "toolchains",
            Self::Video => "video",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for BenchmarkOptionsSuite {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "boot" => Self::Boot,
            "casual" => Self::Casual,
            "xcode" => Self::Xcode,
            "large" => Self::Large,
            "toolchains" => Self::Toolchains,
            "video" => Self::Video,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<BenchmarkOptionsSuite> for String {
    fn from(value: BenchmarkOptionsSuite) -> Self {
        value.as_str().to_owned()
    }
}

/// `BenchmarkOutcome`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum BenchmarkOutcome {
    /// `ran`.
    Ran,
    /// `skipped`.
    Skipped,
    /// `failed`.
    Failed,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl BenchmarkOutcome {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Ran, Self::Skipped, Self::Failed];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Ran => "ran",
            Self::Skipped => "skipped",
            Self::Failed => "failed",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for BenchmarkOutcome {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "ran" => Self::Ran,
            "skipped" => Self::Skipped,
            "failed" => Self::Failed,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<BenchmarkOutcome> for String {
    fn from(value: BenchmarkOutcome) -> Self {
        value.as_str().to_owned()
    }
}

/// `BenchmarkProgress`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct BenchmarkProgress {
    /// `completed`.
    pub completed: Vec<BenchmarkSuiteResult>,
    /// `phase`.
    pub phase: String,
    /// `runtime`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runtime: Option<String>,
    /// `step`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub step: Option<String>,
    /// `suite`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub suite: Option<String>,
}

/// `BenchmarkReport`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct BenchmarkReport {
    /// `finishedAt`.
    #[serde(rename = "finishedAt")]
    pub finished_at: Iso8601Date,
    /// `host`.
    pub host: BenchmarkReportHost,
    /// `intensity`.
    pub intensity: String,
    /// `kinhinVersion`.
    #[serde(rename = "kinhinVersion")]
    pub kinhin_version: String,
    /// `runID`.
    #[serde(rename = "runID")]
    pub run_id: String,
    /// `setup`.
    pub setup: BenchmarkReportSetup,
    /// `startedAt`.
    #[serde(rename = "startedAt")]
    pub started_at: Iso8601Date,
    /// `suites`.
    pub suites: Vec<BenchmarkSuiteResult>,
}

/// `BenchmarkReportHost`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct BenchmarkReportHost {
    /// `arm64`.
    pub arm64: bool,
    /// `chip`.
    pub chip: String,
    /// `cores`.
    pub cores: i64,
    /// `freeDiskGB`.
    #[serde(rename = "freeDiskGB")]
    pub free_disk_gb: i64,
    /// `memoryGB`.
    #[serde(rename = "memoryGB")]
    pub memory_gb: i64,
    /// `os`.
    pub os: String,
}

/// `BenchmarkReportSetup`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct BenchmarkReportSetup {
    /// `containerImage`.
    #[serde(rename = "containerImage", skip_serializing_if = "Option::is_none")]
    pub container_image: Option<String>,
    /// `dockerImage`.
    #[serde(rename = "dockerImage", skip_serializing_if = "Option::is_none")]
    pub docker_image: Option<String>,
    /// `image`.
    pub image: String,
    /// `runtimes`.
    pub runtimes: Vec<String>,
    /// `softnet`.
    pub softnet: bool,
    /// `vmCPU`.
    #[serde(rename = "vmCPU")]
    pub vm_cpu: i64,
    /// `vmMemoryGB`.
    #[serde(rename = "vmMemoryGB")]
    pub vm_memory_gb: i64,
}

/// `BenchmarkRunStatus`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct BenchmarkRunStatus {
    /// `elapsedSeconds`.
    #[serde(rename = "elapsedSeconds")]
    pub elapsed_seconds: f64,
    /// `error`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
    /// `progress`.
    pub progress: BenchmarkProgress,
    /// `report`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub report: Option<BenchmarkReport>,
    /// `runID`.
    #[serde(rename = "runID")]
    pub run_id: String,
    /// `startedAt`.
    #[serde(rename = "startedAt")]
    pub started_at: Iso8601Date,
    /// `state`.
    pub state: BenchmarkRunStatusState,
}

/// `BenchmarkRunStatusState`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum BenchmarkRunStatusState {
    /// `running`.
    Running,
    /// `finished`.
    Finished,
    /// `failed`.
    Failed,
    /// `cancelled`.
    Cancelled,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl BenchmarkRunStatusState {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Running, Self::Finished, Self::Failed, Self::Cancelled];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Running => "running",
            Self::Finished => "finished",
            Self::Failed => "failed",
            Self::Cancelled => "cancelled",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for BenchmarkRunStatusState {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "running" => Self::Running,
            "finished" => Self::Finished,
            "failed" => Self::Failed,
            "cancelled" => Self::Cancelled,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<BenchmarkRunStatusState> for String {
    fn from(value: BenchmarkRunStatusState) -> Self {
        value.as_str().to_owned()
    }
}

/// `BenchmarkStep`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct BenchmarkStep {
    /// `durationMs`.
    #[serde(rename = "durationMs")]
    pub duration_ms: f64,
    /// `maxMs`.
    #[serde(rename = "maxMs", skip_serializing_if = "Option::is_none")]
    pub max_ms: Option<f64>,
    /// `minMs`.
    #[serde(rename = "minMs", skip_serializing_if = "Option::is_none")]
    pub min_ms: Option<f64>,
    /// `name`.
    pub name: String,
    /// `note`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub note: Option<String>,
    /// `samples`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub samples: Option<i64>,
    /// `skipped`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub skipped: Option<bool>,
    /// `throughput`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub throughput: Option<f64>,
}

/// `BenchmarkSuiteResult`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct BenchmarkSuiteResult {
    /// `error`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
    /// `name`.
    pub name: String,
    /// `notes`.
    pub notes: Vec<String>,
    /// `platform`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub platform: Option<String>,
    /// `runtime`.
    pub runtime: String,
    /// `skipReason`.
    #[serde(rename = "skipReason", skip_serializing_if = "Option::is_none")]
    pub skip_reason: Option<String>,
    /// `status`.
    pub status: BenchmarkOutcome,
    /// `steps`.
    pub steps: Vec<BenchmarkStep>,
    /// `toolchains`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub toolchains: Option<Vec<ToolchainBenchRow>>,
}

/// `ConfigEditReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ConfigEditReply {
    /// `config`.
    pub config: ConfigReply,
    /// `outcome`.
    pub outcome: ConfigEditReplyOutcome,
    /// `reloadProblem`.
    #[serde(rename = "reloadProblem", skip_serializing_if = "Option::is_none")]
    pub reload_problem: Option<String>,
}

/// `ConfigEditReplyOutcome`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigEditReplyOutcome {
    /// `saved`.
    Saved,
    /// `unchanged`.
    Unchanged,
    /// `conflict`.
    Conflict,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigEditReplyOutcome {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Saved, Self::Unchanged, Self::Conflict];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Saved => "saved",
            Self::Unchanged => "unchanged",
            Self::Conflict => "conflict",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigEditReplyOutcome {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "saved" => Self::Saved,
            "unchanged" => Self::Unchanged,
            "conflict" => Self::Conflict,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigEditReplyOutcome> for String {
    fn from(value: ConfigEditReplyOutcome) -> Self {
        value.as_str().to_owned()
    }
}

/// `ConfigEditRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ConfigEditRequest {
    /// `edits`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub edits: Option<Vec<ConfigEditRequestEdit>>,
    /// `revision`.
    pub revision: String,
    /// `text`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub text: Option<String>,
}

/// `ConfigEditRequestEdit`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ConfigEditRequestEdit {
    /// `action`.
    pub action: ConfigEditRequestEditAction,
    /// `list`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub list: Option<ConfigEditRequestEditList>,
    /// `name`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    /// `newName`.
    #[serde(rename = "newName", skip_serializing_if = "Option::is_none")]
    pub new_name: Option<String>,
    /// `values`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub values: Option<Vec<ConfigEditRequestEditValue>>,
}

/// `ConfigEditRequestEditAction`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigEditRequestEditAction {
    /// `set`.
    Set,
    /// `add`.
    Add,
    /// `update`.
    Update,
    /// `remove`.
    Remove,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigEditRequestEditAction {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Set, Self::Add, Self::Update, Self::Remove];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Set => "set",
            Self::Add => "add",
            Self::Update => "update",
            Self::Remove => "remove",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigEditRequestEditAction {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "set" => Self::Set,
            "add" => Self::Add,
            "update" => Self::Update,
            "remove" => Self::Remove,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigEditRequestEditAction> for String {
    fn from(value: ConfigEditRequestEditAction) -> Self {
        value.as_str().to_owned()
    }
}

/// `ConfigEditRequestEditList`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigEditRequestEditList {
    /// `accounts`.
    Accounts,
    /// `images`.
    Images,
    /// `containerPools`.
    ContainerPools,
    /// `routes`.
    Routes,
    /// `webhooks`.
    Webhooks,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigEditRequestEditList {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::Accounts,
        Self::Images,
        Self::ContainerPools,
        Self::Routes,
        Self::Webhooks,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Accounts => "accounts",
            Self::Images => "images",
            Self::ContainerPools => "containerPools",
            Self::Routes => "routes",
            Self::Webhooks => "webhooks",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigEditRequestEditList {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "accounts" => Self::Accounts,
            "images" => Self::Images,
            "containerPools" => Self::ContainerPools,
            "routes" => Self::Routes,
            "webhooks" => Self::Webhooks,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigEditRequestEditList> for String {
    fn from(value: ConfigEditRequestEditList) -> Self {
        value.as_str().to_owned()
    }
}

/// `ConfigEditRequestEditValue`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ConfigEditRequestEditValue {
    /// `flag`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub flag: Option<bool>,
    /// `key`.
    pub key: String,
    /// `list`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub list: Option<Vec<String>>,
    /// `number`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub number: Option<i64>,
    /// `shares`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub shares: Option<BTreeMap<String, f64>>,
    /// `text`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub text: Option<String>,
}

/// `ConfigReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ConfigReply {
    /// `config`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub config: Option<crate::config::Config>,
    /// `masked`.
    pub masked: bool,
    /// `path`.
    pub path: String,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `revision`.
    pub revision: String,
    /// `text`.
    pub text: String,
}

/// `ConfigValidateRequest`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigValidateRequest {
    /// `text`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub text: Option<String>,
}

/// `ConfigValidation`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ConfigValidation {
    /// `accounts`.
    pub accounts: Vec<ConfigValidationAccount>,
    /// `error`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
    /// `labels`.
    pub labels: Vec<String>,
    /// `notes`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub notes: Option<Vec<String>>,
    /// `path`.
    pub path: String,
    /// `runtimeRoutes`.
    #[serde(rename = "runtimeRoutes")]
    pub runtime_routes: i64,
    /// `unsupported`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub unsupported: Option<Vec<String>>,
    /// `valid`.
    pub valid: bool,
}

/// `ConfigValidationAccount`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ConfigValidationAccount {
    /// `forge`.
    pub forge: String,
    /// `name`.
    pub name: String,
    /// `scope`.
    pub scope: String,
}

/// `ConfiguredTask`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ConfiguredTask {
    /// `allowRead`.
    #[serde(rename = "allowRead")]
    pub allow_read: Vec<String>,
    /// `artifacts`.
    pub artifacts: Vec<String>,
    /// `concurrency`.
    pub concurrency: String,
    /// `env`.
    pub env: BTreeMap<String, String>,
    /// `image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<String>,
    /// `inspectTLS`.
    #[serde(rename = "inspectTLS")]
    pub inspect_tls: bool,
    /// `isolation`.
    pub isolation: String,
    /// `masked`.
    pub masked: bool,
    /// `missed`.
    pub missed: String,
    /// `name`.
    pub name: String,
    /// `network`.
    pub network: Vec<String>,
    /// `notify`.
    pub notify: bool,
    /// `profile`.
    pub profile: String,
    /// `retries`.
    pub retries: i64,
    /// `run`.
    pub run: String,
    /// `runtime`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runtime: Option<String>,
    /// `schedule`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub schedule: Option<ConfiguredTaskSchedule>,
    /// `secrets`.
    pub secrets: BTreeMap<String, ConfiguredTaskSecret>,
    /// `timeoutSeconds`.
    #[serde(rename = "timeoutSeconds")]
    pub timeout_seconds: i64,
}

/// `ConfiguredTaskSchedule`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfiguredTaskSchedule {
    /// `cron`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cron: Option<String>,
    /// `everySeconds`.
    #[serde(rename = "everySeconds", skip_serializing_if = "Option::is_none")]
    pub every_seconds: Option<i64>,
    /// `timeZone`.
    #[serde(rename = "timeZone", skip_serializing_if = "Option::is_none")]
    pub time_zone: Option<String>,
}

/// `ConfiguredTaskSecret`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ConfiguredTaskSecret {
    /// `env`.
    pub env: bool,
    /// `item`.
    pub item: String,
}

/// `ContainerRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ContainerRequest {
    /// `id`.
    pub id: String,
    /// `runtime`.
    pub runtime: RuntimeId,
}

/// `ContainersListReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ContainersListReply {
    /// `containers`.
    pub containers: Vec<ContainersListReplyContainer>,
    /// `installed`.
    pub installed: Vec<RuntimeId>,
    /// `runtime`.
    pub runtime: RuntimeId,
    /// `volumes`.
    pub volumes: Vec<String>,
}

/// `ContainersListReplyContainer`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ContainersListReplyContainer {
    /// `id`.
    pub id: String,
    /// `image`.
    pub image: String,
    /// `managed`.
    pub managed: bool,
    /// `name`.
    pub name: String,
    /// `pool`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pool: Option<String>,
    /// `state`.
    pub state: String,
    /// `status`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub status: Option<String>,
    /// `usage`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub usage: Option<ResourceUsage>,
}

/// `ContainersListRequest`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ContainersListRequest {
    /// `runtime`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runtime: Option<RuntimeId>,
}

/// `CredentialDeleteRequest`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct CredentialDeleteRequest {
    /// `forge`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub forge: Option<ForgeId>,
    /// `name`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    /// `webhook`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub webhook: Option<String>,
}

/// `CredentialRepairReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct CredentialRepairReply {
    /// `blocked`.
    pub blocked: Vec<String>,
    /// `environmentMode`.
    #[serde(rename = "environmentMode")]
    pub environment_mode: bool,
    /// `gone`.
    pub gone: Vec<String>,
    /// `restored`.
    pub restored: i64,
    /// `total`.
    pub total: i64,
    /// `verified`.
    pub verified: bool,
}

/// `CredentialSetReply`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct CredentialSetReply {
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
}

/// `CredentialSetRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct CredentialSetRequest {
    /// `forge`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub forge: Option<ForgeId>,
    /// `name`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    /// `token`.
    pub token: SecretText,
    /// `webhook`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub webhook: Option<String>,
}

/// `CredentialState`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum CredentialState {
    /// `present`.
    Present,
    /// `missing`.
    Missing,
    /// `locked`.
    Locked,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl CredentialState {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Present, Self::Missing, Self::Locked];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Present => "present",
            Self::Missing => "missing",
            Self::Locked => "locked",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for CredentialState {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "present" => Self::Present,
            "missing" => Self::Missing,
            "locked" => Self::Locked,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<CredentialState> for String {
    fn from(value: CredentialState) -> Self {
        value.as_str().to_owned()
    }
}

/// `CredentialStatusReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct CredentialStatusReply {
    /// `credentials`.
    pub credentials: Vec<StoredCredential>,
    /// `place`.
    pub place: String,
}

/// `DoctorReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReply {
    /// `alerts`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub alerts: Option<DoctorReplyAlerts>,
    /// `auth`.
    pub auth: DoctorReplyAuth,
    /// `blockedTasks`.
    #[serde(rename = "blockedTasks")]
    pub blocked_tasks: Vec<DoctorReplyBlockedTask>,
    /// `capacity`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub capacity: Option<DoctorReplyCapacity>,
    /// `checks`.
    pub checks: Vec<DoctorReplyCheck>,
    /// `container`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub container: Option<DoctorReplyContainer>,
    /// `diskPressure`.
    #[serde(rename = "diskPressure", skip_serializing_if = "Option::is_none")]
    pub disk_pressure: Option<DoctorReplyDiskPressure>,
    /// `docker`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub docker: Option<DoctorReplyDocker>,
    /// `dockerAvailability`.
    #[serde(rename = "dockerAvailability")]
    pub docker_availability: DoctorReplyDockerAvailability,
    /// `host`.
    pub host: DoctorReplyHost,
    /// `hostRuntime`.
    #[serde(rename = "hostRuntime", skip_serializing_if = "Option::is_none")]
    pub host_runtime: Option<DoctorReplyHostRuntime>,
    /// `imagePrune`.
    #[serde(rename = "imagePrune", skip_serializing_if = "Option::is_none")]
    pub image_prune: Option<DoctorReplyImagePrune>,
    /// `imageTotalGB`.
    #[serde(rename = "imageTotalGB", skip_serializing_if = "Option::is_none")]
    pub image_total_gb: Option<BTreeMap<String, i64>>,
    /// `install`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub install: Option<DoctorReplyInstall>,
    /// `notChecked`.
    #[serde(rename = "notChecked")]
    pub not_checked: Vec<String>,
    /// `ready`.
    pub ready: bool,
    /// `sandbox`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub sandbox: Option<DoctorReplySandbox>,
    /// `sandboxUser`.
    #[serde(rename = "sandboxUser", skip_serializing_if = "Option::is_none")]
    pub sandbox_user: Option<DoctorReplySandboxUser>,
    /// `security`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub security: Option<DoctorReplySecurity>,
    /// `setupProblem`.
    #[serde(rename = "setupProblem", skip_serializing_if = "Option::is_none")]
    pub setup_problem: Option<SetupProblem>,
    /// `storage`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub storage: Option<DoctorReplyStorage>,
    /// `tart`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub tart: Option<DoctorReplyTart>,
    /// `tartBaseImage`.
    #[serde(rename = "tartBaseImage", skip_serializing_if = "Option::is_none")]
    pub tart_base_image: Option<DoctorReplyTartBaseImage>,
    /// `tokenChecks`.
    #[serde(rename = "tokenChecks", skip_serializing_if = "Option::is_none")]
    pub token_checks: Option<Vec<DoctorReplyTokenCheck>>,
    /// `toolchainCache`.
    #[serde(rename = "toolchainCache", skip_serializing_if = "Option::is_none")]
    pub toolchain_cache: Option<DoctorReplyToolchainCache>,
}

/// `DoctorReplyAlerts`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyAlerts {
    /// `enabled`.
    pub enabled: bool,
    /// `ok`.
    pub ok: bool,
    /// `webhooks`.
    pub webhooks: Vec<DoctorReplyAlertsWebhook>,
}

/// `DoctorReplyAlertsWebhook`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyAlertsWebhook {
    /// `endpoint`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub endpoint: Option<String>,
    /// `events`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub events: Option<Vec<String>>,
    /// `fix`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fix: Option<String>,
    /// `format`.
    pub format: String,
    /// `name`.
    pub name: String,
    /// `ok`.
    pub ok: bool,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `tokenStored`.
    #[serde(rename = "tokenStored", skip_serializing_if = "Option::is_none")]
    pub token_stored: Option<bool>,
}

/// `DoctorReplyAuth`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyAuth {
    /// `accounts`.
    pub accounts: Vec<DoctorReplyAuthAccount>,
    /// `allGood`.
    #[serde(rename = "allGood")]
    pub all_good: bool,
    /// `forges`.
    pub forges: Vec<DoctorReplyAuthForge>,
}

/// `DoctorReplyAuthAccount`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyAuthAccount {
    /// `detail`.
    pub detail: String,
    /// `forge`.
    pub forge: String,
    /// `instance`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub instance: Option<String>,
    /// `name`.
    pub name: String,
    /// `scope`.
    pub scope: String,
    /// `stored`.
    pub stored: bool,
}

/// `DoctorReplyAuthForge`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyAuthForge {
    /// `configured`.
    pub configured: bool,
    /// `detail`.
    pub detail: String,
    /// `id`.
    pub id: String,
    /// `instance`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub instance: Option<String>,
    /// `scope`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub scope: Option<String>,
    /// `stored`.
    pub stored: bool,
}

/// `DoctorReplyBlockedTask`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyBlockedTask {
    /// `name`.
    pub name: String,
    /// `problem`.
    pub problem: String,
}

/// `DoctorReplyCapacity`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyCapacity {
    /// `bindingConstraint`.
    #[serde(rename = "bindingConstraint")]
    pub binding_constraint: String,
    /// `fits`.
    pub fits: bool,
    /// `jobSlots`.
    #[serde(rename = "jobSlots")]
    pub job_slots: i64,
    /// `maxConcurrent`.
    #[serde(rename = "maxConcurrent")]
    pub max_concurrent: i64,
    /// `runnersPerVMIgnored`.
    #[serde(rename = "runnersPerVMIgnored")]
    pub runners_per_vm_ignored: bool,
}

/// `DoctorReplyCheck`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyCheck {
    /// `action`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub action: Option<String>,
    /// `detail`.
    pub detail: String,
    /// `id`.
    pub id: String,
    /// `ok`.
    pub ok: bool,
    /// `title`.
    pub title: String,
}

/// `DoctorReplyContainer`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyContainer {
    /// `fix`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fix: Option<String>,
    /// `image`.
    pub image: String,
    /// `imageFound`.
    #[serde(rename = "imageFound")]
    pub image_found: bool,
    /// `ok`.
    pub ok: bool,
    /// `pools`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pools: Option<Vec<DoctorReplyContainerPool>>,
    /// `state`.
    pub state: String,
}

/// `DoctorReplyContainerPool`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyContainerPool {
    /// `budgetCPU`.
    #[serde(rename = "budgetCPU")]
    pub budget_cpu: i64,
    /// `budgetMemoryGB`.
    #[serde(rename = "budgetMemoryGB")]
    pub budget_memory_gb: i64,
    /// `cpus`.
    pub cpus: i64,
    /// `docker`.
    pub docker: bool,
    /// `fits`.
    pub fits: bool,
    /// `image`.
    pub image: String,
    /// `imageFound`.
    #[serde(rename = "imageFound")]
    pub image_found: bool,
    /// `max`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max: Option<i64>,
    /// `memoryGB`.
    #[serde(rename = "memoryGB")]
    pub memory_gb: i64,
    /// `name`.
    pub name: String,
    /// `platform`.
    pub platform: String,
}

/// `DoctorReplyDiskPressure`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyDiskPressure {
    /// `freeGB`.
    #[serde(rename = "freeGB")]
    pub free_gb: i64,
    /// `instanceDiskGB`.
    #[serde(rename = "instanceDiskGB")]
    pub instance_disk_gb: i64,
    /// `reserveGB`.
    #[serde(rename = "reserveGB")]
    pub reserve_gb: i64,
    /// `runtime`.
    pub runtime: String,
}

/// `DoctorReplyDocker`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyDocker {
    /// `fix`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fix: Option<String>,
    /// `image`.
    pub image: String,
    /// `imageArchitecture`.
    #[serde(rename = "imageArchitecture", skip_serializing_if = "Option::is_none")]
    pub image_architecture: Option<String>,
    /// `imageFound`.
    #[serde(rename = "imageFound")]
    pub image_found: bool,
    /// `note`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub note: Option<String>,
    /// `ok`.
    pub ok: bool,
    /// `platform`.
    pub platform: String,
    /// `runtimeSandbox`.
    #[serde(rename = "runtimeSandbox", skip_serializing_if = "Option::is_none")]
    pub runtime_sandbox: Option<String>,
    /// `sandboxFound`.
    #[serde(rename = "sandboxFound", skip_serializing_if = "Option::is_none")]
    pub sandbox_found: Option<bool>,
    /// `state`.
    pub state: String,
    /// `versions`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub versions: Option<DoctorReplyDockerVersions>,
}

/// `DoctorReplyDockerAvailability`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyDockerAvailability {
    /// `installed`.
    pub installed: bool,
    /// `reason`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub reason: Option<String>,
    /// `supported`.
    pub supported: bool,
}

/// `DoctorReplyDockerVersions`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyDockerVersions {
    /// `desktop`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub desktop: Option<String>,
    /// `runc`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runc: Option<String>,
}

/// `DoctorReplyHost`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyHost {
    /// `arm64`.
    pub arm64: bool,
    /// `freeDiskGB`.
    #[serde(rename = "freeDiskGB")]
    pub free_disk_gb: i64,
    /// `logicalCores`.
    #[serde(rename = "logicalCores")]
    pub logical_cores: i64,
    /// `memoryGB`.
    #[serde(rename = "memoryGB")]
    pub memory_gb: i64,
}

/// `DoctorReplyHostRuntime`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyHostRuntime {
    /// `fix`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fix: Option<String>,
    /// `ok`.
    pub ok: bool,
    /// `routes`.
    pub routes: Vec<String>,
    /// `state`.
    pub state: String,
    /// `warning`.
    pub warning: String,
}

/// `DoctorReplyImagePrune`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyImagePrune {
    /// `command`.
    pub command: String,
    /// `count`.
    pub count: i64,
    /// `reclaimGB`.
    #[serde(rename = "reclaimGB", skip_serializing_if = "Option::is_none")]
    pub reclaim_gb: Option<i64>,
}

/// `DoctorReplyInstall`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyInstall {
    /// `missingDaemonBinary`.
    #[serde(rename = "missingDaemonBinary", skip_serializing_if = "Option::is_none")]
    pub missing_daemon_binary: Option<String>,
    /// `path`.
    pub path: String,
    /// `pathCopies`.
    #[serde(rename = "pathCopies", skip_serializing_if = "Option::is_none")]
    pub path_copies: Option<Vec<String>>,
    /// `source`.
    pub source: String,
    /// `version`.
    pub version: String,
    /// `warnings`.
    pub warnings: Vec<String>,
}

/// `DoctorReplySandbox`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplySandbox {
    /// `checks`.
    pub checks: Vec<IsolationEngineCheck>,
    /// `fix`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fix: Option<String>,
    /// `hostWouldBlock`.
    #[serde(rename = "hostWouldBlock")]
    pub host_would_block: Vec<String>,
    /// `ok`.
    pub ok: bool,
    /// `required`.
    pub required: bool,
}

/// `DoctorReplySandboxUser`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplySandboxUser {
    /// `required`.
    pub required: bool,
    /// `status`.
    pub status: IsolationUsers,
}

/// `DoctorReplySecurity`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplySecurity {
    /// `insecureHTTPAccounts`.
    #[serde(rename = "insecureHTTPAccounts")]
    pub insecure_http_accounts: Vec<String>,
    /// `isolation`.
    pub isolation: DoctorReplySecurityIsolation,
    /// `ok`.
    pub ok: bool,
    /// `refusedAccounts`.
    #[serde(rename = "refusedAccounts")]
    pub refused_accounts: Vec<String>,
    /// `sharedCacheWritable`.
    #[serde(rename = "sharedCacheWritable", skip_serializing_if = "Option::is_none")]
    pub shared_cache_writable: Option<bool>,
    /// `softnetEnabled`.
    #[serde(rename = "softnetEnabled", skip_serializing_if = "Option::is_none")]
    pub softnet_enabled: Option<bool>,
    /// `softnetInstalled`.
    #[serde(rename = "softnetInstalled", skip_serializing_if = "Option::is_none")]
    pub softnet_installed: Option<bool>,
    /// `softnetRequired`.
    #[serde(rename = "softnetRequired", skip_serializing_if = "Option::is_none")]
    pub softnet_required: Option<bool>,
    /// `warnings`.
    pub warnings: Vec<String>,
}

/// `DoctorReplySecurityIsolation`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplySecurityIsolation {
    /// `fleetMode`.
    #[serde(rename = "fleetMode", skip_serializing_if = "Option::is_none")]
    pub fleet_mode: Option<String>,
    /// `overrides`.
    pub overrides: BTreeMap<String, String>,
    /// `runnerSandbox`.
    #[serde(rename = "runnerSandbox")]
    pub runner_sandbox: bool,
    /// `sharedGuestsWithoutRunnerUsers`.
    #[serde(rename = "sharedGuestsWithoutRunnerUsers", skip_serializing_if = "Option::is_none")]
    pub shared_guests_without_runner_users: Option<Vec<String>>,
    /// `unisolated`.
    pub unisolated: Vec<String>,
    /// `untrustedDefault`.
    #[serde(rename = "untrustedDefault")]
    pub untrusted_default: String,
}

/// `DoctorReplyStorage`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyStorage {
    /// `ok`.
    pub ok: bool,
    /// `paths`.
    pub paths: Vec<DoctorReplyStoragePath>,
}

/// `DoctorReplyStoragePath`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyStoragePath {
    /// `fix`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fix: Option<String>,
    /// `key`.
    pub key: String,
    /// `mountPoint`.
    #[serde(rename = "mountPoint", skip_serializing_if = "Option::is_none")]
    pub mount_point: Option<String>,
    /// `ok`.
    pub ok: bool,
    /// `path`.
    pub path: String,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
}

/// `DoctorReplyTart`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyTart {
    /// `ok`.
    pub ok: bool,
    /// `reason`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub reason: Option<String>,
    /// `repairCommands`.
    #[serde(rename = "repairCommands")]
    pub repair_commands: Vec<String>,
    /// `state`.
    pub state: String,
}

/// `DoctorReplyTartBaseImage`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyTartBaseImage {
    /// `fix`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fix: Option<String>,
    /// `ok`.
    pub ok: bool,
    /// `pinned`.
    pub pinned: bool,
    /// `reference`.
    pub reference: String,
    /// `state`.
    pub state: String,
    /// `warning`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub warning: Option<String>,
}

/// `DoctorReplyTokenCheck`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyTokenCheck {
    /// `account`.
    pub account: String,
    /// `fix`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fix: Option<String>,
    /// `forge`.
    pub forge: String,
    /// `message`.
    pub message: String,
    /// `ok`.
    pub ok: bool,
}

/// `DoctorReplyToolchainCache`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct DoctorReplyToolchainCache {
    /// `root`.
    pub root: String,
    /// `sharedWithRunners`.
    #[serde(rename = "sharedWithRunners")]
    pub shared_with_runners: bool,
    /// `totalBytes`.
    #[serde(rename = "totalBytes")]
    pub total_bytes: i64,
}

/// `DoctorRequest`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct DoctorRequest {
    /// `checkTokens`.
    #[serde(rename = "checkTokens", skip_serializing_if = "Option::is_none")]
    pub check_tokens: Option<bool>,
}

/// `ETAConfidence`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum EtaConfidence {
    /// `low`.
    Low,
    /// `medium`.
    Medium,
    /// `high`.
    High,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl EtaConfidence {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Low, Self::Medium, Self::High];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Low => "low",
            Self::Medium => "medium",
            Self::High => "high",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for EtaConfidence {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "low" => Self::Low,
            "medium" => Self::Medium,
            "high" => Self::High,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<EtaConfidence> for String {
    fn from(value: EtaConfidence) -> Self {
        value.as_str().to_owned()
    }
}

/// `ETARebuildReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct EtaRebuildReply {
    /// `enabled`.
    pub enabled: bool,
    /// `rebuilt`.
    pub rebuilt: bool,
}

/// `ETAStatus`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct EtaStatus {
    /// `enabled`.
    pub enabled: bool,
    /// `lookbackDays`.
    #[serde(rename = "lookbackDays", skip_serializing_if = "Option::is_none")]
    pub lookback_days: Option<i64>,
    /// `minSamples`.
    #[serde(rename = "minSamples", skip_serializing_if = "Option::is_none")]
    pub min_samples: Option<i64>,
    /// `queueClear`.
    #[serde(rename = "queueClear", skip_serializing_if = "Option::is_none")]
    pub queue_clear: Option<QueueClearEta>,
    /// `runningJobEstimates`.
    #[serde(rename = "runningJobEstimates", skip_serializing_if = "Option::is_none")]
    pub running_job_estimates: Option<Vec<RunningJobEta>>,
    /// `samples`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub samples: Option<i64>,
    /// `storeBuilt`.
    #[serde(rename = "storeBuilt")]
    pub store_built: bool,
}

/// `ETAStoreRequest`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct EtaStoreRequest {}

/// `FleetJobsReportEntry`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct FleetJobsReportEntry {
    /// `enqueuedAt`.
    #[serde(rename = "enqueuedAt", skip_serializing_if = "Option::is_none")]
    pub enqueued_at: Option<ReferenceDate>,
    /// `forge`.
    pub forge: String,
    /// `id`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub id: Option<String>,
    /// `image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<String>,
    /// `name`.
    pub name: String,
    /// `pinned`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pinned: Option<bool>,
    /// `pool`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pool: Option<String>,
    /// `position`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub position: Option<i64>,
    /// `repo`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repo: Option<String>,
    /// `runner`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runner: Option<String>,
    /// `startedAt`.
    #[serde(rename = "startedAt", skip_serializing_if = "Option::is_none")]
    pub started_at: Option<ReferenceDate>,
    /// `unservable`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub unservable: Option<String>,
    /// `vm`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub vm: Option<String>,
}

/// `FleetStatus`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct FleetStatus {
    /// `alerts`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub alerts: Option<Vec<FleetStatusAlert>>,
    /// `autoResume`.
    #[serde(rename = "autoResume", skip_serializing_if = "Option::is_none")]
    pub auto_resume: Option<bool>,
    /// `capacityByRuntime`.
    #[serde(rename = "capacityByRuntime", skip_serializing_if = "Option::is_none")]
    pub capacity_by_runtime: Option<BTreeMap<String, String>>,
    /// `capacityCap`.
    #[serde(rename = "capacityCap")]
    pub capacity_cap: i64,
    /// `configChanged`.
    #[serde(rename = "configChanged", skip_serializing_if = "Option::is_none")]
    pub config_changed: Option<bool>,
    /// `currentPollInterval`.
    #[serde(rename = "currentPollInterval", skip_serializing_if = "Option::is_none")]
    pub current_poll_interval: Option<i64>,
    /// `desired`.
    pub desired: i64,
    /// `diskPressureNotice`.
    #[serde(rename = "diskPressureNotice", skip_serializing_if = "Option::is_none")]
    pub disk_pressure_notice: Option<String>,
    /// `draining`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub draining: Option<bool>,
    /// `forges`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub forges: Option<Vec<AttachedForge>>,
    /// `healing`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub healing: Option<HealingSnapshot>,
    /// `host`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub host: Option<HostUsage>,
    /// `imageNotice`.
    #[serde(rename = "imageNotice", skip_serializing_if = "Option::is_none")]
    pub image_notice: Option<String>,
    /// `jobCapacity`.
    #[serde(rename = "jobCapacity")]
    pub job_capacity: i64,
    /// `lastError`.
    #[serde(rename = "lastError", skip_serializing_if = "Option::is_none")]
    pub last_error: Option<String>,
    /// `machineJob`.
    #[serde(rename = "machineJob", skip_serializing_if = "Option::is_none")]
    pub machine_job: Option<MachineJobKind>,
    /// `paused`.
    pub paused: bool,
    /// `pollInterval`.
    #[serde(rename = "pollInterval", skip_serializing_if = "Option::is_none")]
    pub poll_interval: Option<i64>,
    /// `pollSlowdown`.
    #[serde(rename = "pollSlowdown", skip_serializing_if = "Option::is_none")]
    pub poll_slowdown: Option<String>,
    /// `queueByForge`.
    #[serde(rename = "queueByForge", skip_serializing_if = "Option::is_none")]
    pub queue_by_forge: Option<BTreeMap<String, i64>>,
    /// `queueByRepo`.
    #[serde(rename = "queueByRepo", skip_serializing_if = "Option::is_none")]
    pub queue_by_repo: Option<BTreeMap<String, i64>>,
    /// `queueDepth`.
    #[serde(rename = "queueDepth")]
    pub queue_depth: i64,
    /// `queuePolledAt`.
    #[serde(rename = "queuePolledAt", skip_serializing_if = "Option::is_none")]
    pub queue_polled_at: Option<ReferenceDate>,
    /// `queuedJobs`.
    #[serde(rename = "queuedJobs", skip_serializing_if = "Option::is_none")]
    pub queued_jobs: Option<Vec<FleetJobsReportEntry>>,
    /// `rateLimitResetAt`.
    #[serde(rename = "rateLimitResetAt", skip_serializing_if = "Option::is_none")]
    pub rate_limit_reset_at: Option<ReferenceDate>,
    /// `records`.
    pub records: Vec<VmRecord>,
    /// `running`.
    pub running: bool,
    /// `runningByRepo`.
    #[serde(rename = "runningByRepo", skip_serializing_if = "Option::is_none")]
    pub running_by_repo: Option<BTreeMap<String, i64>>,
    /// `runningTasks`.
    #[serde(rename = "runningTasks", skip_serializing_if = "Option::is_none")]
    pub running_tasks: Option<i64>,
    /// `runtime`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runtime: Option<String>,
    /// `startRetryAt`.
    #[serde(rename = "startRetryAt", skip_serializing_if = "Option::is_none")]
    pub start_retry_at: Option<ReferenceDate>,
    /// `updatedAt`.
    #[serde(rename = "updatedAt")]
    pub updated_at: ReferenceDate,
}

/// `FleetStatusAlert`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct FleetStatusAlert {
    /// `message`.
    pub message: String,
    /// `source`.
    pub source: String,
}

/// `ForgeID`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ForgeId {
    /// `github`.
    Github,
    /// `gitlab`.
    Gitlab,
    /// `gitea`.
    Gitea,
    /// `forgejo`.
    Forgejo,
    /// `buildkite`.
    Buildkite,
    /// `azuredevops`.
    Azuredevops,
    /// `bitbucket`.
    Bitbucket,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ForgeId {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::Github,
        Self::Gitlab,
        Self::Gitea,
        Self::Forgejo,
        Self::Buildkite,
        Self::Azuredevops,
        Self::Bitbucket,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Github => "github",
            Self::Gitlab => "gitlab",
            Self::Gitea => "gitea",
            Self::Forgejo => "forgejo",
            Self::Buildkite => "buildkite",
            Self::Azuredevops => "azuredevops",
            Self::Bitbucket => "bitbucket",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ForgeId {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "github" => Self::Github,
            "gitlab" => Self::Gitlab,
            "gitea" => Self::Gitea,
            "forgejo" => Self::Forgejo,
            "buildkite" => Self::Buildkite,
            "azuredevops" => Self::Azuredevops,
            "bitbucket" => Self::Bitbucket,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ForgeId> for String {
    fn from(value: ForgeId) -> Self {
        value.as_str().to_owned()
    }
}

/// `ForgeJobsRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ForgeJobsRequest {
    /// `forge`.
    pub forge: ForgeId,
}

/// `ForgeProbeCheck`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ForgeProbeCheck {
    /// `message`.
    pub message: String,
    /// `ok`.
    pub ok: bool,
}

/// `ForgeProbeCode`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ForgeProbeCode {
    /// `insecure_address`.
    InsecureAddress,
    /// `missing_permission`.
    MissingPermission,
    /// `no_token`.
    NoToken,
    /// `not_found`.
    NotFound,
    /// `other`.
    Other,
    /// `rate_limited`.
    RateLimited,
    /// `server_error`.
    ServerError,
    /// `token_refused`.
    TokenRefused,
    /// `unreachable`.
    Unreachable,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ForgeProbeCode {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::InsecureAddress,
        Self::MissingPermission,
        Self::NoToken,
        Self::NotFound,
        Self::Other,
        Self::RateLimited,
        Self::ServerError,
        Self::TokenRefused,
        Self::Unreachable,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::InsecureAddress => "insecure_address",
            Self::MissingPermission => "missing_permission",
            Self::NoToken => "no_token",
            Self::NotFound => "not_found",
            Self::Other => "other",
            Self::RateLimited => "rate_limited",
            Self::ServerError => "server_error",
            Self::TokenRefused => "token_refused",
            Self::Unreachable => "unreachable",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ForgeProbeCode {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "insecure_address" => Self::InsecureAddress,
            "missing_permission" => Self::MissingPermission,
            "no_token" => Self::NoToken,
            "not_found" => Self::NotFound,
            "other" => Self::Other,
            "rate_limited" => Self::RateLimited,
            "server_error" => Self::ServerError,
            "token_refused" => Self::TokenRefused,
            "unreachable" => Self::Unreachable,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ForgeProbeCode> for String {
    fn from(value: ForgeProbeCode) -> Self {
        value.as_str().to_owned()
    }
}

/// `ForgeProbeReply`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ForgeProbeReply {
    /// `check`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub check: Option<ForgeProbeCheck>,
    /// `code`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub code: Option<ForgeProbeCode>,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `repositories`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repositories: Option<Vec<String>>,
    /// `strictRefusal`.
    #[serde(rename = "strictRefusal", skip_serializing_if = "Option::is_none")]
    pub strict_refusal: Option<String>,
    /// `visible`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub visible: Option<i64>,
}

/// `ForgeProbeRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ForgeProbeRequest {
    /// `allowInsecureHTTP`.
    #[serde(rename = "allowInsecureHTTP", skip_serializing_if = "Option::is_none")]
    pub allow_insecure_http: Option<bool>,
    /// `forge`.
    pub forge: ForgeId,
    /// `instance`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub instance: Option<String>,
    /// `name`.
    pub name: String,
    /// `scope`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub scope: Option<String>,
    /// `token`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub token: Option<SecretText>,
}

/// `ForgejoTokenReplaceRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ForgejoTokenReplaceRequest {
    /// `token`.
    pub token: SecretText,
}

/// `GiteaTokenReplaceRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct GiteaTokenReplaceRequest {
    /// `token`.
    pub token: SecretText,
}

/// `HealingEvent`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct HealingEvent {
    /// `createdAt`.
    #[serde(rename = "createdAt")]
    pub created_at: ReferenceDate,
    /// `detail`.
    pub detail: String,
    /// `explanation`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub explanation: Option<String>,
    /// `id`.
    pub id: String,
    /// `outcome`.
    pub outcome: HealingEventOutcome,
    /// `remediation`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub remediation: Option<Remediation>,
    /// `signal`.
    pub signal: HealingSignal,
    /// `source`.
    pub source: HealingEventSource,
    /// `updatedAt`.
    #[serde(rename = "updatedAt")]
    pub updated_at: ReferenceDate,
}

/// `HealingEventOutcome`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum HealingEventOutcome {
    /// `pending`.
    Pending,
    /// `running`.
    Running,
    /// `succeeded`.
    Succeeded,
    /// `failed`.
    Failed,
    /// `surfaced`.
    Surfaced,
    /// `dismissed`.
    Dismissed,
    /// `resolved`.
    Resolved,
    /// `expired`.
    Expired,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl HealingEventOutcome {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::Pending,
        Self::Running,
        Self::Succeeded,
        Self::Failed,
        Self::Surfaced,
        Self::Dismissed,
        Self::Resolved,
        Self::Expired,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Pending => "pending",
            Self::Running => "running",
            Self::Succeeded => "succeeded",
            Self::Failed => "failed",
            Self::Surfaced => "surfaced",
            Self::Dismissed => "dismissed",
            Self::Resolved => "resolved",
            Self::Expired => "expired",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for HealingEventOutcome {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "pending" => Self::Pending,
            "running" => Self::Running,
            "succeeded" => Self::Succeeded,
            "failed" => Self::Failed,
            "surfaced" => Self::Surfaced,
            "dismissed" => Self::Dismissed,
            "resolved" => Self::Resolved,
            "expired" => Self::Expired,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<HealingEventOutcome> for String {
    fn from(value: HealingEventOutcome) -> Self {
        value.as_str().to_owned()
    }
}

/// `HealingEventRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct HealingEventRequest {
    /// `id`.
    pub id: String,
}

/// `HealingEventSource`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum HealingEventSource {
    /// `playbook`.
    Playbook,
    /// `advisor`.
    Advisor,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl HealingEventSource {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Playbook, Self::Advisor];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Playbook => "playbook",
            Self::Advisor => "advisor",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for HealingEventSource {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "playbook" => Self::Playbook,
            "advisor" => Self::Advisor,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<HealingEventSource> for String {
    fn from(value: HealingEventSource) -> Self {
        value.as_str().to_owned()
    }
}

/// `HealingSignal`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct HealingSignal {
    /// `detail`.
    pub detail: String,
    /// `evidence`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub evidence: Option<HealingSignalEvidence>,
    /// `kind`.
    pub kind: HealingSignalKind,
    /// `setupAction`.
    #[serde(rename = "setupAction", skip_serializing_if = "Option::is_none")]
    pub setup_action: Option<String>,
    /// `subject`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub subject: Option<String>,
}

/// `HealingSignalEvidence`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum HealingSignalEvidence {
    /// `instance_stopped`.
    InstanceStopped,
    /// `runtime_missing`.
    RuntimeMissing,
    /// `runtime_broken`.
    RuntimeBroken,
    /// `container_system_stopped`.
    ContainerSystemStopped,
    /// `tart_killed_on_launch`.
    TartKilledOnLaunch,
    /// `tart_broken`.
    TartBroken,
    /// `auth_rejected`.
    AuthRejected,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl HealingSignalEvidence {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::InstanceStopped,
        Self::RuntimeMissing,
        Self::RuntimeBroken,
        Self::ContainerSystemStopped,
        Self::TartKilledOnLaunch,
        Self::TartBroken,
        Self::AuthRejected,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::InstanceStopped => "instance_stopped",
            Self::RuntimeMissing => "runtime_missing",
            Self::RuntimeBroken => "runtime_broken",
            Self::ContainerSystemStopped => "container_system_stopped",
            Self::TartKilledOnLaunch => "tart_killed_on_launch",
            Self::TartBroken => "tart_broken",
            Self::AuthRejected => "auth_rejected",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for HealingSignalEvidence {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "instance_stopped" => Self::InstanceStopped,
            "runtime_missing" => Self::RuntimeMissing,
            "runtime_broken" => Self::RuntimeBroken,
            "container_system_stopped" => Self::ContainerSystemStopped,
            "tart_killed_on_launch" => Self::TartKilledOnLaunch,
            "tart_broken" => Self::TartBroken,
            "auth_rejected" => Self::AuthRejected,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<HealingSignalEvidence> for String {
    fn from(value: HealingSignalEvidence) -> Self {
        value.as_str().to_owned()
    }
}

/// `HealingSignalKind`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum HealingSignalKind {
    /// `instance_gone`.
    InstanceGone,
    /// `teardown_stuck`.
    TeardownStuck,
    /// `disk_pressure`.
    DiskPressure,
    /// `spawn_failures`.
    SpawnFailures,
    /// `account_detached`.
    AccountDetached,
    /// `credentials`.
    Credentials,
    /// `queue_unreadable`.
    QueueUnreadable,
    /// `reconcile_failing`.
    ReconcileFailing,
    /// `setup_check`.
    SetupCheck,
    /// `image_stale`.
    ImageStale,
    /// `host_pressure`.
    HostPressure,
    /// `fleet_idle`.
    FleetIdle,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl HealingSignalKind {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::InstanceGone,
        Self::TeardownStuck,
        Self::DiskPressure,
        Self::SpawnFailures,
        Self::AccountDetached,
        Self::Credentials,
        Self::QueueUnreadable,
        Self::ReconcileFailing,
        Self::SetupCheck,
        Self::ImageStale,
        Self::HostPressure,
        Self::FleetIdle,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::InstanceGone => "instance_gone",
            Self::TeardownStuck => "teardown_stuck",
            Self::DiskPressure => "disk_pressure",
            Self::SpawnFailures => "spawn_failures",
            Self::AccountDetached => "account_detached",
            Self::Credentials => "credentials",
            Self::QueueUnreadable => "queue_unreadable",
            Self::ReconcileFailing => "reconcile_failing",
            Self::SetupCheck => "setup_check",
            Self::ImageStale => "image_stale",
            Self::HostPressure => "host_pressure",
            Self::FleetIdle => "fleet_idle",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for HealingSignalKind {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "instance_gone" => Self::InstanceGone,
            "teardown_stuck" => Self::TeardownStuck,
            "disk_pressure" => Self::DiskPressure,
            "spawn_failures" => Self::SpawnFailures,
            "account_detached" => Self::AccountDetached,
            "credentials" => Self::Credentials,
            "queue_unreadable" => Self::QueueUnreadable,
            "reconcile_failing" => Self::ReconcileFailing,
            "setup_check" => Self::SetupCheck,
            "image_stale" => Self::ImageStale,
            "host_pressure" => Self::HostPressure,
            "fleet_idle" => Self::FleetIdle,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<HealingSignalKind> for String {
    fn from(value: HealingSignalKind) -> Self {
        value.as_str().to_owned()
    }
}

/// `HealingSnapshot`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct HealingSnapshot {
    /// `advisor`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub advisor: Option<String>,
    /// `automatic`.
    pub automatic: bool,
    /// `enabled`.
    pub enabled: bool,
    /// `events`.
    pub events: Vec<HealingEvent>,
}

/// `HostInfoReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct HostInfoReply {
    /// `chip`.
    pub chip: String,
    /// `cpus`.
    pub cpus: i64,
    /// `daemonVersion`.
    #[serde(rename = "daemonVersion")]
    pub daemon_version: String,
    /// `memoryGB`.
    #[serde(rename = "memoryGB")]
    pub memory_gb: i64,
    /// `name`.
    pub name: String,
    /// `runtimes`.
    pub runtimes: Vec<RuntimeId>,
    /// `setupComplete`.
    #[serde(rename = "setupComplete")]
    pub setup_complete: bool,
    /// `setupProblem`.
    #[serde(rename = "setupProblem", skip_serializing_if = "Option::is_none")]
    pub setup_problem: Option<SetupProblem>,
    /// `system`.
    pub system: HostInfoReplySystem,
}

/// `HostInfoReplySystem`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum HostInfoReplySystem {
    /// `linux`.
    Linux,
    /// `macos`.
    Macos,
    /// `windows`.
    Windows,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl HostInfoReplySystem {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Linux, Self::Macos, Self::Windows];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Linux => "linux",
            Self::Macos => "macos",
            Self::Windows => "windows",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for HostInfoReplySystem {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "linux" => Self::Linux,
            "macos" => Self::Macos,
            "windows" => Self::Windows,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<HostInfoReplySystem> for String {
    fn from(value: HostInfoReplySystem) -> Self {
        value.as_str().to_owned()
    }
}

/// `HostUsage`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct HostUsage {
    /// `cpuPercent`.
    #[serde(rename = "cpuPercent", skip_serializing_if = "Option::is_none")]
    pub cpu_percent: Option<f64>,
    /// `memoryTotalGB`.
    #[serde(rename = "memoryTotalGB")]
    pub memory_total_gb: f64,
    /// `memoryUsedGB`.
    #[serde(rename = "memoryUsedGB")]
    pub memory_used_gb: f64,
}

/// `InstallChoice`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct InstallChoice {
    /// `command`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub command: Option<String>,
    /// `detail`.
    pub detail: String,
    /// `id`.
    pub id: String,
    /// `manualURL`.
    #[serde(rename = "manualURL", skip_serializing_if = "Option::is_none")]
    pub manual_url: Option<String>,
    /// `method`.
    pub method: String,
    /// `needsHomebrew`.
    #[serde(rename = "needsHomebrew")]
    pub needs_homebrew: bool,
    /// `needsTerminal`.
    #[serde(rename = "needsTerminal")]
    pub needs_terminal: bool,
    /// `title`.
    pub title: String,
}

/// `IsolationEngineCheck`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct IsolationEngineCheck {
    /// `detail`.
    pub detail: String,
    /// `minimum`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub minimum: Option<String>,
    /// `name`.
    pub name: String,
    /// `ok`.
    pub ok: bool,
}

/// `IsolationProfile`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct IsolationProfile {
    /// `hosts`.
    pub hosts: Vec<String>,
    /// `name`.
    pub name: String,
    /// `opensSharedTemp`.
    #[serde(rename = "opensSharedTemp")]
    pub opens_shared_temp: bool,
    /// `unreadable`.
    pub unreadable: Vec<String>,
    /// `writable`.
    pub writable: Vec<String>,
}

/// `IsolationRefusalCode`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum IsolationRefusalCode {
    /// `privateServer`.
    PrivateServer,
    /// `sharedVirtualMachine`.
    SharedVirtualMachine,
    /// `noOneJobLimit`.
    NoOneJobLimit,
    /// `outsideRunner`.
    OutsideRunner,
    /// `widenedContainer`.
    WidenedContainer,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl IsolationRefusalCode {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::PrivateServer,
        Self::SharedVirtualMachine,
        Self::NoOneJobLimit,
        Self::OutsideRunner,
        Self::WidenedContainer,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::PrivateServer => "privateServer",
            Self::SharedVirtualMachine => "sharedVirtualMachine",
            Self::NoOneJobLimit => "noOneJobLimit",
            Self::OutsideRunner => "outsideRunner",
            Self::WidenedContainer => "widenedContainer",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for IsolationRefusalCode {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "privateServer" => Self::PrivateServer,
            "sharedVirtualMachine" => Self::SharedVirtualMachine,
            "noOneJobLimit" => Self::NoOneJobLimit,
            "outsideRunner" => Self::OutsideRunner,
            "widenedContainer" => Self::WidenedContainer,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<IsolationRefusalCode> for String {
    fn from(value: IsolationRefusalCode) -> Self {
        value.as_str().to_owned()
    }
}

/// `IsolationRefusedAccount`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct IsolationRefusedAccount {
    /// `code`.
    pub code: IsolationRefusalCode,
    /// `name`.
    pub name: String,
    /// `reason`.
    pub reason: String,
}

/// `IsolationStatusReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct IsolationStatusReply {
    /// `accountRefusals`.
    #[serde(rename = "accountRefusals", skip_serializing_if = "Option::is_none")]
    pub account_refusals: Option<Vec<IsolationRefusedAccount>>,
    /// `engine`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub engine: Option<Vec<IsolationEngineCheck>>,
    /// `engineInstallCommand`.
    #[serde(rename = "engineInstallCommand", skip_serializing_if = "Option::is_none")]
    pub engine_install_command: Option<String>,
    /// `gvisorInstalled`.
    #[serde(rename = "gvisorInstalled", skip_serializing_if = "Option::is_none")]
    pub gvisor_installed: Option<bool>,
    /// `ownUserAllowed`.
    #[serde(rename = "ownUserAllowed", skip_serializing_if = "Option::is_none")]
    pub own_user_allowed: Option<bool>,
    /// `profiles`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub profiles: Option<Vec<IsolationProfile>>,
    /// `refusedAccounts`.
    #[serde(rename = "refusedAccounts")]
    pub refused_accounts: Vec<String>,
    /// `users`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub users: Option<IsolationUsers>,
}

/// `IsolationUser`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct IsolationUser {
    /// `busy`.
    pub busy: bool,
    /// `name`.
    pub name: String,
    /// `uid`.
    pub uid: i64,
}

/// `IsolationUsers`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct IsolationUsers {
    /// `fix`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fix: Option<String>,
    /// `installed`.
    pub installed: bool,
    /// `ok`.
    pub ok: bool,
    /// `perTaskUsers`.
    #[serde(rename = "perTaskUsers", skip_serializing_if = "Option::is_none")]
    pub per_task_users: Option<bool>,
    /// `problems`.
    pub problems: Vec<String>,
    /// `toolProblems`.
    #[serde(rename = "toolProblems")]
    pub tool_problems: Vec<String>,
    /// `users`.
    pub users: Vec<IsolationUser>,
}

/// `JobCancelRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct JobCancelRequest {
    /// `id`.
    pub id: String,
}

/// `JobStartReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct JobStartReply {
    /// `id`.
    pub id: String,
}

/// `JobStartRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct JobStartRequest {
    /// `arguments`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub arguments: Option<Vec<String>>,
    /// `confirmation`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub confirmation: Option<String>,
    /// `fast`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fast: Option<bool>,
    /// `image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<String>,
    /// `job`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub job: Option<String>,
    /// `kind`.
    pub kind: MachineJobKind,
    /// `method`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub method: Option<String>,
    /// `part`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub part: Option<SandboxPart>,
    /// `path`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub path: Option<String>,
    /// `repository`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repository: Option<String>,
    /// `runtime`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runtime: Option<RuntimeId>,
    /// `save`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub save: Option<LibrarySaveRequest>,
    /// `scope`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub scope: Option<String>,
    /// `timeoutSeconds`.
    #[serde(rename = "timeoutSeconds", skip_serializing_if = "Option::is_none")]
    pub timeout_seconds: Option<i64>,
    /// `use`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub r#use: Option<LibraryUseRequest>,
    /// `video`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub video: Option<String>,
}

/// `JobStatusReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct JobStatusReply {
    /// `command`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub command: Option<String>,
    /// `droppedLines`.
    #[serde(rename = "droppedLines")]
    pub dropped_lines: i64,
    /// `endedAt`.
    #[serde(rename = "endedAt", skip_serializing_if = "Option::is_none")]
    pub ended_at: Option<Iso8601Date>,
    /// `id`.
    pub id: String,
    /// `image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<String>,
    /// `kind`.
    pub kind: MachineJobKind,
    /// `library`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub library: Option<LibraryJobStatus>,
    /// `lines`.
    pub lines: Vec<String>,
    /// `nextLine`.
    #[serde(rename = "nextLine")]
    pub next_line: i64,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `runtime`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runtime: Option<RuntimeId>,
    /// `startedAt`.
    #[serde(rename = "startedAt")]
    pub started_at: Iso8601Date,
    /// `state`.
    pub state: MachineJobState,
    /// `workflow`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub workflow: Option<WorkflowTestStatus>,
}

/// `JobStatusRequest`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct JobStatusRequest {
    /// `afterLine`.
    #[serde(rename = "afterLine", skip_serializing_if = "Option::is_none")]
    pub after_line: Option<i64>,
    /// `id`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub id: Option<String>,
}

/// `LibraryAccount`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryAccount {
    /// `name`.
    pub name: String,
    /// `workspaces`.
    pub workspaces: Vec<LibraryWorkspace>,
}

/// `LibraryChange`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum LibraryChange {
    /// `add`.
    Add,
    /// `replace`.
    Replace,
    /// `keep`.
    Keep,
    /// `by_hand`.
    ByHand,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl LibraryChange {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Add, Self::Replace, Self::Keep, Self::ByHand];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Add => "add",
            Self::Replace => "replace",
            Self::Keep => "keep",
            Self::ByHand => "by_hand",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for LibraryChange {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "add" => Self::Add,
            "replace" => Self::Replace,
            "keep" => Self::Keep,
            "by_hand" => Self::ByHand,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<LibraryChange> for String {
    fn from(value: LibraryChange) -> Self {
        value.as_str().to_owned()
    }
}

/// `LibraryDeleteRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryDeleteRequest {
    /// `imageOfVersion`.
    #[serde(rename = "imageOfVersion", skip_serializing_if = "Option::is_none")]
    pub image_of_version: Option<i64>,
    /// `name`.
    pub name: String,
    /// `workspace`.
    pub workspace: String,
}

/// `LibraryEvent`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryEvent {
    /// `action`.
    pub action: String,
    /// `at`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub at: Option<Iso8601Date>,
    /// `by`.
    pub by: String,
    /// `version`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub version: Option<i64>,
}

/// `LibraryFinishedImage`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryFinishedImage {
    /// `platform`.
    pub platform: String,
    /// `savedAt`.
    #[serde(rename = "savedAt", skip_serializing_if = "Option::is_none")]
    pub saved_at: Option<Iso8601Date>,
    /// `savedBy`.
    #[serde(rename = "savedBy")]
    pub saved_by: String,
    /// `sizeBytes`.
    #[serde(rename = "sizeBytes")]
    pub size_bytes: i64,
}

/// `LibraryGuest`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum LibraryGuest {
    /// `macos`.
    Macos,
    /// `linux`.
    Linux,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl LibraryGuest {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Macos, Self::Linux];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Macos => "macos",
            Self::Linux => "linux",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for LibraryGuest {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "macos" => Self::Macos,
            "linux" => Self::Linux,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<LibraryGuest> for String {
    fn from(value: LibraryGuest) -> Self {
        value.as_str().to_owned()
    }
}

/// `LibraryImageReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryImageReply {
    /// `activity`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub activity: Option<Vec<LibraryEvent>>,
    /// `content`.
    pub content: LibraryRecipeContent,
    /// `version`.
    pub version: LibraryVersion,
    /// `versions`.
    pub versions: Vec<LibraryVersion>,
}

/// `LibraryImageRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryImageRequest {
    /// `name`.
    pub name: String,
    /// `version`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub version: Option<i64>,
    /// `workspace`.
    pub workspace: String,
}

/// `LibraryImageSource`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryImageSource {
    /// `name`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    /// `runtime`.
    pub runtime: RuntimeId,
}

/// `LibraryJobStatus`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct LibraryJobStatus {
    /// `doneBytes`.
    #[serde(rename = "doneBytes", skip_serializing_if = "Option::is_none")]
    pub done_bytes: Option<i64>,
    /// `phase`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub phase: Option<LibraryPhase>,
    /// `refusal`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub refusal: Option<LibraryRefusal>,
    /// `totalBytes`.
    #[serde(rename = "totalBytes", skip_serializing_if = "Option::is_none")]
    pub total_bytes: Option<i64>,
    /// `version`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub version: Option<i64>,
}

/// `LibraryLocalImage`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryLocalImage {
    /// `guest`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub guest: Option<LibraryGuest>,
    /// `hasScript`.
    #[serde(rename = "hasScript")]
    pub has_script: bool,
    /// `name`.
    pub name: String,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `recipe`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub recipe: Option<String>,
    /// `source`.
    pub source: LibraryImageSource,
    /// `state`.
    pub state: LibraryRecipeState,
    /// `tools`.
    pub tools: i64,
    /// `version`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub version: Option<i64>,
}

/// `LibraryPhase`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum LibraryPhase {
    /// `reading`.
    Reading,
    /// `checking`.
    Checking,
    /// `uploading`.
    Uploading,
    /// `downloading`.
    Downloading,
    /// `loading`.
    Loading,
    /// `building`.
    Building,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl LibraryPhase {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::Reading,
        Self::Checking,
        Self::Uploading,
        Self::Downloading,
        Self::Loading,
        Self::Building,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Reading => "reading",
            Self::Checking => "checking",
            Self::Uploading => "uploading",
            Self::Downloading => "downloading",
            Self::Loading => "loading",
            Self::Building => "building",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for LibraryPhase {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "reading" => Self::Reading,
            "checking" => Self::Checking,
            "uploading" => Self::Uploading,
            "downloading" => Self::Downloading,
            "loading" => Self::Loading,
            "building" => Self::Building,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<LibraryPhase> for String {
    fn from(value: LibraryPhase) -> Self {
        value.as_str().to_owned()
    }
}

/// `LibraryRecipe`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryRecipe {
    /// `guest`.
    pub guest: LibraryGuest,
    /// `image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<LibraryFinishedImage>,
    /// `localVersion`.
    #[serde(rename = "localVersion", skip_serializing_if = "Option::is_none")]
    pub local_version: Option<i64>,
    /// `name`.
    pub name: String,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `runtime`.
    pub runtime: RuntimeId,
    /// `savedAt`.
    #[serde(rename = "savedAt", skip_serializing_if = "Option::is_none")]
    pub saved_at: Option<Iso8601Date>,
    /// `savedBy`.
    #[serde(rename = "savedBy")]
    pub saved_by: String,
    /// `state`.
    pub state: LibraryRecipeState,
    /// `version`.
    pub version: i64,
}

/// `LibraryRecipeContent`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryRecipeContent {
    /// `base`.
    pub base: String,
    /// `dockerInside`.
    #[serde(rename = "dockerInside")]
    pub docker_inside: bool,
    /// `guest`.
    pub guest: LibraryGuest,
    /// `isPinned`.
    #[serde(rename = "isPinned")]
    pub is_pinned: bool,
    /// `labels`.
    pub labels: Vec<String>,
    /// `platform`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub platform: Option<String>,
    /// `runtime`.
    pub runtime: RuntimeId,
    /// `script`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub script: Option<String>,
    /// `tools`.
    pub tools: Vec<String>,
}

/// `LibraryRecipeState`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum LibraryRecipeState {
    /// `absent`.
    Absent,
    /// `current`.
    Current,
    /// `outdated`.
    Outdated,
    /// `changed`.
    Changed,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl LibraryRecipeState {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Absent, Self::Current, Self::Outdated, Self::Changed];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Absent => "absent",
            Self::Current => "current",
            Self::Outdated => "outdated",
            Self::Changed => "changed",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for LibraryRecipeState {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "absent" => Self::Absent,
            "current" => Self::Current,
            "outdated" => Self::Outdated,
            "changed" => Self::Changed,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<LibraryRecipeState> for String {
    fn from(value: LibraryRecipeState) -> Self {
        value.as_str().to_owned()
    }
}

/// `LibraryRefusal`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryRefusal {
    /// `findings`.
    pub findings: Vec<String>,
    /// `latestVersion`.
    #[serde(rename = "latestVersion", skip_serializing_if = "Option::is_none")]
    pub latest_version: Option<i64>,
    /// `reason`.
    pub reason: LibraryRefusalReason,
}

/// `LibraryRefusalReason`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum LibraryRefusalReason {
    /// `secrets`.
    Secrets,
    /// `apple_software`.
    AppleSoftware,
    /// `conflict`.
    Conflict,
    /// `storage_full`.
    StorageFull,
    /// `changed`.
    Changed,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl LibraryRefusalReason {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::Secrets,
        Self::AppleSoftware,
        Self::Conflict,
        Self::StorageFull,
        Self::Changed,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Secrets => "secrets",
            Self::AppleSoftware => "apple_software",
            Self::Conflict => "conflict",
            Self::StorageFull => "storage_full",
            Self::Changed => "changed",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for LibraryRefusalReason {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "secrets" => Self::Secrets,
            "apple_software" => Self::AppleSoftware,
            "conflict" => Self::Conflict,
            "storage_full" => Self::StorageFull,
            "changed" => Self::Changed,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<LibraryRefusalReason> for String {
    fn from(value: LibraryRefusalReason) -> Self {
        value.as_str().to_owned()
    }
}

/// `LibraryReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryReply {
    /// `account`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub account: Option<LibraryAccount>,
    /// `images`.
    pub images: Vec<LibraryLocalImage>,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `recipes`.
    pub recipes: Vec<LibraryRecipe>,
    /// `server`.
    pub server: String,
    /// `signedIn`.
    #[serde(rename = "signedIn")]
    pub signed_in: bool,
    /// `usage`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub usage: Option<LibraryUsage>,
    /// `workspace`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub workspace: Option<String>,
}

/// `LibraryRequest`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct LibraryRequest {
    /// `workspace`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub workspace: Option<String>,
}

/// `LibrarySavePlanReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibrarySavePlanReply {
    /// `canUpload`.
    #[serde(rename = "canUpload")]
    pub can_upload: bool,
    /// `content`.
    pub content: LibraryRecipeContent,
    /// `image`.
    pub image: String,
    /// `notes`.
    pub notes: Vec<String>,
    /// `secrets`.
    pub secrets: Vec<String>,
}

/// `LibrarySavePlanRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibrarySavePlanRequest {
    /// `guest`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub guest: Option<LibraryGuest>,
    /// `source`.
    pub source: LibraryImageSource,
}

/// `LibrarySaveRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibrarySaveRequest {
    /// `allowSecrets`.
    #[serde(rename = "allowSecrets")]
    pub allow_secrets: bool,
    /// `force`.
    pub force: bool,
    /// `guest`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub guest: Option<LibraryGuest>,
    /// `name`.
    pub name: String,
    /// `source`.
    pub source: LibraryImageSource,
    /// `withImage`.
    #[serde(rename = "withImage")]
    pub with_image: bool,
    /// `workspace`.
    pub workspace: String,
}

/// `LibrarySignInReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibrarySignInReply {
    /// `code`.
    pub code: String,
    /// `page`.
    pub page: String,
    /// `seconds`.
    pub seconds: i64,
}

/// `LibrarySignInState`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum LibrarySignInState {
    /// `idle`.
    Idle,
    /// `waiting`.
    Waiting,
    /// `signed_in`.
    SignedIn,
    /// `failed`.
    Failed,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl LibrarySignInState {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Idle, Self::Waiting, Self::SignedIn, Self::Failed];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Idle => "idle",
            Self::Waiting => "waiting",
            Self::SignedIn => "signed_in",
            Self::Failed => "failed",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for LibrarySignInState {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "idle" => Self::Idle,
            "waiting" => Self::Waiting,
            "signed_in" => Self::SignedIn,
            "failed" => Self::Failed,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<LibrarySignInState> for String {
    fn from(value: LibrarySignInState) -> Self {
        value.as_str().to_owned()
    }
}

/// `LibrarySignInStatusReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibrarySignInStatusReply {
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `state`.
    pub state: LibrarySignInState,
}

/// `LibrarySignOutReply`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct LibrarySignOutReply {
    /// `warning`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub warning: Option<String>,
}

/// `LibraryUsage`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryUsage {
    /// `limitBytes`.
    #[serde(rename = "limitBytes")]
    pub limit_bytes: i64,
    /// `usedBytes`.
    #[serde(rename = "usedBytes")]
    pub used_bytes: i64,
}

/// `LibraryUsePlanReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryUsePlanReply {
    /// `config`.
    pub config: LibraryChange,
    /// `configFile`.
    #[serde(rename = "configFile")]
    pub config_file: String,
    /// `configText`.
    #[serde(rename = "configText", skip_serializing_if = "Option::is_none")]
    pub config_text: Option<String>,
    /// `confirmation`.
    pub confirmation: String,
    /// `content`.
    pub content: LibraryRecipeContent,
    /// `entry`.
    pub entry: String,
    /// `image`.
    pub image: String,
    /// `imageChange`.
    #[serde(rename = "imageChange", skip_serializing_if = "Option::is_none")]
    pub image_change: Option<LibraryChange>,
    /// `notes`.
    pub notes: Vec<String>,
    /// `script`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub script: Option<LibraryChange>,
    /// `scriptFile`.
    #[serde(rename = "scriptFile", skip_serializing_if = "Option::is_none")]
    pub script_file: Option<String>,
    /// `version`.
    pub version: LibraryVersion,
}

/// `LibraryUsePlanRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryUsePlanRequest {
    /// `download`.
    pub download: bool,
    /// `localName`.
    #[serde(rename = "localName", skip_serializing_if = "Option::is_none")]
    pub local_name: Option<String>,
    /// `name`.
    pub name: String,
    /// `version`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub version: Option<i64>,
    /// `workspace`.
    pub workspace: String,
}

/// `LibraryUseRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryUseRequest {
    /// `build`.
    pub build: bool,
    /// `confirmation`.
    pub confirmation: String,
    /// `download`.
    pub download: bool,
    /// `localName`.
    #[serde(rename = "localName", skip_serializing_if = "Option::is_none")]
    pub local_name: Option<String>,
    /// `name`.
    pub name: String,
    /// `version`.
    pub version: i64,
    /// `workspace`.
    pub workspace: String,
}

/// `LibraryVersion`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryVersion {
    /// `image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<LibraryFinishedImage>,
    /// `savedAt`.
    #[serde(rename = "savedAt", skip_serializing_if = "Option::is_none")]
    pub saved_at: Option<Iso8601Date>,
    /// `savedBy`.
    #[serde(rename = "savedBy")]
    pub saved_by: String,
    /// `version`.
    pub version: i64,
}

/// `LibraryWorkspace`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LibraryWorkspace {
    /// `id`.
    pub id: String,
    /// `name`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    /// `role`.
    pub role: String,
}

/// `LogEntries`.
pub type LogEntries = Vec<LogEntry>;

/// `LogEntry`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct LogEntry {
    /// `component`.
    pub component: String,
    /// `level`.
    pub level: String,
    /// `message`.
    pub message: String,
    /// `seq`.
    pub seq: u64,
    /// `timestamp`.
    pub timestamp: ReferenceDate,
}

/// `MachineJobKind`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum MachineJobKind {
    /// `install`.
    Install,
    /// `start_container_service`.
    StartContainerService,
    /// `prepare_image`.
    PrepareImage,
    /// `install_sandbox`.
    InstallSandbox,
    /// `run_command`.
    RunCommand,
    /// `reset`.
    Reset,
    /// `test_workflow`.
    TestWorkflow,
    /// `make_video`.
    MakeVideo,
    /// `use_library_image`.
    UseLibraryImage,
    /// `save_library_image`.
    SaveLibraryImage,
    /// `benchmark`.
    Benchmark,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl MachineJobKind {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::Install,
        Self::StartContainerService,
        Self::PrepareImage,
        Self::InstallSandbox,
        Self::RunCommand,
        Self::Reset,
        Self::TestWorkflow,
        Self::MakeVideo,
        Self::UseLibraryImage,
        Self::SaveLibraryImage,
        Self::Benchmark,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Install => "install",
            Self::StartContainerService => "start_container_service",
            Self::PrepareImage => "prepare_image",
            Self::InstallSandbox => "install_sandbox",
            Self::RunCommand => "run_command",
            Self::Reset => "reset",
            Self::TestWorkflow => "test_workflow",
            Self::MakeVideo => "make_video",
            Self::UseLibraryImage => "use_library_image",
            Self::SaveLibraryImage => "save_library_image",
            Self::Benchmark => "benchmark",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for MachineJobKind {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "install" => Self::Install,
            "start_container_service" => Self::StartContainerService,
            "prepare_image" => Self::PrepareImage,
            "install_sandbox" => Self::InstallSandbox,
            "run_command" => Self::RunCommand,
            "reset" => Self::Reset,
            "test_workflow" => Self::TestWorkflow,
            "make_video" => Self::MakeVideo,
            "use_library_image" => Self::UseLibraryImage,
            "save_library_image" => Self::SaveLibraryImage,
            "benchmark" => Self::Benchmark,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<MachineJobKind> for String {
    fn from(value: MachineJobKind) -> Self {
        value.as_str().to_owned()
    }
}

/// `MachineJobState`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum MachineJobState {
    /// `running`.
    Running,
    /// `succeeded`.
    Succeeded,
    /// `failed`.
    Failed,
    /// `cancelled`.
    Cancelled,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl MachineJobState {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Running, Self::Succeeded, Self::Failed, Self::Cancelled];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Running => "running",
            Self::Succeeded => "succeeded",
            Self::Failed => "failed",
            Self::Cancelled => "cancelled",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for MachineJobState {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "running" => Self::Running,
            "succeeded" => Self::Succeeded,
            "failed" => Self::Failed,
            "cancelled" => Self::Cancelled,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<MachineJobState> for String {
    fn from(value: MachineJobState) -> Self {
        value.as_str().to_owned()
    }
}

/// `PinImageReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct PinImageReply {
    /// `message`.
    pub message: String,
    /// `reference`.
    pub reference: String,
}

/// `PinImageRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct PinImageRequest {
    /// `reference`.
    pub reference: String,
}

/// `PingReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct PingReply {
    /// `capabilities`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub capabilities: Option<Vec<String>>,
    /// `pong`.
    pub pong: bool,
    /// `protocol`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub protocol: Option<i64>,
    /// `version`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub version: Option<String>,
}

/// `PipelineDetail`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct PipelineDetail {
    /// `fetchedAt`.
    #[serde(rename = "fetchedAt")]
    pub fetched_at: ReferenceDate,
    /// `forge`.
    pub forge: ForgeId,
    /// `granularity`.
    pub granularity: PipelineGranularity,
    /// `jobs`.
    pub jobs: Vec<PipelineJob>,
    /// `ref`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub r#ref: Option<String>,
    /// `repository`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repository: Option<String>,
    /// `sha`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub sha: Option<String>,
    /// `startedAt`.
    #[serde(rename = "startedAt", skip_serializing_if = "Option::is_none")]
    pub started_at: Option<ReferenceDate>,
    /// `state`.
    pub state: PipelineStepState,
    /// `title`.
    pub title: String,
    /// `url`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub url: Option<String>,
}

/// `PipelineGranularity`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum PipelineGranularity {
    /// `step`.
    Step,
    /// `job`.
    Job,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl PipelineGranularity {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Step, Self::Job];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Step => "step",
            Self::Job => "job",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for PipelineGranularity {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "step" => Self::Step,
            "job" => Self::Job,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<PipelineGranularity> for String {
    fn from(value: PipelineGranularity) -> Self {
        value.as_str().to_owned()
    }
}

/// `PipelineJob`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct PipelineJob {
    /// `estimatedDurationSeconds`.
    #[serde(rename = "estimatedDurationSeconds", skip_serializing_if = "Option::is_none")]
    pub estimated_duration_seconds: Option<f64>,
    /// `finishedAt`.
    #[serde(rename = "finishedAt", skip_serializing_if = "Option::is_none")]
    pub finished_at: Option<ReferenceDate>,
    /// `id`.
    pub id: String,
    /// `isCurrent`.
    #[serde(rename = "isCurrent")]
    pub is_current: bool,
    /// `logRef`.
    #[serde(rename = "logRef", skip_serializing_if = "Option::is_none")]
    pub log_ref: Option<String>,
    /// `name`.
    pub name: String,
    /// `runnerName`.
    #[serde(rename = "runnerName", skip_serializing_if = "Option::is_none")]
    pub runner_name: Option<String>,
    /// `startedAt`.
    #[serde(rename = "startedAt", skip_serializing_if = "Option::is_none")]
    pub started_at: Option<ReferenceDate>,
    /// `state`.
    pub state: PipelineStepState,
    /// `steps`.
    pub steps: Vec<PipelineStep>,
    /// `url`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub url: Option<String>,
}

/// `PipelineLog`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct PipelineLog {
    /// `fetchedAt`.
    #[serde(rename = "fetchedAt")]
    pub fetched_at: ReferenceDate,
    /// `scope`.
    pub scope: PipelineLogScope,
    /// `text`.
    pub text: String,
    /// `truncated`.
    pub truncated: bool,
}

/// `PipelineLogRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct PipelineLogRequest {
    /// `id`.
    pub id: String,
    /// `jobID`.
    #[serde(rename = "jobID")]
    pub job_id: String,
    /// `stepIndex`.
    #[serde(rename = "stepIndex", skip_serializing_if = "Option::is_none")]
    pub step_index: Option<i64>,
}

/// `PipelineLogScope`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum PipelineLogScope {
    /// `step`.
    Step,
    /// `job`.
    Job,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl PipelineLogScope {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Step, Self::Job];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Step => "step",
            Self::Job => "job",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for PipelineLogScope {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "step" => Self::Step,
            "job" => Self::Job,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<PipelineLogScope> for String {
    fn from(value: PipelineLogScope) -> Self {
        value.as_str().to_owned()
    }
}

/// `PipelineStep`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct PipelineStep {
    /// `estimatedDurationSeconds`.
    #[serde(rename = "estimatedDurationSeconds", skip_serializing_if = "Option::is_none")]
    pub estimated_duration_seconds: Option<f64>,
    /// `finishedAt`.
    #[serde(rename = "finishedAt", skip_serializing_if = "Option::is_none")]
    pub finished_at: Option<ReferenceDate>,
    /// `logRef`.
    #[serde(rename = "logRef", skip_serializing_if = "Option::is_none")]
    pub log_ref: Option<String>,
    /// `name`.
    pub name: String,
    /// `startedAt`.
    #[serde(rename = "startedAt", skip_serializing_if = "Option::is_none")]
    pub started_at: Option<ReferenceDate>,
    /// `state`.
    pub state: PipelineStepState,
}

/// `PipelineStepState`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum PipelineStepState {
    /// `pending`.
    Pending,
    /// `running`.
    Running,
    /// `succeeded`.
    Succeeded,
    /// `failed`.
    Failed,
    /// `skipped`.
    Skipped,
    /// `cancelled`.
    Cancelled,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl PipelineStepState {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::Pending,
        Self::Running,
        Self::Succeeded,
        Self::Failed,
        Self::Skipped,
        Self::Cancelled,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Pending => "pending",
            Self::Running => "running",
            Self::Succeeded => "succeeded",
            Self::Failed => "failed",
            Self::Skipped => "skipped",
            Self::Cancelled => "cancelled",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for PipelineStepState {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "pending" => Self::Pending,
            "running" => Self::Running,
            "succeeded" => Self::Succeeded,
            "failed" => Self::Failed,
            "skipped" => Self::Skipped,
            "cancelled" => Self::Cancelled,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<PipelineStepState> for String {
    fn from(value: PipelineStepState) -> Self {
        value.as_str().to_owned()
    }
}

/// `QueueClearETA`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct QueueClearEta {
    /// `confidence`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub confidence: Option<EtaConfidence>,
    /// `effectiveJobCapacity`.
    #[serde(rename = "effectiveJobCapacity")]
    pub effective_job_capacity: i64,
    /// `estimatedClearSeconds`.
    #[serde(rename = "estimatedClearSeconds", skip_serializing_if = "Option::is_none")]
    pub estimated_clear_seconds: Option<f64>,
    /// `jobEstimates`.
    #[serde(rename = "jobEstimates", skip_serializing_if = "Option::is_none")]
    pub job_estimates: Option<Vec<QueueJobEta>>,
    /// `medianDurationSeconds`.
    #[serde(rename = "medianDurationSeconds", skip_serializing_if = "Option::is_none")]
    pub median_duration_seconds: Option<f64>,
    /// `queueDepth`.
    #[serde(rename = "queueDepth")]
    pub queue_depth: i64,
    /// `samples`.
    pub samples: i64,
    /// `typicalDurationSeconds`.
    #[serde(rename = "typicalDurationSeconds", skip_serializing_if = "Option::is_none")]
    pub typical_duration_seconds: Option<f64>,
}

/// `QueueJobETA`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct QueueJobEta {
    /// `estimatedFinishSeconds`.
    #[serde(rename = "estimatedFinishSeconds", skip_serializing_if = "Option::is_none")]
    pub estimated_finish_seconds: Option<f64>,
    /// `id`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub id: Option<String>,
}

/// `QueuedJobRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct QueuedJobRequest {
    /// `id`.
    pub id: String,
    /// `index`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub index: Option<i64>,
}

/// `RPCMethod`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum RpcMethod {
    /// `status`.
    Status,
    /// `start`.
    Start,
    /// `stop`.
    Stop,
    /// `pause`.
    Pause,
    /// `resume`.
    Resume,
    /// `drain`.
    Drain,
    /// `undrain`.
    Undrain,
    /// `cancel_tasks`.
    CancelTasks,
    /// `delete_vm`.
    DeleteVm,
    /// `pipeline_detail`.
    PipelineDetail,
    /// `pipeline_log`.
    PipelineLog,
    /// `requeue_queued_jobs`.
    RequeueQueuedJobs,
    /// `skip_queued_jobs`.
    SkipQueuedJobs,
    /// `pin_queued_job`.
    PinQueuedJob,
    /// `unpin_queued_job`.
    UnpinQueuedJob,
    /// `replace_token`.
    ReplaceToken,
    /// `replace_gitea_token`.
    ReplaceGiteaToken,
    /// `replace_forgejo_token`.
    ReplaceForgejoToken,
    /// `replace_account_token`.
    ReplaceAccountToken,
    /// `reload_config`.
    ReloadConfig,
    /// `logs`.
    Logs,
    /// `ping`.
    Ping,
    /// `bench_start`.
    BenchStart,
    /// `bench_status`.
    BenchStatus,
    /// `bench_cancel`.
    BenchCancel,
    /// `healing_status`.
    HealingStatus,
    /// `healing_approve`.
    HealingApprove,
    /// `healing_dismiss`.
    HealingDismiss,
    /// `telemetry_status`.
    TelemetryStatus,
    /// `eta_status`.
    EtaStatus,
    /// `eta_clear`.
    EtaClear,
    /// `eta_rebuild`.
    EtaRebuild,
    /// `alerts_test`.
    AlertsTest,
    /// `allow_own_user_sandbox`.
    AllowOwnUserSandbox,
    /// `bench_report`.
    BenchReport,
    /// `bench_reports`.
    BenchReports,
    /// `config_edit`.
    ConfigEdit,
    /// `config_get`.
    ConfigGet,
    /// `config_validate`.
    ConfigValidate,
    /// `container_delete`.
    ContainerDelete,
    /// `container_restart`.
    ContainerRestart,
    /// `container_start`.
    ContainerStart,
    /// `container_stop`.
    ContainerStop,
    /// `containers_list`.
    ContainersList,
    /// `credential_delete`.
    CredentialDelete,
    /// `credential_repair`.
    CredentialRepair,
    /// `credential_set`.
    CredentialSet,
    /// `credential_status`.
    CredentialStatus,
    /// `doctor`.
    Doctor,
    /// `forge_probe`.
    ForgeProbe,
    /// `host_info`.
    HostInfo,
    /// `isolation_status`.
    IsolationStatus,
    /// `job_cancel`.
    JobCancel,
    /// `job_start`.
    JobStart,
    /// `job_status`.
    JobStatus,
    /// `library`.
    Library,
    /// `library_delete`.
    LibraryDelete,
    /// `library_image`.
    LibraryImage,
    /// `library_save_plan`.
    LibrarySavePlan,
    /// `library_sign_in`.
    LibrarySignIn,
    /// `library_sign_in_cancel`.
    LibrarySignInCancel,
    /// `library_sign_in_status`.
    LibrarySignInStatus,
    /// `library_sign_out`.
    LibrarySignOut,
    /// `library_use_plan`.
    LibraryUsePlan,
    /// `pin_image`.
    PinImage,
    /// `runtimes_status`.
    RuntimesStatus,
    /// `setup_status`.
    SetupStatus,
    /// `shutdown`.
    Shutdown,
    /// `task_analyze`.
    TaskAnalyze,
    /// `task_cancel`.
    TaskCancel,
    /// `task_check`.
    TaskCheck,
    /// `task_check_report`.
    TaskCheckReport,
    /// `task_detail`.
    TaskDetail,
    /// `task_list`.
    TaskList,
    /// `task_log`.
    TaskLog,
    /// `task_preview`.
    TaskPreview,
    /// `task_run`.
    TaskRun,
    /// `task_save`.
    TaskSave,
    /// `task_set_enabled`.
    TaskSetEnabled,
    /// `toolchains_inspect`.
    ToolchainsInspect,
    /// `toolchains_overview`.
    ToolchainsOverview,
    /// `video_create`.
    VideoCreate,
    /// `video_music_add`.
    VideoMusicAdd,
    /// `video_music_search`.
    VideoMusicSearch,
    /// `video_projects`.
    VideoProjects,
    /// `volume_delete`.
    VolumeDelete,
    /// `workflow_read`.
    WorkflowRead,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl RpcMethod {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::Status,
        Self::Start,
        Self::Stop,
        Self::Pause,
        Self::Resume,
        Self::Drain,
        Self::Undrain,
        Self::CancelTasks,
        Self::DeleteVm,
        Self::PipelineDetail,
        Self::PipelineLog,
        Self::RequeueQueuedJobs,
        Self::SkipQueuedJobs,
        Self::PinQueuedJob,
        Self::UnpinQueuedJob,
        Self::ReplaceToken,
        Self::ReplaceGiteaToken,
        Self::ReplaceForgejoToken,
        Self::ReplaceAccountToken,
        Self::ReloadConfig,
        Self::Logs,
        Self::Ping,
        Self::BenchStart,
        Self::BenchStatus,
        Self::BenchCancel,
        Self::HealingStatus,
        Self::HealingApprove,
        Self::HealingDismiss,
        Self::TelemetryStatus,
        Self::EtaStatus,
        Self::EtaClear,
        Self::EtaRebuild,
        Self::AlertsTest,
        Self::AllowOwnUserSandbox,
        Self::BenchReport,
        Self::BenchReports,
        Self::ConfigEdit,
        Self::ConfigGet,
        Self::ConfigValidate,
        Self::ContainerDelete,
        Self::ContainerRestart,
        Self::ContainerStart,
        Self::ContainerStop,
        Self::ContainersList,
        Self::CredentialDelete,
        Self::CredentialRepair,
        Self::CredentialSet,
        Self::CredentialStatus,
        Self::Doctor,
        Self::ForgeProbe,
        Self::HostInfo,
        Self::IsolationStatus,
        Self::JobCancel,
        Self::JobStart,
        Self::JobStatus,
        Self::Library,
        Self::LibraryDelete,
        Self::LibraryImage,
        Self::LibrarySavePlan,
        Self::LibrarySignIn,
        Self::LibrarySignInCancel,
        Self::LibrarySignInStatus,
        Self::LibrarySignOut,
        Self::LibraryUsePlan,
        Self::PinImage,
        Self::RuntimesStatus,
        Self::SetupStatus,
        Self::Shutdown,
        Self::TaskAnalyze,
        Self::TaskCancel,
        Self::TaskCheck,
        Self::TaskCheckReport,
        Self::TaskDetail,
        Self::TaskList,
        Self::TaskLog,
        Self::TaskPreview,
        Self::TaskRun,
        Self::TaskSave,
        Self::TaskSetEnabled,
        Self::ToolchainsInspect,
        Self::ToolchainsOverview,
        Self::VideoCreate,
        Self::VideoMusicAdd,
        Self::VideoMusicSearch,
        Self::VideoProjects,
        Self::VolumeDelete,
        Self::WorkflowRead,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Status => "status",
            Self::Start => "start",
            Self::Stop => "stop",
            Self::Pause => "pause",
            Self::Resume => "resume",
            Self::Drain => "drain",
            Self::Undrain => "undrain",
            Self::CancelTasks => "cancel_tasks",
            Self::DeleteVm => "delete_vm",
            Self::PipelineDetail => "pipeline_detail",
            Self::PipelineLog => "pipeline_log",
            Self::RequeueQueuedJobs => "requeue_queued_jobs",
            Self::SkipQueuedJobs => "skip_queued_jobs",
            Self::PinQueuedJob => "pin_queued_job",
            Self::UnpinQueuedJob => "unpin_queued_job",
            Self::ReplaceToken => "replace_token",
            Self::ReplaceGiteaToken => "replace_gitea_token",
            Self::ReplaceForgejoToken => "replace_forgejo_token",
            Self::ReplaceAccountToken => "replace_account_token",
            Self::ReloadConfig => "reload_config",
            Self::Logs => "logs",
            Self::Ping => "ping",
            Self::BenchStart => "bench_start",
            Self::BenchStatus => "bench_status",
            Self::BenchCancel => "bench_cancel",
            Self::HealingStatus => "healing_status",
            Self::HealingApprove => "healing_approve",
            Self::HealingDismiss => "healing_dismiss",
            Self::TelemetryStatus => "telemetry_status",
            Self::EtaStatus => "eta_status",
            Self::EtaClear => "eta_clear",
            Self::EtaRebuild => "eta_rebuild",
            Self::AlertsTest => "alerts_test",
            Self::AllowOwnUserSandbox => "allow_own_user_sandbox",
            Self::BenchReport => "bench_report",
            Self::BenchReports => "bench_reports",
            Self::ConfigEdit => "config_edit",
            Self::ConfigGet => "config_get",
            Self::ConfigValidate => "config_validate",
            Self::ContainerDelete => "container_delete",
            Self::ContainerRestart => "container_restart",
            Self::ContainerStart => "container_start",
            Self::ContainerStop => "container_stop",
            Self::ContainersList => "containers_list",
            Self::CredentialDelete => "credential_delete",
            Self::CredentialRepair => "credential_repair",
            Self::CredentialSet => "credential_set",
            Self::CredentialStatus => "credential_status",
            Self::Doctor => "doctor",
            Self::ForgeProbe => "forge_probe",
            Self::HostInfo => "host_info",
            Self::IsolationStatus => "isolation_status",
            Self::JobCancel => "job_cancel",
            Self::JobStart => "job_start",
            Self::JobStatus => "job_status",
            Self::Library => "library",
            Self::LibraryDelete => "library_delete",
            Self::LibraryImage => "library_image",
            Self::LibrarySavePlan => "library_save_plan",
            Self::LibrarySignIn => "library_sign_in",
            Self::LibrarySignInCancel => "library_sign_in_cancel",
            Self::LibrarySignInStatus => "library_sign_in_status",
            Self::LibrarySignOut => "library_sign_out",
            Self::LibraryUsePlan => "library_use_plan",
            Self::PinImage => "pin_image",
            Self::RuntimesStatus => "runtimes_status",
            Self::SetupStatus => "setup_status",
            Self::Shutdown => "shutdown",
            Self::TaskAnalyze => "task_analyze",
            Self::TaskCancel => "task_cancel",
            Self::TaskCheck => "task_check",
            Self::TaskCheckReport => "task_check_report",
            Self::TaskDetail => "task_detail",
            Self::TaskList => "task_list",
            Self::TaskLog => "task_log",
            Self::TaskPreview => "task_preview",
            Self::TaskRun => "task_run",
            Self::TaskSave => "task_save",
            Self::TaskSetEnabled => "task_set_enabled",
            Self::ToolchainsInspect => "toolchains_inspect",
            Self::ToolchainsOverview => "toolchains_overview",
            Self::VideoCreate => "video_create",
            Self::VideoMusicAdd => "video_music_add",
            Self::VideoMusicSearch => "video_music_search",
            Self::VideoProjects => "video_projects",
            Self::VolumeDelete => "volume_delete",
            Self::WorkflowRead => "workflow_read",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for RpcMethod {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "status" => Self::Status,
            "start" => Self::Start,
            "stop" => Self::Stop,
            "pause" => Self::Pause,
            "resume" => Self::Resume,
            "drain" => Self::Drain,
            "undrain" => Self::Undrain,
            "cancel_tasks" => Self::CancelTasks,
            "delete_vm" => Self::DeleteVm,
            "pipeline_detail" => Self::PipelineDetail,
            "pipeline_log" => Self::PipelineLog,
            "requeue_queued_jobs" => Self::RequeueQueuedJobs,
            "skip_queued_jobs" => Self::SkipQueuedJobs,
            "pin_queued_job" => Self::PinQueuedJob,
            "unpin_queued_job" => Self::UnpinQueuedJob,
            "replace_token" => Self::ReplaceToken,
            "replace_gitea_token" => Self::ReplaceGiteaToken,
            "replace_forgejo_token" => Self::ReplaceForgejoToken,
            "replace_account_token" => Self::ReplaceAccountToken,
            "reload_config" => Self::ReloadConfig,
            "logs" => Self::Logs,
            "ping" => Self::Ping,
            "bench_start" => Self::BenchStart,
            "bench_status" => Self::BenchStatus,
            "bench_cancel" => Self::BenchCancel,
            "healing_status" => Self::HealingStatus,
            "healing_approve" => Self::HealingApprove,
            "healing_dismiss" => Self::HealingDismiss,
            "telemetry_status" => Self::TelemetryStatus,
            "eta_status" => Self::EtaStatus,
            "eta_clear" => Self::EtaClear,
            "eta_rebuild" => Self::EtaRebuild,
            "alerts_test" => Self::AlertsTest,
            "allow_own_user_sandbox" => Self::AllowOwnUserSandbox,
            "bench_report" => Self::BenchReport,
            "bench_reports" => Self::BenchReports,
            "config_edit" => Self::ConfigEdit,
            "config_get" => Self::ConfigGet,
            "config_validate" => Self::ConfigValidate,
            "container_delete" => Self::ContainerDelete,
            "container_restart" => Self::ContainerRestart,
            "container_start" => Self::ContainerStart,
            "container_stop" => Self::ContainerStop,
            "containers_list" => Self::ContainersList,
            "credential_delete" => Self::CredentialDelete,
            "credential_repair" => Self::CredentialRepair,
            "credential_set" => Self::CredentialSet,
            "credential_status" => Self::CredentialStatus,
            "doctor" => Self::Doctor,
            "forge_probe" => Self::ForgeProbe,
            "host_info" => Self::HostInfo,
            "isolation_status" => Self::IsolationStatus,
            "job_cancel" => Self::JobCancel,
            "job_start" => Self::JobStart,
            "job_status" => Self::JobStatus,
            "library" => Self::Library,
            "library_delete" => Self::LibraryDelete,
            "library_image" => Self::LibraryImage,
            "library_save_plan" => Self::LibrarySavePlan,
            "library_sign_in" => Self::LibrarySignIn,
            "library_sign_in_cancel" => Self::LibrarySignInCancel,
            "library_sign_in_status" => Self::LibrarySignInStatus,
            "library_sign_out" => Self::LibrarySignOut,
            "library_use_plan" => Self::LibraryUsePlan,
            "pin_image" => Self::PinImage,
            "runtimes_status" => Self::RuntimesStatus,
            "setup_status" => Self::SetupStatus,
            "shutdown" => Self::Shutdown,
            "task_analyze" => Self::TaskAnalyze,
            "task_cancel" => Self::TaskCancel,
            "task_check" => Self::TaskCheck,
            "task_check_report" => Self::TaskCheckReport,
            "task_detail" => Self::TaskDetail,
            "task_list" => Self::TaskList,
            "task_log" => Self::TaskLog,
            "task_preview" => Self::TaskPreview,
            "task_run" => Self::TaskRun,
            "task_save" => Self::TaskSave,
            "task_set_enabled" => Self::TaskSetEnabled,
            "toolchains_inspect" => Self::ToolchainsInspect,
            "toolchains_overview" => Self::ToolchainsOverview,
            "video_create" => Self::VideoCreate,
            "video_music_add" => Self::VideoMusicAdd,
            "video_music_search" => Self::VideoMusicSearch,
            "video_projects" => Self::VideoProjects,
            "volume_delete" => Self::VolumeDelete,
            "workflow_read" => Self::WorkflowRead,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<RpcMethod> for String {
    fn from(value: RpcMethod) -> Self {
        value.as_str().to_owned()
    }
}

/// `RPCRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct RpcRequest {
    /// `id`.
    pub id: i64,
    /// `method`.
    pub method: RpcMethod,
    /// `payload`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub payload: Option<Base64Json>,
    /// `withoutCommands`.
    #[serde(rename = "withoutCommands", skip_serializing_if = "Option::is_none")]
    pub without_commands: Option<bool>,
}

/// `RPCResponse`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct RpcResponse {
    /// `error`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
    /// `id`.
    pub id: i64,
    /// `ok`.
    pub ok: bool,
    /// `payload`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub payload: Option<Base64Json>,
}

/// `Remediation`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct Remediation {
    /// `kind`.
    pub kind: RemediationKind,
    /// `subject`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub subject: Option<String>,
}

/// `RemediationKind`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum RemediationKind {
    /// `recycle_instance`.
    RecycleInstance,
    /// `retry_forge_attach`.
    RetryForgeAttach,
    /// `prune_toolchain_cache`.
    PruneToolchainCache,
    /// `prune_tart_cache`.
    PruneTartCache,
    /// `start_container_system`.
    StartContainerSystem,
    /// `prune_images`.
    PruneImages,
    /// `repair_runtime`.
    RepairRuntime,
    /// `repair_tart`.
    RepairTart,
    /// `replace_token`.
    ReplaceToken,
    /// `prepare_image`.
    PrepareImage,
    /// `inspect_instance`.
    InspectInstance,
    /// `review_setup`.
    ReviewSetup,
    /// `update_image`.
    UpdateImage,
    /// `reclaim_idle_instances`.
    ReclaimIdleInstances,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl RemediationKind {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::RecycleInstance,
        Self::RetryForgeAttach,
        Self::PruneToolchainCache,
        Self::PruneTartCache,
        Self::StartContainerSystem,
        Self::PruneImages,
        Self::RepairRuntime,
        Self::RepairTart,
        Self::ReplaceToken,
        Self::PrepareImage,
        Self::InspectInstance,
        Self::ReviewSetup,
        Self::UpdateImage,
        Self::ReclaimIdleInstances,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::RecycleInstance => "recycle_instance",
            Self::RetryForgeAttach => "retry_forge_attach",
            Self::PruneToolchainCache => "prune_toolchain_cache",
            Self::PruneTartCache => "prune_tart_cache",
            Self::StartContainerSystem => "start_container_system",
            Self::PruneImages => "prune_images",
            Self::RepairRuntime => "repair_runtime",
            Self::RepairTart => "repair_tart",
            Self::ReplaceToken => "replace_token",
            Self::PrepareImage => "prepare_image",
            Self::InspectInstance => "inspect_instance",
            Self::ReviewSetup => "review_setup",
            Self::UpdateImage => "update_image",
            Self::ReclaimIdleInstances => "reclaim_idle_instances",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for RemediationKind {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "recycle_instance" => Self::RecycleInstance,
            "retry_forge_attach" => Self::RetryForgeAttach,
            "prune_toolchain_cache" => Self::PruneToolchainCache,
            "prune_tart_cache" => Self::PruneTartCache,
            "start_container_system" => Self::StartContainerSystem,
            "prune_images" => Self::PruneImages,
            "repair_runtime" => Self::RepairRuntime,
            "repair_tart" => Self::RepairTart,
            "replace_token" => Self::ReplaceToken,
            "prepare_image" => Self::PrepareImage,
            "inspect_instance" => Self::InspectInstance,
            "review_setup" => Self::ReviewSetup,
            "update_image" => Self::UpdateImage,
            "reclaim_idle_instances" => Self::ReclaimIdleInstances,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<RemediationKind> for String {
    fn from(value: RemediationKind) -> Self {
        value.as_str().to_owned()
    }
}

/// `ResourceUsage`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ResourceUsage {
    /// `cpuPercent`.
    #[serde(rename = "cpuPercent", skip_serializing_if = "Option::is_none")]
    pub cpu_percent: Option<f64>,
    /// `diskUsedGB`.
    #[serde(rename = "diskUsedGB", skip_serializing_if = "Option::is_none")]
    pub disk_used_gb: Option<i64>,
    /// `memoryLimitMB`.
    #[serde(rename = "memoryLimitMB", skip_serializing_if = "Option::is_none")]
    pub memory_limit_mb: Option<i64>,
    /// `memoryUsedMB`.
    #[serde(rename = "memoryUsedMB", skip_serializing_if = "Option::is_none")]
    pub memory_used_mb: Option<i64>,
}

/// `RunnerImage`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct RunnerImage {
    /// `name`.
    pub name: String,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `state`.
    pub state: RunnerImageState,
}

/// `RunnerImageState`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum RunnerImageState {
    /// `missing`.
    Missing,
    /// `ready`.
    Ready,
    /// `unclear`.
    Unclear,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl RunnerImageState {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Missing, Self::Ready, Self::Unclear];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Missing => "missing",
            Self::Ready => "ready",
            Self::Unclear => "unclear",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for RunnerImageState {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "missing" => Self::Missing,
            "ready" => Self::Ready,
            "unclear" => Self::Unclear,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<RunnerImageState> for String {
    fn from(value: RunnerImageState) -> Self {
        value.as_str().to_owned()
    }
}

/// `RunningJobETA`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct RunningJobEta {
    /// `estimatedRemainingSeconds`.
    #[serde(rename = "estimatedRemainingSeconds", skip_serializing_if = "Option::is_none")]
    pub estimated_remaining_seconds: Option<f64>,
    /// `runner`.
    pub runner: String,
    /// `vm`.
    pub vm: String,
}

/// `RunningJobStamp`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct RunningJobStamp {
    /// `enqueuedAt`.
    #[serde(rename = "enqueuedAt", skip_serializing_if = "Option::is_none")]
    pub enqueued_at: Option<ReferenceDate>,
    /// `job`.
    pub job: String,
    /// `repo`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repo: Option<String>,
    /// `runner`.
    pub runner: String,
    /// `startedAt`.
    #[serde(rename = "startedAt", skip_serializing_if = "Option::is_none")]
    pub started_at: Option<ReferenceDate>,
}

/// `RuntimeID`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum RuntimeId {
    /// `tart`.
    Tart,
    /// `appleContainer`.
    AppleContainer,
    /// `docker`.
    Docker,
    /// `host`.
    Host,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl RuntimeId {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Tart, Self::AppleContainer, Self::Docker, Self::Host];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Tart => "tart",
            Self::AppleContainer => "appleContainer",
            Self::Docker => "docker",
            Self::Host => "host",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for RuntimeId {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "tart" => Self::Tart,
            "appleContainer" => Self::AppleContainer,
            "docker" => Self::Docker,
            "host" => Self::Host,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<RuntimeId> for String {
    fn from(value: RuntimeId) -> Self {
        value.as_str().to_owned()
    }
}

/// `RuntimeToolHealth`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum RuntimeToolHealth {
    /// `ready`.
    Ready,
    /// `missing`.
    Missing,
    /// `broken`.
    Broken,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl RuntimeToolHealth {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Ready, Self::Missing, Self::Broken];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Ready => "ready",
            Self::Missing => "missing",
            Self::Broken => "broken",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for RuntimeToolHealth {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "ready" => Self::Ready,
            "missing" => Self::Missing,
            "broken" => Self::Broken,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<RuntimeToolHealth> for String {
    fn from(value: RuntimeToolHealth) -> Self {
        value.as_str().to_owned()
    }
}

/// `RuntimeToolStatus`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct RuntimeToolStatus {
    /// `appPath`.
    #[serde(rename = "appPath", skip_serializing_if = "Option::is_none")]
    pub app_path: Option<String>,
    /// `blocked`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub blocked: Option<String>,
    /// `builtImages`.
    #[serde(rename = "builtImages", skip_serializing_if = "Option::is_none")]
    pub built_images: Option<Vec<String>>,
    /// `health`.
    pub health: RuntimeToolHealth,
    /// `image`.
    pub image: RunnerImage,
    /// `installOptions`.
    #[serde(rename = "installOptions")]
    pub install_options: Vec<InstallChoice>,
    /// `labels`.
    pub labels: Vec<String>,
    /// `path`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub path: Option<String>,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `runtime`.
    pub runtime: RuntimeId,
    /// `source`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub source: Option<String>,
}

/// `RuntimesStatusReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct RuntimesStatusReply {
    /// `homebrew`.
    pub homebrew: bool,
    /// `tools`.
    pub tools: Vec<RuntimeToolStatus>,
}

/// `SandboxPart`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum SandboxPart {
    /// `engine`.
    Engine,
    /// `users`.
    Users,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl SandboxPart {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Engine, Self::Users];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Engine => "engine",
            Self::Users => "users",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for SandboxPart {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "engine" => Self::Engine,
            "users" => Self::Users,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<SandboxPart> for String {
    fn from(value: SandboxPart) -> Self {
        value.as_str().to_owned()
    }
}

/// `SetupProblem`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum SetupProblem {
    /// `config_missing`.
    ConfigMissing,
    /// `no_accounts`.
    NoAccounts,
    /// `config_invalid`.
    ConfigInvalid,
    /// `unsupported`.
    Unsupported,
    /// `no_token`.
    NoToken,
    /// `other`.
    Other,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl SetupProblem {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::ConfigMissing,
        Self::NoAccounts,
        Self::ConfigInvalid,
        Self::Unsupported,
        Self::NoToken,
        Self::Other,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::ConfigMissing => "config_missing",
            Self::NoAccounts => "no_accounts",
            Self::ConfigInvalid => "config_invalid",
            Self::Unsupported => "unsupported",
            Self::NoToken => "no_token",
            Self::Other => "other",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for SetupProblem {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "config_missing" => Self::ConfigMissing,
            "no_accounts" => Self::NoAccounts,
            "config_invalid" => Self::ConfigInvalid,
            "unsupported" => Self::Unsupported,
            "no_token" => Self::NoToken,
            "other" => Self::Other,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<SetupProblem> for String {
    fn from(value: SetupProblem) -> Self {
        value.as_str().to_owned()
    }
}

/// `SetupStatusReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct SetupStatusReply {
    /// `homebrew`.
    pub homebrew: bool,
    /// `tools`.
    pub tools: Vec<SetupToolStatus>,
}

/// `SetupToolState`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum SetupToolState {
    /// `missing`.
    Missing,
    /// `stopped`.
    Stopped,
    /// `installed`.
    Installed,
    /// `unsupported`.
    Unsupported,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl SetupToolState {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Missing, Self::Stopped, Self::Installed, Self::Unsupported];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Missing => "missing",
            Self::Stopped => "stopped",
            Self::Installed => "installed",
            Self::Unsupported => "unsupported",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for SetupToolState {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "missing" => Self::Missing,
            "stopped" => Self::Stopped,
            "installed" => Self::Installed,
            "unsupported" => Self::Unsupported,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<SetupToolState> for String {
    fn from(value: SetupToolState) -> Self {
        value.as_str().to_owned()
    }
}

/// `SetupToolStatus`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct SetupToolStatus {
    /// `image`.
    pub image: RunnerImage,
    /// `options`.
    pub options: Vec<InstallChoice>,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `runtime`.
    pub runtime: RuntimeId,
    /// `state`.
    pub state: SetupToolState,
}

/// `StatusRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct StatusRequest {
    /// `includeUsage`.
    #[serde(rename = "includeUsage")]
    pub include_usage: bool,
}

/// `StoredCredential`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct StoredCredential {
    /// `forge`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub forge: Option<ForgeId>,
    /// `name`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `state`.
    pub state: CredentialState,
    /// `webhook`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub webhook: Option<String>,
}

/// `TaskAnalyzeReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskAnalyzeReply {
    /// `languages`.
    pub languages: Vec<String>,
    /// `task`.
    pub task: ConfiguredTask,
    /// `tools`.
    pub tools: Vec<TaskAnalyzeReplyTool>,
    /// `warningReasons`.
    #[serde(rename = "warningReasons", skip_serializing_if = "Option::is_none")]
    pub warning_reasons: Option<Vec<TaskAnalyzeReplyWarning>>,
    /// `warnings`.
    pub warnings: Vec<String>,
}

/// `TaskAnalyzeReplyTool`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskAnalyzeReplyTool {
    /// `calledAs`.
    #[serde(rename = "calledAs", skip_serializing_if = "Option::is_none")]
    pub called_as: Option<String>,
    /// `command`.
    pub command: String,
    /// `spec`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub spec: Option<String>,
    /// `verify`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub verify: Option<String>,
}

/// `TaskAnalyzeReplyWarning`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskAnalyzeReplyWarning {
    /// `image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<String>,
    /// `kind`.
    pub kind: TaskAnalyzeReplyWarningKind,
    /// `language`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub language: Option<String>,
    /// `message`.
    pub message: String,
    /// `names`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub names: Option<Vec<String>>,
    /// `xcodeVersion`.
    #[serde(rename = "xcodeVersion", skip_serializing_if = "Option::is_none")]
    pub xcode_version: Option<String>,
}

/// `TaskAnalyzeReplyWarningKind`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum TaskAnalyzeReplyWarningKind {
    /// `noCommand`.
    NoCommand,
    /// `unknownTools`.
    UnknownTools,
    /// `noRemote`.
    NoRemote,
    /// `nothingDetected`.
    NothingDetected,
    /// `notAShellScript`.
    NotAShellScript,
    /// `configUnreadable`.
    ConfigUnreadable,
    /// `environmentVariables`.
    EnvironmentVariables,
    /// `xcodeImage`.
    XcodeImage,
    /// `xcodeBaseImage`.
    XcodeBaseImage,
    /// `xcodeNeedsMac`.
    XcodeNeedsMac,
    /// `hiddenCredential`.
    HiddenCredential,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl TaskAnalyzeReplyWarningKind {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::NoCommand,
        Self::UnknownTools,
        Self::NoRemote,
        Self::NothingDetected,
        Self::NotAShellScript,
        Self::ConfigUnreadable,
        Self::EnvironmentVariables,
        Self::XcodeImage,
        Self::XcodeBaseImage,
        Self::XcodeNeedsMac,
        Self::HiddenCredential,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::NoCommand => "noCommand",
            Self::UnknownTools => "unknownTools",
            Self::NoRemote => "noRemote",
            Self::NothingDetected => "nothingDetected",
            Self::NotAShellScript => "notAShellScript",
            Self::ConfigUnreadable => "configUnreadable",
            Self::EnvironmentVariables => "environmentVariables",
            Self::XcodeImage => "xcodeImage",
            Self::XcodeBaseImage => "xcodeBaseImage",
            Self::XcodeNeedsMac => "xcodeNeedsMac",
            Self::HiddenCredential => "hiddenCredential",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for TaskAnalyzeReplyWarningKind {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "noCommand" => Self::NoCommand,
            "unknownTools" => Self::UnknownTools,
            "noRemote" => Self::NoRemote,
            "nothingDetected" => Self::NothingDetected,
            "notAShellScript" => Self::NotAShellScript,
            "configUnreadable" => Self::ConfigUnreadable,
            "environmentVariables" => Self::EnvironmentVariables,
            "xcodeImage" => Self::XcodeImage,
            "xcodeBaseImage" => Self::XcodeBaseImage,
            "xcodeNeedsMac" => Self::XcodeNeedsMac,
            "hiddenCredential" => Self::HiddenCredential,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<TaskAnalyzeReplyWarningKind> for String {
    fn from(value: TaskAnalyzeReplyWarningKind) -> Self {
        value.as_str().to_owned()
    }
}

/// `TaskAnalyzeRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskAnalyzeRequest {
    /// `path`.
    pub path: String,
}

/// `TaskCheckReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskCheckReply {
    /// `id`.
    pub id: String,
}

/// `TaskCheckReportReply`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct TaskCheckReportReply {
    /// `report`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub report: Option<TaskCheckResult>,
}

/// `TaskCheckRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskCheckRequest {
    /// `replaces`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub replaces: Option<String>,
    /// `secretValues`.
    #[serde(rename = "secretValues", skip_serializing_if = "Option::is_none")]
    pub secret_values: Option<Vec<TaskSecretValue>>,
    /// `task`.
    pub task: ConfiguredTask,
}

/// `TaskCheckResult`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskCheckResult {
    /// `checkedAt`.
    #[serde(rename = "checkedAt")]
    pub checked_at: Iso8601Date,
    /// `exitCode`.
    #[serde(rename = "exitCode", skip_serializing_if = "Option::is_none")]
    pub exit_code: Option<i64>,
    /// `logTail`.
    #[serde(rename = "logTail")]
    pub log_tail: Vec<String>,
    /// `passed`.
    pub passed: bool,
    /// `runReason`.
    #[serde(rename = "runReason", skip_serializing_if = "Option::is_none")]
    pub run_reason: Option<TaskRunRecordReason>,
    /// `runStatus`.
    #[serde(rename = "runStatus")]
    pub run_status: TaskRunRecordStatus,
    /// `summary`.
    pub summary: String,
    /// `tools`.
    pub tools: Vec<TaskCheckResultTool>,
}

/// `TaskCheckResultTool`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskCheckResultTool {
    /// `command`.
    pub command: String,
    /// `state`.
    pub state: TaskCheckResultToolState,
    /// `version`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub version: Option<String>,
}

/// `TaskCheckResultToolState`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum TaskCheckResultToolState {
    /// `found`.
    Found,
    /// `missing`.
    Missing,
    /// `unchecked`.
    Unchecked,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl TaskCheckResultToolState {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Found, Self::Missing, Self::Unchecked];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Found => "found",
            Self::Missing => "missing",
            Self::Unchecked => "unchecked",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for TaskCheckResultToolState {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "found" => Self::Found,
            "missing" => Self::Missing,
            "unchecked" => Self::Unchecked,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<TaskCheckResultToolState> for String {
    fn from(value: TaskCheckResultToolState) -> Self {
        value.as_str().to_owned()
    }
}

/// `TaskDetailReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskDetailReply {
    /// `revision`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub revision: Option<String>,
    /// `runs`.
    pub runs: Vec<TaskRunRecord>,
    /// `secretsProblem`.
    #[serde(rename = "secretsProblem", skip_serializing_if = "Option::is_none")]
    pub secrets_problem: Option<String>,
    /// `storedSecrets`.
    #[serde(rename = "storedSecrets")]
    pub stored_secrets: Vec<String>,
    /// `summary`.
    pub summary: TaskListReplyTask,
}

/// `TaskEnabledRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskEnabledRequest {
    /// `enabled`.
    pub enabled: bool,
    /// `name`.
    pub name: String,
}

/// `TaskListReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskListReply {
    /// `failed`.
    pub failed: i64,
    /// `localTimeZone`.
    #[serde(rename = "localTimeZone")]
    pub local_time_zone: String,
    /// `missed`.
    pub missed: i64,
    /// `missedRun`.
    #[serde(rename = "missedRun", skip_serializing_if = "Option::is_none")]
    pub missed_run: Option<TaskRunRecord>,
    /// `revision`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub revision: Option<String>,
    /// `succeeded`.
    pub succeeded: i64,
    /// `tasks`.
    pub tasks: Vec<TaskListReplyTask>,
    /// `timeZones`.
    #[serde(rename = "timeZones")]
    pub time_zones: Vec<String>,
}

/// `TaskListReplyTask`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskListReplyTask {
    /// `enabled`.
    pub enabled: bool,
    /// `lastRun`.
    #[serde(rename = "lastRun", skip_serializing_if = "Option::is_none")]
    pub last_run: Option<TaskRunRecord>,
    /// `nextRun`.
    #[serde(rename = "nextRun", skip_serializing_if = "Option::is_none")]
    pub next_run: Option<Iso8601Date>,
    /// `place`.
    pub place: TaskListReplyTaskPlace,
    /// `placeProblem`.
    #[serde(rename = "placeProblem", skip_serializing_if = "Option::is_none")]
    pub place_problem: Option<String>,
    /// `running`.
    pub running: i64,
    /// `task`.
    pub task: ConfiguredTask,
    /// `waiting`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub waiting: Option<i64>,
}

/// `TaskListReplyTaskPlace`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum TaskListReplyTaskPlace {
    /// `virtualMachine`.
    VirtualMachine,
    /// `docker`.
    Docker,
    /// `sandboxUser`.
    SandboxUser,
    /// `sandboxYou`.
    SandboxYou,
    /// `unisolated`.
    Unisolated,
    /// `unavailable`.
    Unavailable,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl TaskListReplyTaskPlace {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::VirtualMachine,
        Self::Docker,
        Self::SandboxUser,
        Self::SandboxYou,
        Self::Unisolated,
        Self::Unavailable,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::VirtualMachine => "virtualMachine",
            Self::Docker => "docker",
            Self::SandboxUser => "sandboxUser",
            Self::SandboxYou => "sandboxYou",
            Self::Unisolated => "unisolated",
            Self::Unavailable => "unavailable",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for TaskListReplyTaskPlace {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "virtualMachine" => Self::VirtualMachine,
            "docker" => Self::Docker,
            "sandboxUser" => Self::SandboxUser,
            "sandboxYou" => Self::SandboxYou,
            "unisolated" => Self::Unisolated,
            "unavailable" => Self::Unavailable,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<TaskListReplyTaskPlace> for String {
    fn from(value: TaskListReplyTaskPlace) -> Self {
        value.as_str().to_owned()
    }
}

/// `TaskLogReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskLogReply {
    /// `lines`.
    pub lines: Vec<String>,
    /// `truncated`.
    pub truncated: bool,
}

/// `TaskNameRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskNameRequest {
    /// `name`.
    pub name: String,
}

/// `TaskPreviewReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskPreviewReply {
    /// `nextRuns`.
    #[serde(rename = "nextRuns")]
    pub next_runs: Vec<Iso8601Date>,
    /// `placeProblem`.
    #[serde(rename = "placeProblem", skip_serializing_if = "Option::is_none")]
    pub place_problem: Option<String>,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `secretsProblem`.
    #[serde(rename = "secretsProblem", skip_serializing_if = "Option::is_none")]
    pub secrets_problem: Option<String>,
    /// `storedSecrets`.
    #[serde(rename = "storedSecrets")]
    pub stored_secrets: Vec<String>,
}

/// `TaskPreviewRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskPreviewRequest {
    /// `replaces`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub replaces: Option<String>,
    /// `task`.
    pub task: ConfiguredTask,
}

/// `TaskRunIDRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskRunIdRequest {
    /// `id`.
    pub id: String,
}

/// `TaskRunRecord`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskRunRecord {
    /// `artifacts`.
    pub artifacts: Vec<TaskRunRecordArtifact>,
    /// `attempts`.
    pub attempts: i64,
    /// `endedAt`.
    #[serde(rename = "endedAt", skip_serializing_if = "Option::is_none")]
    pub ended_at: Option<Iso8601Date>,
    /// `exitCode`.
    #[serde(rename = "exitCode", skip_serializing_if = "Option::is_none")]
    pub exit_code: Option<i64>,
    /// `id`.
    pub id: String,
    /// `reason`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub reason: Option<TaskRunRecordReason>,
    /// `startedAt`.
    #[serde(rename = "startedAt")]
    pub started_at: Iso8601Date,
    /// `status`.
    pub status: TaskRunRecordStatus,
    /// `task`.
    pub task: String,
    /// `trigger`.
    pub trigger: TaskRunRecordTrigger,
    /// `waitingFor`.
    #[serde(rename = "waitingFor", skip_serializing_if = "Option::is_none")]
    pub waiting_for: Option<String>,
}

/// `TaskRunRecordArtifact`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskRunRecordArtifact {
    /// `bytes`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub bytes: Option<i64>,
    /// `path`.
    pub path: String,
}

/// `TaskRunRecordReason`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskRunRecordReason {
    /// `code`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub code: Option<i64>,
    /// `count`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub count: Option<i64>,
    /// `kind`.
    pub kind: TaskRunRecordReasonKind,
    /// `limitSeconds`.
    #[serde(rename = "limitSeconds", skip_serializing_if = "Option::is_none")]
    pub limit_seconds: Option<i64>,
    /// `message`.
    pub message: String,
    /// `since`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub since: Option<Iso8601Date>,
}

/// `TaskRunRecordReasonKind`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum TaskRunRecordReasonKind {
    /// `exited`.
    Exited,
    /// `timedOut`.
    TimedOut,
    /// `cancelled`.
    Cancelled,
    /// `interrupted`.
    Interrupted,
    /// `overlapped`.
    Overlapped,
    /// `queueFull`.
    QueueFull,
    /// `missed`.
    Missed,
    /// `failed`.
    Failed,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl TaskRunRecordReasonKind {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::Exited,
        Self::TimedOut,
        Self::Cancelled,
        Self::Interrupted,
        Self::Overlapped,
        Self::QueueFull,
        Self::Missed,
        Self::Failed,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Exited => "exited",
            Self::TimedOut => "timedOut",
            Self::Cancelled => "cancelled",
            Self::Interrupted => "interrupted",
            Self::Overlapped => "overlapped",
            Self::QueueFull => "queueFull",
            Self::Missed => "missed",
            Self::Failed => "failed",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for TaskRunRecordReasonKind {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "exited" => Self::Exited,
            "timedOut" => Self::TimedOut,
            "cancelled" => Self::Cancelled,
            "interrupted" => Self::Interrupted,
            "overlapped" => Self::Overlapped,
            "queueFull" => Self::QueueFull,
            "missed" => Self::Missed,
            "failed" => Self::Failed,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<TaskRunRecordReasonKind> for String {
    fn from(value: TaskRunRecordReasonKind) -> Self {
        value.as_str().to_owned()
    }
}

/// `TaskRunRecordStatus`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum TaskRunRecordStatus {
    /// `running`.
    Running,
    /// `succeeded`.
    Succeeded,
    /// `failed`.
    Failed,
    /// `timedOut`.
    TimedOut,
    /// `cancelled`.
    Cancelled,
    /// `skipped`.
    Skipped,
    /// `missed`.
    Missed,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl TaskRunRecordStatus {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::Running,
        Self::Succeeded,
        Self::Failed,
        Self::TimedOut,
        Self::Cancelled,
        Self::Skipped,
        Self::Missed,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Running => "running",
            Self::Succeeded => "succeeded",
            Self::Failed => "failed",
            Self::TimedOut => "timedOut",
            Self::Cancelled => "cancelled",
            Self::Skipped => "skipped",
            Self::Missed => "missed",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for TaskRunRecordStatus {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "running" => Self::Running,
            "succeeded" => Self::Succeeded,
            "failed" => Self::Failed,
            "timedOut" => Self::TimedOut,
            "cancelled" => Self::Cancelled,
            "skipped" => Self::Skipped,
            "missed" => Self::Missed,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<TaskRunRecordStatus> for String {
    fn from(value: TaskRunRecordStatus) -> Self {
        value.as_str().to_owned()
    }
}

/// `TaskRunRecordTrigger`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum TaskRunRecordTrigger {
    /// `schedule`.
    Schedule,
    /// `manual`.
    Manual,
    /// `catch-up`.
    CatchUp,
    /// `check`.
    Check,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl TaskRunRecordTrigger {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Schedule, Self::Manual, Self::CatchUp, Self::Check];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Schedule => "schedule",
            Self::Manual => "manual",
            Self::CatchUp => "catch-up",
            Self::Check => "check",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for TaskRunRecordTrigger {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "schedule" => Self::Schedule,
            "manual" => Self::Manual,
            "catch-up" => Self::CatchUp,
            "check" => Self::Check,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<TaskRunRecordTrigger> for String {
    fn from(value: TaskRunRecordTrigger) -> Self {
        value.as_str().to_owned()
    }
}

/// `TaskSaveReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskSaveReply {
    /// `outcome`.
    pub outcome: ConfigEditReplyOutcome,
}

/// `TaskSaveRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskSaveRequest {
    /// `replaces`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub replaces: Option<String>,
    /// `revision`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub revision: Option<String>,
    /// `secretValues`.
    #[serde(rename = "secretValues", skip_serializing_if = "Option::is_none")]
    pub secret_values: Option<Vec<TaskSecretValue>>,
    /// `task`.
    pub task: ConfiguredTask,
}

/// `TaskSecretValue`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TaskSecretValue {
    /// `item`.
    pub item: String,
    /// `secret`.
    pub secret: SecretText,
}

/// `TelemetryStatus`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TelemetryStatus {
    /// `enabled`.
    pub enabled: bool,
    /// `endpoints`.
    pub endpoints: BTreeMap<String, String>,
    /// `exportFailures`.
    #[serde(rename = "exportFailures")]
    pub export_failures: i64,
    /// `jobAttributes`.
    #[serde(rename = "jobAttributes")]
    pub job_attributes: Vec<String>,
    /// `lastFailure`.
    #[serde(rename = "lastFailure", skip_serializing_if = "Option::is_none")]
    pub last_failure: Option<String>,
    /// `lastFailureAt`.
    #[serde(rename = "lastFailureAt", skip_serializing_if = "Option::is_none")]
    pub last_failure_at: Option<ReferenceDate>,
    /// `otlpProtocol`.
    #[serde(rename = "otlpProtocol", skip_serializing_if = "Option::is_none")]
    pub otlp_protocol: Option<String>,
    /// `persist`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub persist: Option<bool>,
    /// `prometheus`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub prometheus: Option<String>,
    /// `samplingRatio`.
    #[serde(rename = "samplingRatio", skip_serializing_if = "Option::is_none")]
    pub sampling_ratio: Option<f64>,
    /// `signals`.
    pub signals: Vec<String>,
    /// `startedAt`.
    #[serde(rename = "startedAt", skip_serializing_if = "Option::is_none")]
    pub started_at: Option<ReferenceDate>,
}

/// `TokenReplaceRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct TokenReplaceRequest {
    /// `pat`.
    pub pat: SecretText,
}

/// `ToolchainBenchRow`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ToolchainBenchRow {
    /// `installMs`.
    #[serde(rename = "installMs", skip_serializing_if = "Option::is_none")]
    pub install_ms: Option<f64>,
    /// `installer`.
    pub installer: String,
    /// `note`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub note: Option<String>,
    /// `platform`.
    pub platform: String,
    /// `runtime`.
    pub runtime: String,
    /// `skipReason`.
    #[serde(rename = "skipReason", skip_serializing_if = "Option::is_none")]
    pub skip_reason: Option<String>,
    /// `status`.
    pub status: BenchmarkOutcome,
    /// `tool`.
    pub tool: String,
    /// `verifyMs`.
    #[serde(rename = "verifyMs", skip_serializing_if = "Option::is_none")]
    pub verify_ms: Option<f64>,
    /// `workload`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub workload: Option<String>,
    /// `workloadMs`.
    #[serde(rename = "workloadMs", skip_serializing_if = "Option::is_none")]
    pub workload_ms: Option<f64>,
}

/// `ToolchainsBaseImage`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ToolchainsBaseImage {
    /// `name`.
    pub name: String,
    /// `runtime`.
    pub runtime: RuntimeId,
}

/// `ToolchainsCatalogEntry`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ToolchainsCatalogEntry {
    /// `category`.
    pub category: String,
    /// `defaultVersion`.
    #[serde(rename = "defaultVersion", skip_serializing_if = "Option::is_none")]
    pub default_version: Option<String>,
    /// `id`.
    pub id: String,
    /// `linux`.
    pub linux: bool,
    /// `macos`.
    pub macos: bool,
    /// `requires`.
    pub requires: Vec<String>,
    /// `spec`.
    pub spec: String,
    /// `summary`.
    pub summary: String,
    /// `takesVersion`.
    #[serde(rename = "takesVersion")]
    pub takes_version: bool,
}

/// `ToolchainsFinding`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ToolchainsFinding {
    /// `reason`.
    pub reason: String,
    /// `source`.
    pub source: String,
    /// `spec`.
    pub spec: String,
}

/// `ToolchainsImage`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ToolchainsImage {
    /// `contents`.
    pub contents: String,
    /// `lastUsed`.
    #[serde(rename = "lastUsed", skip_serializing_if = "Option::is_none")]
    pub last_used: Option<ReferenceDate>,
    /// `name`.
    pub name: String,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `sizeGB`.
    #[serde(rename = "sizeGB", skip_serializing_if = "Option::is_none")]
    pub size_gb: Option<i64>,
    /// `state`.
    pub state: ToolchainsImageState,
}

/// `ToolchainsImageState`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ToolchainsImageState {
    /// `ready`.
    Ready,
    /// `building`.
    Building,
    /// `missing`.
    Missing,
    /// `failed`.
    Failed,
    /// `unclear`.
    Unclear,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ToolchainsImageState {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Ready, Self::Building, Self::Missing, Self::Failed, Self::Unclear];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Ready => "ready",
            Self::Building => "building",
            Self::Missing => "missing",
            Self::Failed => "failed",
            Self::Unclear => "unclear",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ToolchainsImageState {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "ready" => Self::Ready,
            "building" => Self::Building,
            "missing" => Self::Missing,
            "failed" => Self::Failed,
            "unclear" => Self::Unclear,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ToolchainsImageState> for String {
    fn from(value: ToolchainsImageState) -> Self {
        value.as_str().to_owned()
    }
}

/// `ToolchainsInspectReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ToolchainsInspectReply {
    /// `repos`.
    pub repos: Vec<ToolchainsInspection>,
}

/// `ToolchainsInspectRequest`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ToolchainsInspectRequest {
    /// `project`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub project: Option<String>,
    /// `ref`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub r#ref: Option<String>,
}

/// `ToolchainsInspection`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ToolchainsInspection {
    /// `account`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub account: Option<String>,
    /// `advice`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub advice: Option<String>,
    /// `declared`.
    pub declared: ToolchainsSet,
    /// `findings`.
    pub findings: Vec<ToolchainsFinding>,
    /// `hasRepoFile`.
    #[serde(rename = "hasRepoFile")]
    pub has_repo_file: bool,
    /// `missing`.
    pub missing: ToolchainsSet,
    /// `pattern`.
    pub pattern: String,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `recommended`.
    pub recommended: ToolchainsSet,
    /// `recommendedYaml`.
    #[serde(rename = "recommendedYaml")]
    pub recommended_yaml: String,
    /// `repoFileProblem`.
    #[serde(rename = "repoFileProblem", skip_serializing_if = "Option::is_none")]
    pub repo_file_problem: Option<String>,
    /// `repository`.
    pub repository: String,
    /// `unmatched`.
    pub unmatched: Vec<String>,
}

/// `ToolchainsOverviewReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ToolchainsOverviewReply {
    /// `baseImages`.
    #[serde(rename = "baseImages")]
    pub base_images: Vec<ToolchainsBaseImage>,
    /// `catalog`.
    pub catalog: Vec<ToolchainsCatalogEntry>,
    /// `problem`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub problem: Option<String>,
    /// `projectImages`.
    #[serde(rename = "projectImages")]
    pub project_images: bool,
    /// `repoFileImages`.
    #[serde(rename = "repoFileImages")]
    pub repo_file_images: Vec<ToolchainsImage>,
    /// `repos`.
    pub repos: Vec<ToolchainsProject>,
}

/// `ToolchainsProject`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ToolchainsProject {
    /// `baseImage`.
    #[serde(rename = "baseImage", skip_serializing_if = "Option::is_none")]
    pub base_image: Option<String>,
    /// `brew`.
    pub brew: Vec<String>,
    /// `images`.
    pub images: Vec<ToolchainsImage>,
    /// `pattern`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pattern: Option<String>,
    /// `shareCache`.
    #[serde(rename = "shareCache")]
    pub share_cache: bool,
    /// `source`.
    pub source: ToolchainsSource,
    /// `specs`.
    pub specs: Vec<String>,
    /// `stacks`.
    pub stacks: Vec<String>,
}

/// `ToolchainsSet`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct ToolchainsSet {
    /// `specs`.
    pub specs: Vec<String>,
    /// `stacks`.
    pub stacks: Vec<String>,
}

/// `ToolchainsSource`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ToolchainsSource {
    /// `repoFile`.
    RepoFile,
    /// `project`.
    Project,
    /// `none`.
    None,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ToolchainsSource {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::RepoFile, Self::Project, Self::None];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::RepoFile => "repoFile",
            Self::Project => "project",
            Self::None => "none",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ToolchainsSource {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "repoFile" => Self::RepoFile,
            "project" => Self::Project,
            "none" => Self::None,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ToolchainsSource> for String {
    fn from(value: ToolchainsSource) -> Self {
        value.as_str().to_owned()
    }
}

/// `VMDeleteRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct VmDeleteRequest {
    /// `id`.
    pub id: String,
}

/// `VMPhase`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum VmPhase {
    /// `cloning`.
    Cloning,
    /// `booting`.
    Booting,
    /// `registering`.
    Registering,
    /// `warm`.
    Warm,
    /// `ready`.
    Ready,
    /// `busy`.
    Busy,
    /// `deleting`.
    Deleting,
    /// `failed`.
    Failed,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl VmPhase {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::Cloning,
        Self::Booting,
        Self::Registering,
        Self::Warm,
        Self::Ready,
        Self::Busy,
        Self::Deleting,
        Self::Failed,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Cloning => "cloning",
            Self::Booting => "booting",
            Self::Registering => "registering",
            Self::Warm => "warm",
            Self::Ready => "ready",
            Self::Busy => "busy",
            Self::Deleting => "deleting",
            Self::Failed => "failed",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for VmPhase {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "cloning" => Self::Cloning,
            "booting" => Self::Booting,
            "registering" => Self::Registering,
            "warm" => Self::Warm,
            "ready" => Self::Ready,
            "busy" => Self::Busy,
            "deleting" => Self::Deleting,
            "failed" => Self::Failed,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<VmPhase> for String {
    fn from(value: VmPhase) -> Self {
        value.as_str().to_owned()
    }
}

/// `VMRecord`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct VmRecord {
    /// `awaitingJob`.
    #[serde(rename = "awaitingJob", skip_serializing_if = "Option::is_none")]
    pub awaiting_job: Option<bool>,
    /// `cpus`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cpus: Option<i64>,
    /// `createdAt`.
    #[serde(rename = "createdAt")]
    pub created_at: ReferenceDate,
    /// `error`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<String>,
    /// `id`.
    pub id: String,
    /// `image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<String>,
    /// `ip`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ip: Option<String>,
    /// `isolation`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub isolation: Option<String>,
    /// `job`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub job: Option<String>,
    /// `memoryGB`.
    #[serde(rename = "memoryGB", skip_serializing_if = "Option::is_none")]
    pub memory_gb: Option<i64>,
    /// `outsideRunner`.
    #[serde(rename = "outsideRunner", skip_serializing_if = "Option::is_none")]
    pub outside_runner: Option<bool>,
    /// `phase`.
    pub phase: VmPhase,
    /// `platform`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub platform: Option<String>,
    /// `pool`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pool: Option<String>,
    /// `pooled`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pooled: Option<bool>,
    /// `repos`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repos: Option<Vec<String>>,
    /// `retiring`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub retiring: Option<bool>,
    /// `runnerName`.
    #[serde(rename = "runnerName", skip_serializing_if = "Option::is_none")]
    pub runner_name: Option<String>,
    /// `runnerSudo`.
    #[serde(rename = "runnerSudo", skip_serializing_if = "Option::is_none")]
    pub runner_sudo: Option<bool>,
    /// `runners`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runners: Option<i64>,
    /// `runningJobs`.
    #[serde(rename = "runningJobs", skip_serializing_if = "Option::is_none")]
    pub running_jobs: Option<Vec<RunningJobStamp>>,
    /// `runtime`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runtime: Option<String>,
    /// `sandbox`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub sandbox: Option<bool>,
    /// `softnet`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub softnet: Option<bool>,
    /// `unattributedReason`.
    #[serde(rename = "unattributedReason", skip_serializing_if = "Option::is_none")]
    pub unattributed_reason: Option<String>,
    /// `updatedAt`.
    #[serde(rename = "updatedAt")]
    pub updated_at: ReferenceDate,
    /// `usage`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub usage: Option<ResourceUsage>,
}

/// `VideoCreateRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct VideoCreateRequest {
    /// `repository`.
    pub repository: String,
    /// `video`.
    pub video: String,
}

/// `VideoMusicAddReply`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct VideoMusicAddReply {
    /// `credit`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub credit: Option<String>,
    /// `file`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub file: Option<String>,
    /// `lines`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub lines: Option<String>,
}

/// `VideoMusicAddRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct VideoMusicAddRequest {
    /// `allowAttribution`.
    #[serde(rename = "allowAttribution", skip_serializing_if = "Option::is_none")]
    pub allow_attribution: Option<bool>,
    /// `repository`.
    pub repository: String,
    /// `track`.
    pub track: String,
    /// `video`.
    pub video: String,
    /// `volume`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub volume: Option<f64>,
}

/// `VideoMusicSearchReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct VideoMusicSearchReply {
    /// `tracks`.
    pub tracks: Vec<VideoMusicTrack>,
    /// `warning`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub warning: Option<String>,
}

/// `VideoMusicSearchRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct VideoMusicSearchRequest {
    /// `allowAttribution`.
    #[serde(rename = "allowAttribution", skip_serializing_if = "Option::is_none")]
    pub allow_attribution: Option<bool>,
    /// `query`.
    pub query: String,
}

/// `VideoMusicTrack`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct VideoMusicTrack {
    /// `builtIn`.
    #[serde(rename = "builtIn")]
    pub built_in: bool,
    /// `creator`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub creator: Option<String>,
    /// `durationSeconds`.
    #[serde(rename = "durationSeconds", skip_serializing_if = "Option::is_none")]
    pub duration_seconds: Option<f64>,
    /// `id`.
    pub id: String,
    /// `license`.
    pub license: String,
    /// `page`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub page: Option<String>,
    /// `source`.
    pub source: String,
    /// `title`.
    pub title: String,
}

/// `VideoMusicUse`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct VideoMusicUse {
    /// `track`.
    pub track: String,
    /// `video`.
    pub video: String,
    /// `volume`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub volume: Option<f64>,
}

/// `VideoProjectsReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct VideoProjectsReply {
    /// `music`.
    pub music: Vec<VideoMusicUse>,
    /// `outputPath`.
    #[serde(rename = "outputPath")]
    pub output_path: String,
    /// `repository`.
    pub repository: String,
    /// `savedTracks`.
    #[serde(rename = "savedTracks")]
    pub saved_tracks: Vec<VideoSavedTrack>,
    /// `videos`.
    pub videos: Vec<String>,
}

/// `VideoProjectsRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct VideoProjectsRequest {
    /// `repository`.
    pub repository: String,
}

/// `VideoSavedTrack`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct VideoSavedTrack {
    /// `creator`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub creator: Option<String>,
    /// `file`.
    pub file: String,
    /// `license`.
    pub license: String,
    /// `page`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub page: Option<String>,
    /// `source`.
    pub source: String,
    /// `title`.
    pub title: String,
    /// `usedBy`.
    #[serde(rename = "usedBy")]
    pub used_by: Vec<String>,
}

/// `VolumeDeleteRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct VolumeDeleteRequest {
    /// `name`.
    pub name: String,
    /// `runtime`.
    pub runtime: RuntimeId,
}

/// `WorkflowReadJob`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct WorkflowReadJob {
    /// `id`.
    pub id: String,
    /// `name`.
    pub name: String,
    /// `runsOn`.
    #[serde(rename = "runsOn")]
    pub runs_on: String,
    /// `steps`.
    pub steps: i64,
    /// `unsupported`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub unsupported: Option<String>,
}

/// `WorkflowReadReply`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct WorkflowReadReply {
    /// `folder`.
    pub folder: String,
    /// `jobs`.
    pub jobs: Vec<WorkflowReadJob>,
    /// `name`.
    pub name: String,
    /// `path`.
    pub path: String,
}

/// `WorkflowReadRequest`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct WorkflowReadRequest {
    /// `path`.
    pub path: String,
}

/// `WorkflowTestJob`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct WorkflowTestJob {
    /// `durationSeconds`.
    #[serde(rename = "durationSeconds", skip_serializing_if = "Option::is_none")]
    pub duration_seconds: Option<i64>,
    /// `id`.
    pub id: String,
    /// `name`.
    pub name: String,
    /// `state`.
    pub state: PipelineStepState,
}

/// `WorkflowTestOutcome`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum WorkflowTestOutcome {
    /// `succeeded`.
    Succeeded,
    /// `partial`.
    Partial,
    /// `failed`.
    Failed,
    /// `skipped`.
    Skipped,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl WorkflowTestOutcome {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Succeeded, Self::Partial, Self::Failed, Self::Skipped];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Succeeded => "succeeded",
            Self::Partial => "partial",
            Self::Failed => "failed",
            Self::Skipped => "skipped",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for WorkflowTestOutcome {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "succeeded" => Self::Succeeded,
            "partial" => Self::Partial,
            "failed" => Self::Failed,
            "skipped" => Self::Skipped,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<WorkflowTestOutcome> for String {
    fn from(value: WorkflowTestOutcome) -> Self {
        value.as_str().to_owned()
    }
}

/// `WorkflowTestStatus`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
pub struct WorkflowTestStatus {
    /// `jobs`.
    pub jobs: Vec<WorkflowTestJob>,
    /// `notices`.
    pub notices: Vec<String>,
    /// `outcome`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub outcome: Option<WorkflowTestOutcome>,
    /// `path`.
    pub path: String,
    /// `unsupportedSkips`.
    #[serde(rename = "unsupportedSkips")]
    pub unsupported_skips: Vec<String>,
}

/// The protocol number these types describe.
pub const PROTOCOL: i64 = 1;

/// Every method, by name.
pub const METHODS: &[MethodSpec] = &[
    MethodSpec {
        method: RpcMethod::AlertsTest,
        gated: false,
        request: Some(PayloadSpec::required("AlertsTestRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::AllowOwnUserSandbox,
        gated: true,
        request: Some(PayloadSpec::required("AllowOwnUserSandboxRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::BenchCancel,
        gated: false,
        request: Some(PayloadSpec::optional("BenchStatusRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::BenchReport,
        gated: false,
        request: Some(PayloadSpec::required("BenchReportRequest")),
        response: Some(PayloadSpec::required("BenchmarkReport")),
    },
    MethodSpec {
        method: RpcMethod::BenchReports,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("BenchReportsReply")),
    },
    MethodSpec {
        method: RpcMethod::BenchStart,
        gated: true,
        request: Some(PayloadSpec::required("BenchmarkOptions")),
        response: Some(PayloadSpec::required("BenchStartReply")),
    },
    MethodSpec {
        method: RpcMethod::BenchStatus,
        gated: false,
        request: Some(PayloadSpec::optional("BenchStatusRequest")),
        response: Some(PayloadSpec::required("BenchmarkRunStatus")),
    },
    MethodSpec {
        method: RpcMethod::CancelTasks,
        gated: false,
        request: None,
        response: None,
    },
    MethodSpec {
        method: RpcMethod::ConfigEdit,
        gated: true,
        request: Some(PayloadSpec::required("ConfigEditRequest")),
        response: Some(PayloadSpec::required("ConfigEditReply")),
    },
    MethodSpec {
        method: RpcMethod::ConfigGet,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("ConfigReply")),
    },
    MethodSpec {
        method: RpcMethod::ConfigValidate,
        gated: false,
        request: Some(PayloadSpec::optional("ConfigValidateRequest")),
        response: Some(PayloadSpec::required("ConfigValidation")),
    },
    MethodSpec {
        method: RpcMethod::ContainerDelete,
        gated: true,
        request: Some(PayloadSpec::required("ContainerRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::ContainerRestart,
        gated: true,
        request: Some(PayloadSpec::required("ContainerRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::ContainerStart,
        gated: true,
        request: Some(PayloadSpec::required("ContainerRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::ContainerStop,
        gated: true,
        request: Some(PayloadSpec::required("ContainerRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::ContainersList,
        gated: false,
        request: Some(PayloadSpec::optional("ContainersListRequest")),
        response: Some(PayloadSpec::required("ContainersListReply")),
    },
    MethodSpec {
        method: RpcMethod::CredentialDelete,
        gated: true,
        request: Some(PayloadSpec::required("CredentialDeleteRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::CredentialRepair,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("CredentialRepairReply")),
    },
    MethodSpec {
        method: RpcMethod::CredentialSet,
        gated: true,
        request: Some(PayloadSpec::required("CredentialSetRequest")),
        response: Some(PayloadSpec::required("CredentialSetReply")),
    },
    MethodSpec {
        method: RpcMethod::CredentialStatus,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("CredentialStatusReply")),
    },
    MethodSpec {
        method: RpcMethod::DeleteVm,
        gated: true,
        request: Some(PayloadSpec::required("VMDeleteRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::Doctor,
        gated: false,
        request: Some(PayloadSpec::optional("DoctorRequest")),
        response: Some(PayloadSpec::required("DoctorReply")),
    },
    MethodSpec {
        method: RpcMethod::Drain,
        gated: true,
        request: None,
        response: None,
    },
    MethodSpec {
        method: RpcMethod::EtaClear,
        gated: true,
        request: Some(PayloadSpec::required("ETAStoreRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::EtaRebuild,
        gated: true,
        request: Some(PayloadSpec::required("ETAStoreRequest")),
        response: Some(PayloadSpec::required("ETARebuildReply")),
    },
    MethodSpec {
        method: RpcMethod::EtaStatus,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("ETAStatus")),
    },
    MethodSpec {
        method: RpcMethod::ForgeProbe,
        gated: false,
        request: Some(PayloadSpec::required("ForgeProbeRequest")),
        response: Some(PayloadSpec::required("ForgeProbeReply")),
    },
    MethodSpec {
        method: RpcMethod::HealingApprove,
        gated: true,
        request: Some(PayloadSpec::required("HealingEventRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::HealingDismiss,
        gated: true,
        request: Some(PayloadSpec::required("HealingEventRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::HealingStatus,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("HealingSnapshot")),
    },
    MethodSpec {
        method: RpcMethod::HostInfo,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("HostInfoReply")),
    },
    MethodSpec {
        method: RpcMethod::IsolationStatus,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("IsolationStatusReply")),
    },
    MethodSpec {
        method: RpcMethod::JobCancel,
        gated: false,
        request: Some(PayloadSpec::required("JobCancelRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::JobStart,
        gated: false,
        request: Some(PayloadSpec::required("JobStartRequest")),
        response: Some(PayloadSpec::required("JobStartReply")),
    },
    MethodSpec {
        method: RpcMethod::JobStatus,
        gated: false,
        request: Some(PayloadSpec::optional("JobStatusRequest")),
        response: Some(PayloadSpec::optional("JobStatusReply")),
    },
    MethodSpec {
        method: RpcMethod::Library,
        gated: false,
        request: Some(PayloadSpec::optional("LibraryRequest")),
        response: Some(PayloadSpec::required("LibraryReply")),
    },
    MethodSpec {
        method: RpcMethod::LibraryDelete,
        gated: false,
        request: Some(PayloadSpec::required("LibraryDeleteRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::LibraryImage,
        gated: false,
        request: Some(PayloadSpec::required("LibraryImageRequest")),
        response: Some(PayloadSpec::required("LibraryImageReply")),
    },
    MethodSpec {
        method: RpcMethod::LibrarySavePlan,
        gated: false,
        request: Some(PayloadSpec::required("LibrarySavePlanRequest")),
        response: Some(PayloadSpec::required("LibrarySavePlanReply")),
    },
    MethodSpec {
        method: RpcMethod::LibrarySignIn,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("LibrarySignInReply")),
    },
    MethodSpec {
        method: RpcMethod::LibrarySignInCancel,
        gated: false,
        request: None,
        response: None,
    },
    MethodSpec {
        method: RpcMethod::LibrarySignInStatus,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("LibrarySignInStatusReply")),
    },
    MethodSpec {
        method: RpcMethod::LibrarySignOut,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("LibrarySignOutReply")),
    },
    MethodSpec {
        method: RpcMethod::LibraryUsePlan,
        gated: false,
        request: Some(PayloadSpec::required("LibraryUsePlanRequest")),
        response: Some(PayloadSpec::required("LibraryUsePlanReply")),
    },
    MethodSpec {
        method: RpcMethod::Logs,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("LogEntries")),
    },
    MethodSpec {
        method: RpcMethod::Pause,
        gated: true,
        request: None,
        response: None,
    },
    MethodSpec {
        method: RpcMethod::PinImage,
        gated: false,
        request: Some(PayloadSpec::required("PinImageRequest")),
        response: Some(PayloadSpec::required("PinImageReply")),
    },
    MethodSpec {
        method: RpcMethod::PinQueuedJob,
        gated: true,
        request: Some(PayloadSpec::required("QueuedJobRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::Ping,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("PingReply")),
    },
    MethodSpec {
        method: RpcMethod::PipelineDetail,
        gated: false,
        request: Some(PayloadSpec::required("VMDeleteRequest")),
        response: Some(PayloadSpec::optional("PipelineDetail")),
    },
    MethodSpec {
        method: RpcMethod::PipelineLog,
        gated: false,
        request: Some(PayloadSpec::required("PipelineLogRequest")),
        response: Some(PayloadSpec::optional("PipelineLog")),
    },
    MethodSpec {
        method: RpcMethod::ReloadConfig,
        gated: true,
        request: None,
        response: None,
    },
    MethodSpec {
        method: RpcMethod::ReplaceAccountToken,
        gated: true,
        request: Some(PayloadSpec::required("AccountTokenReplaceRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::ReplaceForgejoToken,
        gated: true,
        request: Some(PayloadSpec::required("ForgejoTokenReplaceRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::ReplaceGiteaToken,
        gated: true,
        request: Some(PayloadSpec::required("GiteaTokenReplaceRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::ReplaceToken,
        gated: true,
        request: Some(PayloadSpec::required("TokenReplaceRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::RequeueQueuedJobs,
        gated: true,
        request: Some(PayloadSpec::required("ForgeJobsRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::Resume,
        gated: true,
        request: None,
        response: None,
    },
    MethodSpec {
        method: RpcMethod::RuntimesStatus,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("RuntimesStatusReply")),
    },
    MethodSpec {
        method: RpcMethod::SetupStatus,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("SetupStatusReply")),
    },
    MethodSpec {
        method: RpcMethod::Shutdown,
        gated: true,
        request: None,
        response: None,
    },
    MethodSpec {
        method: RpcMethod::SkipQueuedJobs,
        gated: true,
        request: Some(PayloadSpec::required("ForgeJobsRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::Start,
        gated: true,
        request: None,
        response: None,
    },
    MethodSpec {
        method: RpcMethod::Status,
        gated: false,
        request: Some(PayloadSpec::optional("StatusRequest")),
        response: Some(PayloadSpec::required("FleetStatus")),
    },
    MethodSpec {
        method: RpcMethod::Stop,
        gated: true,
        request: None,
        response: None,
    },
    MethodSpec {
        method: RpcMethod::TaskAnalyze,
        gated: false,
        request: Some(PayloadSpec::required("TaskAnalyzeRequest")),
        response: Some(PayloadSpec::required("TaskAnalyzeReply")),
    },
    MethodSpec {
        method: RpcMethod::TaskCancel,
        gated: false,
        request: Some(PayloadSpec::required("TaskRunIDRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::TaskCheck,
        gated: false,
        request: Some(PayloadSpec::required("TaskCheckRequest")),
        response: Some(PayloadSpec::required("TaskCheckReply")),
    },
    MethodSpec {
        method: RpcMethod::TaskCheckReport,
        gated: false,
        request: Some(PayloadSpec::required("TaskRunIDRequest")),
        response: Some(PayloadSpec::required("TaskCheckReportReply")),
    },
    MethodSpec {
        method: RpcMethod::TaskDetail,
        gated: false,
        request: Some(PayloadSpec::required("TaskNameRequest")),
        response: Some(PayloadSpec::required("TaskDetailReply")),
    },
    MethodSpec {
        method: RpcMethod::TaskList,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("TaskListReply")),
    },
    MethodSpec {
        method: RpcMethod::TaskLog,
        gated: false,
        request: Some(PayloadSpec::required("TaskRunIDRequest")),
        response: Some(PayloadSpec::required("TaskLogReply")),
    },
    MethodSpec {
        method: RpcMethod::TaskPreview,
        gated: false,
        request: Some(PayloadSpec::required("TaskPreviewRequest")),
        response: Some(PayloadSpec::required("TaskPreviewReply")),
    },
    MethodSpec {
        method: RpcMethod::TaskRun,
        gated: false,
        request: Some(PayloadSpec::required("TaskNameRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::TaskSave,
        gated: true,
        request: Some(PayloadSpec::required("TaskSaveRequest")),
        response: Some(PayloadSpec::required("TaskSaveReply")),
    },
    MethodSpec {
        method: RpcMethod::TaskSetEnabled,
        gated: true,
        request: Some(PayloadSpec::required("TaskEnabledRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::TelemetryStatus,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("TelemetryStatus")),
    },
    MethodSpec {
        method: RpcMethod::ToolchainsInspect,
        gated: false,
        request: Some(PayloadSpec::optional("ToolchainsInspectRequest")),
        response: Some(PayloadSpec::required("ToolchainsInspectReply")),
    },
    MethodSpec {
        method: RpcMethod::ToolchainsOverview,
        gated: false,
        request: None,
        response: Some(PayloadSpec::required("ToolchainsOverviewReply")),
    },
    MethodSpec {
        method: RpcMethod::Undrain,
        gated: true,
        request: None,
        response: None,
    },
    MethodSpec {
        method: RpcMethod::UnpinQueuedJob,
        gated: true,
        request: Some(PayloadSpec::required("QueuedJobRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::VideoCreate,
        gated: false,
        request: Some(PayloadSpec::required("VideoCreateRequest")),
        response: Some(PayloadSpec::required("VideoProjectsReply")),
    },
    MethodSpec {
        method: RpcMethod::VideoMusicAdd,
        gated: false,
        request: Some(PayloadSpec::required("VideoMusicAddRequest")),
        response: Some(PayloadSpec::required("VideoMusicAddReply")),
    },
    MethodSpec {
        method: RpcMethod::VideoMusicSearch,
        gated: false,
        request: Some(PayloadSpec::required("VideoMusicSearchRequest")),
        response: Some(PayloadSpec::required("VideoMusicSearchReply")),
    },
    MethodSpec {
        method: RpcMethod::VideoProjects,
        gated: false,
        request: Some(PayloadSpec::required("VideoProjectsRequest")),
        response: Some(PayloadSpec::required("VideoProjectsReply")),
    },
    MethodSpec {
        method: RpcMethod::VolumeDelete,
        gated: true,
        request: Some(PayloadSpec::required("VolumeDeleteRequest")),
        response: None,
    },
    MethodSpec {
        method: RpcMethod::WorkflowRead,
        gated: false,
        request: Some(PayloadSpec::required("WorkflowReadRequest")),
        response: Some(PayloadSpec::required("WorkflowReadReply")),
    },
];
