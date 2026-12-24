//! `placement:`: labels that any runner with enough room answers to.

use std::collections::BTreeMap;

use crate::error::Result;
use crate::text::is_word;
use crate::value::listed;
use crate::written;

/// `placement:`.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Placement {
    /// `placement.enabled`.
    pub enabled: bool,
    /// `placement.sizes`: what a runner needs for the label `kinhin-<name>`.
    pub sizes: BTreeMap<String, Size>,
    /// `placement.exclude`: runtimes, pools and images that take no part.
    pub exclude: Vec<String>,
}

/// The least a runner has to have.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Size {
    /// CPUs. 0 for any.
    pub cpus: i64,
    /// Memory in GB. 0 for any.
    pub memory_gb: i64,
    /// Disk in GB, or `None` for any.
    pub disk_gb: Option<i64>,
}

/// What a size may not start with: `kinhin-docker` and the like mean something already.
const RESERVED: [&str; 5] = ["container", "docker", "host", "linux", "macos"];

pub(crate) fn read(written: Option<&written::Placement>) -> Result<Placement> {
    let Some(written) = written else {
        return Ok(Placement::default());
    };
    let sizes = written.sizes.iter().flatten();
    Ok(Placement {
        enabled: written.enabled.unwrap_or(false),
        sizes: sizes
            .map(|(name, size)| Ok((name.clone(), read_size(name, size)?)))
            .collect::<Result<_>>()?,
        exclude: written.exclude.clone().unwrap_or_default(),
    })
}

fn read_size(name: &str, written: &written::PlacementSize) -> Result<Size> {
    let key = format!("placement.sizes.{name}");
    let is_allowed = |c: char| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '-';
    if !is_word(name, is_allowed, is_allowed) || name.split('-').next().is_some_and(|word| RESERVED.contains(&word)) {
        invalid!(
            "{key}: a size name uses lowercase letters, digits and '-', and does not start with {}",
            listed(RESERVED)
        );
    }
    let needs = [
        ("cpus", written.cpus),
        ("memory_gb", written.memory_gb),
        ("disk_gb", written.disk_gb),
    ];
    for (part, value) in needs {
        if value.is_some_and(|value| value < 1) {
            invalid!("{key}.{part} must be at least 1");
        }
    }
    if needs.iter().all(|(_, value)| value.is_none()) {
        invalid!("{key} needs cpus, memory_gb or disk_gb");
    }
    Ok(Size {
        cpus: written.cpus.unwrap_or(0),
        memory_gb: written.memory_gb.unwrap_or(0),
        disk_gb: written.disk_gb,
    })
}
