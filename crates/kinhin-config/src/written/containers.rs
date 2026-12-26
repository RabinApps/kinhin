//! The container runtimes and the routes between runtimes.

use std::collections::BTreeMap;

use super::Toolchains;
use crate::yaml::{Decode, DecodeError, Fields, Node, Path};

record! {
    /// `container:`.
    struct Container {
        image: String = "image",
        cpus: i64 = "cpus",
        memory_gb: i64 = "memory_gb",
        labels: Vec<String> = "labels",
        base_image: String = "base_image",
        fleet_labels: bool = "fleet_labels",
        min_idle: i64 = "min_idle",
        disk_gb: i64 = "disk_gb",
        docker: DockerSetting = "docker",
        flags: Vec<String> = "flags",
        platform: String = "platform",
        pools: BTreeMap<String, Pool> = "pools",
        enabled: bool = "enabled",
        registry_cache_ttl_hours: i64 = "registry_cache_ttl_hours",
        provision_script: String = "provision_script",
        toolchains: Toolchains = "toolchains",
    }
}

record! {
    /// One `container.pools:` entry. What it leaves out comes from `container:`.
    struct Pool {
        image: String = "image",
        cpus: i64 = "cpus",
        memory_gb: i64 = "memory_gb",
        labels: Vec<String> = "labels",
        base_image: String = "base_image",
        fleet_labels: bool = "fleet_labels",
        min_idle: i64 = "min_idle",
        disk_gb: i64 = "disk_gb",
        docker: DockerSetting = "docker",
        flags: Vec<String> = "flags",
        max: i64 = "max",
        platform: String = "platform",
        enabled: bool = "enabled",
        is_default: bool = "default",
        provision_script: String = "provision_script",
        toolchains: Toolchains = "toolchains",
    }
}

record! {
    /// `docker:`.
    struct Docker {
        image: String = "image",
        cpus: i64 = "cpus",
        memory_gb: i64 = "memory_gb",
        max_slots: i64 = "max_slots",
        base_image: String = "base_image",
        platform: String = "platform",
        fleet_labels: bool = "fleet_labels",
        min_idle: i64 = "min_idle",
        disk_gb: i64 = "disk_gb",
        enabled: bool = "enabled",
        provision_script: String = "provision_script",
        toolchains: Toolchains = "toolchains",
        runtime_sandbox: String = "runtime_sandbox",
    }
}

record! {
    /// `hyperv:`.
    struct HyperV {
        image: String = "image",
        user: String = "user",
        switch: String = "switch",
        cpus: i64 = "cpus",
        memory_gb: i64 = "memory_gb",
        max_slots: i64 = "max_slots",
        min_idle: i64 = "min_idle",
        fleet_labels: bool = "fleet_labels",
        enabled: bool = "enabled",
    }
}

record! {
    /// `runtimes:`.
    struct Runtimes {
        default: String = "default",
        budget: BTreeMap<String, f64> = "budget",
        routes: Vec<Route> = "routes",
        tart: TartRuntime = "tart",
        borrow_idle: bool = "borrow_idle",
    }
}

record! {
    /// `runtimes.tart:`.
    struct TartRuntime {
        enabled: bool = "enabled",
    }
}

record! {
    /// One `runtimes.routes:` entry.
    struct Route {
        pattern: String = "pattern",
        runtime: String = "runtime",
        consent: bool = "consent",
        isolation: String = "isolation",
    }
}

/// `docker:` on `container:` and on a pool: whether each container has Docker, or a mapping with options, which turns it
/// on.
#[derive(Clone, Copy, Debug)]
pub(crate) struct DockerSetting {
    pub(crate) enabled: bool,
    pub(crate) cache: Option<bool>,
    pub(crate) build_cache: Option<bool>,
    pub(crate) build_cache_gb: Option<i64>,
}

impl Decode for DockerSetting {
    fn decode(node: &Node, path: &Path) -> Result<Self, DecodeError> {
        if let Ok(enabled) = bool::decode(node, path) {
            return Ok(Self {
                enabled,
                cache: None,
                build_cache: None,
                build_cache_gb: None,
            });
        }
        let Ok(options) = Fields::of(node, path) else {
            let forms = "must be true, false or a mapping such as { cache: false }";
            return Err(DecodeError::other(path, forms));
        };
        Ok(Self {
            enabled: true,
            cache: options.optional("cache")?,
            build_cache: options.optional("build_cache")?,
            build_cache_gb: options.optional("build_cache_gb")?,
        })
    }
}

#[cfg(test)]
impl super::HasKeys for DockerSetting {
    const KEYS: &'static [&'static str] = &["cache", "build_cache", "build_cache_gb"];
}
