// Generated from docs/schema/config.schema.json by tests/codegen. Do not edit.
//! The keys of `config.yaml`: `docs/schema/config.schema.json`.
//!
//! The types hold the shape only. Every key is optional and no value is checked: that is the loader's work, and
//! `docs/schema/README.md` lists its rules.
#![allow(clippy::struct_excessive_bools, reason = "the fields mirror the schema")]

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};

use crate::{Scalar, Toggle};

/// The whole file.
///
/// Keys without a field, because the schema only accepts them empty: `forgejo`, `gitea`, `provision_script`, `repo`, `strict_runners_per_vm`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct Config {
    /// `accounts`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub accounts: Option<Vec<ConfigAccount>>,
    /// `alerts`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub alerts: Option<ConfigAlerts>,
    /// `auto_resume`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub auto_resume: Option<Toggle>,
    /// `autostart`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub autostart: Option<Toggle>,
    /// `base_image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub base_image: Option<Scalar>,
    /// `container`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub container: Option<ConfigContainer>,
    /// `container_app_root`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub container_app_root: Option<String>,
    /// `disk_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub disk_gb: Option<i64>,
    /// `docker`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub docker: Option<ConfigDocker>,
    /// `eta`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub eta: Option<ConfigEta>,
    /// `healing`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub healing: Option<ConfigHealing>,
    /// `image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<Scalar>,
    /// `image_bake_timeout`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image_bake_timeout: Option<Scalar>,
    /// `image_labels`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image_labels: Option<Vec<Option<Scalar>>>,
    /// `image_min_idle`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image_min_idle: Option<i64>,
    /// `image_updates`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image_updates: Option<ConfigImageUpdates>,
    /// `images`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub images: Option<Vec<ConfigImage>>,
    /// `isolation`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub isolation: Option<String>,
    /// `job_resources`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub job_resources: Option<ConfigJobResources>,
    /// `labels`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub labels: Option<Vec<Option<Scalar>>>,
    /// `max_project_images`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max_project_images: Option<i64>,
    /// `max_runners`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max_runners: Option<i64>,
    /// `min_runners`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub min_runners: Option<i64>,
    /// `placement`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub placement: Option<ConfigPlacement>,
    /// `poll_interval`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub poll_interval: Option<i64>,
    /// `projects`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub projects: Option<Vec<ConfigProject>>,
    /// `registry_cache_path`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub registry_cache_path: Option<String>,
    /// `reserve`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub reserve: Option<ConfigReserve>,
    /// `runner_sandbox`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runner_sandbox: Option<Toggle>,
    /// `runner_user_sudo`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runner_user_sudo: Option<Toggle>,
    /// `runners_per_vm`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runners_per_vm: Option<i64>,
    /// `runtimes`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runtimes: Option<ConfigRuntimes>,
    /// `tart`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub tart: Option<ConfigTart>,
    /// `tart_cache`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub tart_cache: Option<ConfigTartCache>,
    /// `tart_home`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub tart_home: Option<String>,
    /// `tart_path`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub tart_path: Option<Scalar>,
    /// `tart_softnet`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub tart_softnet: Option<Toggle>,
    /// `tasks`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub tasks: Option<Vec<ConfigTask>>,
    /// `telemetry`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub telemetry: Option<ConfigTelemetry>,
    /// `token_ttl`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub token_ttl: Option<i64>,
    /// `toolchain_cache`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub toolchain_cache: Option<ConfigToolchainCache>,
    /// `toolchain_cache_path`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub toolchain_cache_path: Option<String>,
    /// `toolchains`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub toolchains: Option<ConfigToolchains>,
    /// `version`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub version: Option<i64>,
    /// `vm`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub vm: Option<ConfigVm>,
    /// `vm_boot_timeout`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub vm_boot_timeout: Option<i64>,
    /// `warm_max_age_minutes`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub warm_max_age_minutes: Option<i64>,
    /// `warm_pool`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub warm_pool: Option<i64>,
}

