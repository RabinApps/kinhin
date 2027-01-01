//! The top level, and the sections about the fleet and its VM images.

use std::collections::BTreeMap;

use super::{
    Account, Alerts, CachePolicy, Container, Docker, Duration, Healing, HyperV, Project, Runtimes, TartCache, Task,
    Telemetry, Toolchains,
};

use crate::yaml::{Decode, DecodeError, Fields, Node, Path};

record! {
    /// The whole file.
    struct Config {
        version: i64 = "version",
        repo: String = "repo",
        gitea: RemovedForge = "gitea",
        forgejo: RemovedForge = "forgejo",
        labels: Vec<String> = "labels",
        min_runners: i64 = "min_runners",
        max_runners: i64 = "max_runners",
        warm_pool: i64 = "warm_pool",
        warm_max_age_minutes: i64 = "warm_max_age_minutes",
        runners_per_vm: i64 = "runners_per_vm",
        isolation: String = "isolation",
        strict_runners_per_vm: i64 = "strict_runners_per_vm",
        poll_interval: i64 = "poll_interval",
        auto_resume: bool = "auto_resume",
        autostart: bool = "autostart",
        token_ttl: i64 = "token_ttl",
        vm: Vm = "vm",
        image: String = "image",
        base_image: String = "base_image",
        images: Vec<ImageEntry> = "images",
        image_labels: Vec<String> = "image_labels",
        image_min_idle: i64 = "image_min_idle",
        vm_boot_timeout: i64 = "vm_boot_timeout",
        image_bake_timeout: Duration = "image_bake_timeout",
        disk_gb: i64 = "disk_gb",
        tart_path: String = "tart_path",
        tart_softnet: bool = "tart_softnet",
        runner_user_sudo: bool = "runner_user_sudo",
        runner_sandbox: bool = "runner_sandbox",
        reserve: Reserve = "reserve",
        container: Container = "container",
        docker: Docker = "docker",
        hyperv: HyperV = "hyperv",
        runtimes: Runtimes = "runtimes",
        provision_script: String = "provision_script",
        tart: Tart = "tart",
        toolchains: Toolchains = "toolchains",
        toolchain_cache: CachePolicy = "toolchain_cache",
        tart_cache: TartCache = "tart_cache",
        max_project_images: i64 = "max_project_images",
        projects: Vec<Project> = "projects",
        accounts: Vec<Account> = "accounts",
        healing: Healing = "healing",
        telemetry: Telemetry = "telemetry",
        alerts: Alerts = "alerts",
        image_updates: ImageUpdates = "image_updates",
        tasks: Vec<Task> = "tasks",
        placement: Placement = "placement",
        job_resources: JobResources = "job_resources",
        eta: Eta = "eta",
        tart_home: String = "tart_home",
        container_app_root: String = "container_app_root",
        registry_cache_path: String = "registry_cache_path",
        toolchain_cache_path: String = "toolchain_cache_path",
    }
}

/// `gitea:` and `forgejo:`, which `accounts:` replaced. Read only so that the error can say so.
#[derive(Debug)]
pub(crate) struct RemovedForge;

impl Decode for RemovedForge {
    fn decode(node: &Node, path: &Path) -> Result<Self, DecodeError> {
        let fields = Fields::of(node, path)?;
        fields.optional::<String>("instance")?;
        fields.optional::<String>("scope")?;
        fields.optional::<Vec<String>>("labels")?;
        Ok(Self)
    }
}

record! {
    /// `vm:`.
    struct Vm {
        cpu: i64 = "cpu",
        memory_gb: i64 = "memory_gb",
        ephemeral: bool = "ephemeral",
        disk_gb: i64 = "disk_gb",
    }
}

record! {
    /// One `images:` entry.
    struct ImageEntry {
        name: String = "name",
        base_image: String = "base_image",
        labels: Vec<String> = "labels",
        warm_pool: i64 = "warm_pool",
        min_idle: i64 = "min_idle",
        update: String = "update",
        toolchains: Toolchains = "toolchains",
        provision_script: String = "provision_script",
    }
}

record! {
    /// `tart:`.
    struct Tart {
        macos: TartGuest = "macos",
        linux: TartGuest = "linux",
    }
}

record! {
    /// `tart.macos:` or `tart.linux:`.
    struct TartGuest {
        provision_script: String = "provision_script",
    }
}

record! {
    /// `reserve:`.
    struct Reserve {
        cpu: i64 = "cpu",
        memory_gb: i64 = "memory_gb",
        disk_gb: i64 = "disk_gb",
    }
}

record! {
    /// `image_updates:`.
    struct ImageUpdates {
        mode: String = "mode",
        check_interval_hours: i64 = "check_interval_hours",
        quiet_minutes: i64 = "quiet_minutes",
    }
}

record! {
    /// `placement:`.
    struct Placement {
        enabled: bool = "enabled",
        sizes: BTreeMap<String, PlacementSize> = "sizes",
        exclude: Vec<String> = "exclude",
    }
}

record! {
    /// One `placement.sizes:` entry.
    struct PlacementSize {
        cpus: i64 = "cpus",
        memory_gb: i64 = "memory_gb",
        disk_gb: i64 = "disk_gb",
    }
}

record! {
    /// `job_resources:`.
    struct JobResources {
        enabled: bool = "enabled",
        max_cpus: i64 = "max_cpus",
        max_memory_gb: i64 = "max_memory_gb",
    }
}

record! {
    /// `eta:`.
    struct Eta {
        enabled: bool = "enabled",
        lookback_days: i64 = "lookback_days",
        max_samples: i64 = "max_samples",
        min_samples: i64 = "min_samples",
    }
}