/// `accounts[]`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigAccount {
    /// `allow_insecure_http`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub allow_insecure_http: Option<Toggle>,
    /// `forge`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub forge: Option<ConfigAccountForge>,
    /// `instance`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub instance: Option<Scalar>,
    /// `isolation`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub isolation: Option<String>,
    /// `labels`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub labels: Option<Vec<Option<Scalar>>>,
    /// `name`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub name: Option<Scalar>,
    /// `scale_set`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub scale_set: Option<ConfigAccountScaleSet>,
    /// `scope`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub scope: Option<Scalar>,
}

/// `accounts[].forge`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigAccountForge {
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

impl ConfigAccountForge {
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

impl From<String> for ConfigAccountForge {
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

impl From<ConfigAccountForge> for String {
    fn from(value: ConfigAccountForge) -> Self {
        value.as_str().to_owned()
    }
}

/// `accounts[].scale_set`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigAccountScaleSet {
    /// `name`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub name: Option<Scalar>,
    /// `runner_group`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runner_group: Option<Scalar>,
}

/// `alerts`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigAlerts {
    /// `cooldown_seconds`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cooldown_seconds: Option<i64>,
    /// `enabled`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub enabled: Option<Toggle>,
    /// `min_severity`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub min_severity: Option<ConfigAlertsMinSeverity>,
    /// `notify_on_resolve`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub notify_on_resolve: Option<Toggle>,
    /// `webhook`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub webhook: Option<ConfigAlertsWebhook>,
    /// `webhooks`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub webhooks: Option<Vec<ConfigAlertsWebhook>>,
}

/// `alerts.min_severity`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigAlertsMinSeverity {
    /// `warning`.
    Warning,
    /// `critical`.
    Critical,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigAlertsMinSeverity {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Warning, Self::Critical];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Warning => "warning",
            Self::Critical => "critical",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigAlertsMinSeverity {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "warning" => Self::Warning,
            "critical" => Self::Critical,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigAlertsMinSeverity> for String {
    fn from(value: ConfigAlertsMinSeverity) -> Self {
        value.as_str().to_owned()
    }
}

/// `alerts.webhook`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigAlertsWebhook {
    /// `events`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub events: Option<Vec<ConfigAlertsWebhookEvent>>,
    /// `format`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub format: Option<ConfigAlertsWebhookFormat>,
    /// `headers_keychain`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub headers_keychain: Option<Scalar>,
    /// `min_severity`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub min_severity: Option<ConfigAlertsMinSeverity>,
    /// `name`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub name: Option<Scalar>,
    /// `notify_on_resolve`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub notify_on_resolve: Option<Toggle>,
    /// `url`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub url: Option<String>,
}

/// `alerts.webhook.events[]`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigAlertsWebhookEvent {
    /// `disk`.
    Disk,
    /// `credentials`.
    Credentials,
    /// `queue`.
    Queue,
    /// `spawn-backoff`.
    SpawnBackoff,
    /// `orphans`.
    Orphans,
    /// `startup`.
    Startup,
    /// `image-update`.
    ImageUpdate,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigAlertsWebhookEvent {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[
        Self::Disk,
        Self::Credentials,
        Self::Queue,
        Self::SpawnBackoff,
        Self::Orphans,
        Self::Startup,
        Self::ImageUpdate,
    ];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Disk => "disk",
            Self::Credentials => "credentials",
            Self::Queue => "queue",
            Self::SpawnBackoff => "spawn-backoff",
            Self::Orphans => "orphans",
            Self::Startup => "startup",
            Self::ImageUpdate => "image-update",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigAlertsWebhookEvent {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "disk" => Self::Disk,
            "credentials" => Self::Credentials,
            "queue" => Self::Queue,
            "spawn-backoff" => Self::SpawnBackoff,
            "orphans" => Self::Orphans,
            "startup" => Self::Startup,
            "image-update" => Self::ImageUpdate,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigAlertsWebhookEvent> for String {
    fn from(value: ConfigAlertsWebhookEvent) -> Self {
        value.as_str().to_owned()
    }
}

/// `alerts.webhook.format`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigAlertsWebhookFormat {
    /// `generic`.
    Generic,
    /// `slack`.
    Slack,
    /// `discord`.
    Discord,
    /// `ntfy`.
    Ntfy,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigAlertsWebhookFormat {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Generic, Self::Slack, Self::Discord, Self::Ntfy];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Generic => "generic",
            Self::Slack => "slack",
            Self::Discord => "discord",
            Self::Ntfy => "ntfy",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigAlertsWebhookFormat {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "generic" => Self::Generic,
            "slack" => Self::Slack,
            "discord" => Self::Discord,
            "ntfy" => Self::Ntfy,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigAlertsWebhookFormat> for String {
    fn from(value: ConfigAlertsWebhookFormat) -> Self {
        value.as_str().to_owned()
    }
}

/// `container`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigContainer {
    /// `base_image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub base_image: Option<Scalar>,
    /// `cpus`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cpus: Option<i64>,
    /// `disk_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub disk_gb: Option<i64>,
    /// `docker`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub docker: Option<ConfigContainerDockerValue>,
    /// `enabled`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub enabled: Option<Toggle>,
    /// `flags`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub flags: Option<Vec<Option<Scalar>>>,
    /// `fleet_labels`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fleet_labels: Option<Toggle>,
    /// `image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<Scalar>,
    /// `labels`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub labels: Option<Vec<Option<Scalar>>>,
    /// `memory_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub memory_gb: Option<i64>,
    /// `min_idle`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub min_idle: Option<i64>,
    /// `platform`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub platform: Option<String>,
    /// `pools`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pools: Option<BTreeMap<String, ConfigContainerPool>>,
    /// `provision_script`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub provision_script: Option<Scalar>,
    /// `registry_cache_ttl_hours`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub registry_cache_ttl_hours: Option<i64>,
    /// `toolchains`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub toolchains: Option<ConfigToolchains>,
}

/// `container.docker`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigContainerDocker {
    /// `build_cache`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub build_cache: Option<Toggle>,
    /// `build_cache_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub build_cache_gb: Option<i64>,
    /// `cache`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cache: Option<Toggle>,
}

/// `container.docker`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
#[serde(untagged)]
pub enum ConfigContainerDockerValue {
    /// Written as one value.
    Scalar(Toggle),
    /// Written as a section.
    Section(ConfigContainerDocker),
}

/// `container.pools{}`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigContainerPool {
    /// `base_image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub base_image: Option<Scalar>,
    /// `cpus`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cpus: Option<i64>,
    /// `default`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub default: Option<Toggle>,
    /// `disk_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub disk_gb: Option<i64>,
    /// `docker`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub docker: Option<ConfigContainerDockerValue>,
    /// `enabled`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub enabled: Option<Toggle>,
    /// `flags`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub flags: Option<Vec<Option<Scalar>>>,
    /// `fleet_labels`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fleet_labels: Option<Toggle>,
    /// `image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<Scalar>,
    /// `labels`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub labels: Option<Vec<Option<Scalar>>>,
    /// `max`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max: Option<i64>,
    /// `memory_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub memory_gb: Option<i64>,
    /// `min_idle`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub min_idle: Option<i64>,
    /// `platform`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub platform: Option<String>,
    /// `provision_script`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub provision_script: Option<Scalar>,
    /// `toolchains`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub toolchains: Option<ConfigToolchains>,
}

/// `docker`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigDocker {
    /// `base_image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub base_image: Option<Scalar>,
    /// `cpus`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cpus: Option<i64>,
    /// `disk_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub disk_gb: Option<i64>,
    /// `enabled`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub enabled: Option<Toggle>,
    /// `fleet_labels`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fleet_labels: Option<Toggle>,
    /// `image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<Scalar>,
    /// `max_slots`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max_slots: Option<i64>,
    /// `memory_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub memory_gb: Option<i64>,
    /// `min_idle`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub min_idle: Option<i64>,
    /// `platform`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub platform: Option<String>,
    /// `provision_script`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub provision_script: Option<Scalar>,
    /// `runtime_sandbox`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runtime_sandbox: Option<String>,
    /// `toolchains`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub toolchains: Option<ConfigToolchains>,
}

/// `eta`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigEta {
    /// `enabled`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub enabled: Option<Toggle>,
    /// `lookback_days`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub lookback_days: Option<i64>,
    /// `max_samples`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max_samples: Option<i64>,
    /// `min_samples`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub min_samples: Option<i64>,
}

/// `healing`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigHealing {
    /// `ai`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ai: Option<ConfigHealingAi>,
    /// `auto`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub auto: Option<ConfigHealingAuto>,
    /// `enabled`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub enabled: Option<Toggle>,
    /// `idle_grace`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub idle_grace: Option<i64>,
    /// `idle_reclaim`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub idle_reclaim: Option<ConfigHealingIdleReclaim>,
    /// `max_attempts`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max_attempts: Option<i64>,
    /// `ollama`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ollama: Option<ConfigHealingOllama>,
}

/// `healing.ai`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigHealingAi {
    /// `auto`.
    Auto,
    /// `off`.
    Off,
    /// `ollama`.
    Ollama,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigHealingAi {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Auto, Self::Off, Self::Ollama];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Auto => "auto",
            Self::Off => "off",
            Self::Ollama => "ollama",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigHealingAi {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "auto" => Self::Auto,
            "off" => Self::Off,
            "ollama" => Self::Ollama,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigHealingAi> for String {
    fn from(value: ConfigHealingAi) -> Self {
        value.as_str().to_owned()
    }
}

/// `healing.auto`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigHealingAuto {
    /// `safe`.
    Safe,
    /// `none`.
    None,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigHealingAuto {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Safe, Self::None];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Safe => "safe",
            Self::None => "none",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigHealingAuto {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "safe" => Self::Safe,
            "none" => Self::None,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigHealingAuto> for String {
    fn from(value: ConfigHealingAuto) -> Self {
        value.as_str().to_owned()
    }
}

/// `healing.idle_reclaim`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigHealingIdleReclaim {
    /// `auto`.
    Auto,
    /// `approval`.
    Approval,
    /// `off`.
    Off,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigHealingIdleReclaim {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Auto, Self::Approval, Self::Off];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Auto => "auto",
            Self::Approval => "approval",
            Self::Off => "off",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigHealingIdleReclaim {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "auto" => Self::Auto,
            "approval" => Self::Approval,
            "off" => Self::Off,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigHealingIdleReclaim> for String {
    fn from(value: ConfigHealingIdleReclaim) -> Self {
        value.as_str().to_owned()
    }
}

/// `healing.ollama`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigHealingOllama {
    /// `fast_model`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub fast_model: Option<Scalar>,
    /// `host`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub host: Option<Scalar>,
    /// `keep_alive`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub keep_alive: Option<Scalar>,
    /// `model`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub model: Option<Scalar>,
}

/// `images[]`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigImage {
    /// `base_image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub base_image: Option<Scalar>,
    /// `labels`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub labels: Option<Vec<Option<Scalar>>>,
    /// `min_idle`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub min_idle: Option<i64>,
    /// `name`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub name: Option<Scalar>,
    /// `provision_script`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub provision_script: Option<Scalar>,
    /// `toolchains`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub toolchains: Option<ConfigToolchains>,
    /// `update`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub update: Option<ConfigImageUpdatesMode>,
    /// `warm_pool`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub warm_pool: Option<i64>,
}

/// `image_updates`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigImageUpdates {
    /// `check_interval_hours`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub check_interval_hours: Option<i64>,
    /// `mode`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub mode: Option<ConfigImageUpdatesMode>,
    /// `quiet_minutes`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub quiet_minutes: Option<i64>,
}

/// `image_updates.mode`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigImageUpdatesMode {
    /// `off`.
    Off,
    /// `notify`.
    Notify,
    /// `approve`.
    Approve,
    /// `auto`.
    Auto,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigImageUpdatesMode {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Off, Self::Notify, Self::Approve, Self::Auto];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Off => "off",
            Self::Notify => "notify",
            Self::Approve => "approve",
            Self::Auto => "auto",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigImageUpdatesMode {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "off" => Self::Off,
            "notify" => Self::Notify,
            "approve" => Self::Approve,
            "auto" => Self::Auto,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigImageUpdatesMode> for String {
    fn from(value: ConfigImageUpdatesMode) -> Self {
        value.as_str().to_owned()
    }
}

/// `job_resources`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigJobResources {
    /// `enabled`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub enabled: Option<Toggle>,
    /// `max_cpus`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max_cpus: Option<i64>,
    /// `max_memory_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max_memory_gb: Option<i64>,
}

/// `placement`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigPlacement {
    /// `enabled`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub enabled: Option<Toggle>,
    /// `exclude`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub exclude: Option<Vec<Option<Scalar>>>,
    /// `sizes`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub sizes: Option<BTreeMap<String, ConfigPlacementSize>>,
}

/// `placement.sizes{}`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigPlacementSize {
    /// `cpus`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cpus: Option<i64>,
    /// `disk_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub disk_gb: Option<i64>,
    /// `memory_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub memory_gb: Option<i64>,
}

/// `projects[]`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigProject {
    /// `isolation`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub isolation: Option<String>,
    /// `pattern`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pattern: Option<String>,
    /// `repo_file`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repo_file: Option<Toggle>,
    /// `share_cache`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub share_cache: Option<Toggle>,
    /// `toolchains`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub toolchains: Option<ConfigToolchains>,
}

/// `reserve`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigReserve {
    /// `cpu`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cpu: Option<i64>,
    /// `disk_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub disk_gb: Option<i64>,
    /// `memory_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub memory_gb: Option<i64>,
}

/// `runtimes`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigRuntimes {
    /// `borrow_idle`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub borrow_idle: Option<Toggle>,
    /// `budget`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub budget: Option<BTreeMap<String, f64>>,
    /// `default`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub default: Option<ConfigRuntimesDefault>,
    /// `routes`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub routes: Option<Vec<ConfigRuntimesRoute>>,
    /// `tart`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub tart: Option<ConfigRuntimesTart>,
}

/// `runtimes.default`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigRuntimesDefault {
    /// `tart`.
    Tart,
    /// `appleContainer`.
    AppleContainer,
    /// `docker`.
    Docker,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigRuntimesDefault {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Tart, Self::AppleContainer, Self::Docker];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Tart => "tart",
            Self::AppleContainer => "appleContainer",
            Self::Docker => "docker",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigRuntimesDefault {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "tart" => Self::Tart,
            "appleContainer" => Self::AppleContainer,
            "docker" => Self::Docker,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigRuntimesDefault> for String {
    fn from(value: ConfigRuntimesDefault) -> Self {
        value.as_str().to_owned()
    }
}

/// `runtimes.routes[]`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigRuntimesRoute {
    /// `consent`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub consent: Option<Toggle>,
    /// `isolation`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub isolation: Option<String>,
    /// `pattern`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pattern: Option<String>,
    /// `runtime`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runtime: Option<ConfigRuntimesRouteRuntime>,
}

/// `runtimes.routes[].runtime`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigRuntimesRouteRuntime {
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

impl ConfigRuntimesRouteRuntime {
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

impl From<String> for ConfigRuntimesRouteRuntime {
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

impl From<ConfigRuntimesRouteRuntime> for String {
    fn from(value: ConfigRuntimesRouteRuntime) -> Self {
        value.as_str().to_owned()
    }
}

/// `runtimes.tart`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigRuntimesTart {
    /// `enabled`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub enabled: Option<Toggle>,
}

/// `tart`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigTart {
    /// `linux`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub linux: Option<ConfigTartLinux>,
    /// `macos`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub macos: Option<ConfigTartLinux>,
}

/// `tart_cache`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigTartCache {
    /// `max_age_days`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max_age_days: Option<i64>,
    /// `max_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max_gb: Option<i64>,
}

/// `tart.linux`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigTartLinux {
    /// `provision_script`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub provision_script: Option<Scalar>,
}

/// `tasks[]`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigTask {
    /// `allow_read`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub allow_read: Option<Vec<String>>,
    /// `artifacts`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub artifacts: Option<Vec<Option<Scalar>>>,
    /// `concurrency`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub concurrency: Option<ConfigTaskConcurrency>,
    /// `env`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub env: Option<BTreeMap<String, Option<Scalar>>>,
    /// `image`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<Scalar>,
    /// `inspect_tls`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub inspect_tls: Option<Toggle>,
    /// `isolation`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub isolation: Option<ConfigTaskIsolation>,
    /// `missed`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub missed: Option<ConfigTaskMissed>,
    /// `name`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub name: Option<Scalar>,
    /// `network`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub network: Option<Vec<Option<Scalar>>>,
    /// `notify`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub notify: Option<Toggle>,
    /// `profile`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub profile: Option<ConfigTaskProfile>,
    /// `retries`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub retries: Option<i64>,
    /// `run`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub run: Option<Scalar>,
    /// `runtime`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runtime: Option<ConfigTaskRuntime>,
    /// `schedule`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub schedule: Option<ConfigTaskSchedule>,
    /// `secrets`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub secrets: Option<BTreeMap<String, ConfigTaskSecretValue>>,
    /// `timeout`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub timeout: Option<Scalar>,
}

/// `tasks[].concurrency`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigTaskConcurrency {
    /// `forbid`.
    Forbid,
    /// `queue`.
    Queue,
    /// `allow`.
    Allow,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigTaskConcurrency {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Forbid, Self::Queue, Self::Allow];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Forbid => "forbid",
            Self::Queue => "queue",
            Self::Allow => "allow",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigTaskConcurrency {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "forbid" => Self::Forbid,
            "queue" => Self::Queue,
            "allow" => Self::Allow,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigTaskConcurrency> for String {
    fn from(value: ConfigTaskConcurrency) -> Self {
        value.as_str().to_owned()
    }
}

/// `tasks[].isolation`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigTaskIsolation {
    /// `strict`.
    Strict,
    /// `shared`.
    Shared,
    /// `none`.
    None,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigTaskIsolation {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Strict, Self::Shared, Self::None];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Strict => "strict",
            Self::Shared => "shared",
            Self::None => "none",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigTaskIsolation {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "strict" => Self::Strict,
            "shared" => Self::Shared,
            "none" => Self::None,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigTaskIsolation> for String {
    fn from(value: ConfigTaskIsolation) -> Self {
        value.as_str().to_owned()
    }
}

/// `tasks[].missed`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigTaskMissed {
    /// `skip`.
    Skip,
    /// `run-once`.
    RunOnce,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigTaskMissed {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Skip, Self::RunOnce];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Skip => "skip",
            Self::RunOnce => "run-once",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigTaskMissed {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "skip" => Self::Skip,
            "run-once" => Self::RunOnce,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigTaskMissed> for String {
    fn from(value: ConfigTaskMissed) -> Self {
        value.as_str().to_owned()
    }
}

/// `tasks[].profile`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigTaskProfile {
    /// `generic`.
    Generic,
    /// `node`.
    Node,
    /// `xcode`.
    Xcode,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigTaskProfile {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Generic, Self::Node, Self::Xcode];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Generic => "generic",
            Self::Node => "node",
            Self::Xcode => "xcode",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigTaskProfile {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "generic" => Self::Generic,
            "node" => Self::Node,
            "xcode" => Self::Xcode,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigTaskProfile> for String {
    fn from(value: ConfigTaskProfile) -> Self {
        value.as_str().to_owned()
    }
}

/// `tasks[].runtime`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigTaskRuntime {
    /// `tart`.
    Tart,
    /// `container`.
    Container,
    /// `docker`.
    Docker,
    /// `sandboxed`.
    Sandboxed,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigTaskRuntime {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Tart, Self::Container, Self::Docker, Self::Sandboxed];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Tart => "tart",
            Self::Container => "container",
            Self::Docker => "docker",
            Self::Sandboxed => "sandboxed",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigTaskRuntime {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "tart" => Self::Tart,
            "container" => Self::Container,
            "docker" => Self::Docker,
            "sandboxed" => Self::Sandboxed,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigTaskRuntime> for String {
    fn from(value: ConfigTaskRuntime) -> Self {
        value.as_str().to_owned()
    }
}

/// `tasks[].schedule`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigTaskSchedule {
    /// `cron`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cron: Option<Scalar>,
    /// `every`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub every: Option<Scalar>,
    /// `timezone`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub timezone: Option<Scalar>,
}

/// `tasks[].secrets{}`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigTaskSecret {
    /// `env`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub env: Option<Toggle>,
    /// `keychain`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub keychain: Option<Scalar>,
}

/// `tasks[].secrets{}`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
#[serde(untagged)]
pub enum ConfigTaskSecretValue {
    /// Written as one value.
    Scalar(Scalar),
    /// Written as a section.
    Section(ConfigTaskSecret),
}

/// `telemetry`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigTelemetry {
    /// `ca_file`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ca_file: Option<Scalar>,
    /// `enabled`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub enabled: Option<Toggle>,
    /// `endpoint`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub endpoint: Option<String>,
    /// `export_interval`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub export_interval: Option<i64>,
    /// `export_interval_seconds`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub export_interval_seconds: Option<i64>,
    /// `headers_keychain`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub headers_keychain: Option<Scalar>,
    /// `job_attributes`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub job_attributes: Option<Vec<ConfigTelemetryJobAttribute>>,
    /// `log_format`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub log_format: Option<ConfigTelemetryLogFormat>,
    /// `log_level`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub log_level: Option<ConfigTelemetryLogLevel>,
    /// `persist`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub persist: Option<Toggle>,
    /// `prometheus_listen`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub prometheus_listen: Option<Scalar>,
    /// `protocol`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub protocol: Option<ConfigTelemetryProtocol>,
    /// `resource_attributes`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub resource_attributes: Option<BTreeMap<String, Option<Scalar>>>,
    /// `sampling_ratio`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub sampling_ratio: Option<f64>,
    /// `signals`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub signals: Option<Vec<ConfigTelemetrySignal>>,
}

/// `telemetry.job_attributes[]`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigTelemetryJobAttribute {
    /// `repository`.
    Repository,
    /// `workflow`.
    Workflow,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigTelemetryJobAttribute {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Repository, Self::Workflow];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Repository => "repository",
            Self::Workflow => "workflow",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigTelemetryJobAttribute {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "repository" => Self::Repository,
            "workflow" => Self::Workflow,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigTelemetryJobAttribute> for String {
    fn from(value: ConfigTelemetryJobAttribute) -> Self {
        value.as_str().to_owned()
    }
}

/// `telemetry.log_format`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigTelemetryLogFormat {
    /// `text`.
    Text,
    /// `json`.
    Json,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigTelemetryLogFormat {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Text, Self::Json];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Text => "text",
            Self::Json => "json",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigTelemetryLogFormat {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "text" => Self::Text,
            "json" => Self::Json,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigTelemetryLogFormat> for String {
    fn from(value: ConfigTelemetryLogFormat) -> Self {
        value.as_str().to_owned()
    }
}

/// `telemetry.log_level`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigTelemetryLogLevel {
    /// `debug`.
    Debug,
    /// `info`.
    Info,
    /// `warn`.
    Warn,
    /// `error`.
    Error,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigTelemetryLogLevel {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Debug, Self::Info, Self::Warn, Self::Error];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Debug => "debug",
            Self::Info => "info",
            Self::Warn => "warn",
            Self::Error => "error",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigTelemetryLogLevel {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "debug" => Self::Debug,
            "info" => Self::Info,
            "warn" => Self::Warn,
            "error" => Self::Error,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigTelemetryLogLevel> for String {
    fn from(value: ConfigTelemetryLogLevel) -> Self {
        value.as_str().to_owned()
    }
}

/// `telemetry.protocol`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigTelemetryProtocol {
    /// `http/protobuf`.
    HttpProtobuf,
    /// `grpc`.
    Grpc,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigTelemetryProtocol {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::HttpProtobuf, Self::Grpc];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::HttpProtobuf => "http/protobuf",
            Self::Grpc => "grpc",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigTelemetryProtocol {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "http/protobuf" => Self::HttpProtobuf,
            "grpc" => Self::Grpc,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigTelemetryProtocol> for String {
    fn from(value: ConfigTelemetryProtocol) -> Self {
        value.as_str().to_owned()
    }
}

/// `telemetry.signals[]`.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(from = "String", into = "String")]
pub enum ConfigTelemetrySignal {
    /// `metrics`.
    Metrics,
    /// `traces`.
    Traces,
    /// `logs`.
    Logs,
    /// A value this version does not know, as it was read.
    Unknown(String),
}

impl ConfigTelemetrySignal {
    /// Every value this version knows.
    pub const KNOWN: &[Self] = &[Self::Metrics, Self::Traces, Self::Logs];

    /// The value as it is written.
    #[must_use]
    pub fn as_str(&self) -> &str {
        match self {
            Self::Metrics => "metrics",
            Self::Traces => "traces",
            Self::Logs => "logs",
            Self::Unknown(raw) => raw,
        }
    }
}

impl From<String> for ConfigTelemetrySignal {
    fn from(raw: String) -> Self {
        match raw.as_str() {
            "metrics" => Self::Metrics,
            "traces" => Self::Traces,
            "logs" => Self::Logs,
            _ => Self::Unknown(raw),
        }
    }
}

impl From<ConfigTelemetrySignal> for String {
    fn from(value: ConfigTelemetrySignal) -> Self {
        value.as_str().to_owned()
    }
}

/// `toolchain_cache`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigToolchainCache {
    /// `auto_prune`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub auto_prune: Option<Toggle>,
    /// `max_age_days`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max_age_days: Option<i64>,
    /// `max_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub max_gb: Option<i64>,
}

/// `toolchains`.
///
/// Keys without a field, because the schema only accepts them empty: `cache`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigToolchains {
    /// `brew`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub brew: Option<Vec<Option<Scalar>>>,
    /// `releases`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub releases: Option<BTreeMap<String, ConfigToolchainsRelease>>,
    /// `specs`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub specs: Option<Vec<Option<Scalar>>>,
    /// `stacks`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub stacks: Option<Vec<Scalar>>,
}

/// `toolchains.releases{}`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigToolchainsRelease {
    /// `base_url`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub base_url: Option<String>,
    /// `checksum`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub checksum: Option<String>,
    /// `repository`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repository: Option<String>,
}

/// `vm`.
#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
pub struct ConfigVm {
    /// `cpu`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cpu: Option<i64>,
    /// `disk_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub disk_gb: Option<i64>,
    /// `ephemeral`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ephemeral: Option<Toggle>,
    /// `memory_gb`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub memory_gb: Option<i64>,
}
