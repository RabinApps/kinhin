//! The CPU and memory in use by the containers. The Apple half of `ContainerManager+Stats.swift`.

use std::collections::BTreeMap;
use std::sync::{Mutex, PoisonError};
use std::time::Duration;

use kinhin_domain::{InstanceId, ResourceUsage, RuntimeError};
use serde::Deserialize;
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use super::AppleContainerRuntime;
use crate::{Error, Tool};

const TIMEOUT: Duration = Duration::from_secs(20);
const WHAT: &str = "container: reading container stats";
const MEBIBYTE: i64 = 1_048_576;

/// An entry of `container stats`.
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Entry {
    id: String,
    /// The CPU time that it has used since it started, in microseconds.
    cpu_usage_usec: Option<u64>,
    memory_usage_bytes: Option<i64>,
    memory_limit_bytes: Option<i64>,
}

/// Turns the CPU time that `container` counts into percentages: it remembers the samples of the last look. Its lock is held
/// only to compare and replace them.
#[derive(Debug, Default)]
pub struct CpuMeter(Mutex<BTreeMap<String, (Duration, Instant)>>);

impl CpuMeter {
    /// One that has looked at nothing yet.
    #[must_use]
    pub const fn new() -> Self {
        Self(Mutex::new(BTreeMap::new()))
    }

    /// What each running container uses now, by its name, also of those that are not kinhin's. The first look at a
    /// container gives no percentage.
    pub(crate) async fn read(
        &self,
        tool: &Tool,
        cancel: &CancellationToken,
    ) -> Result<BTreeMap<String, ResourceUsage>, RuntimeError> {
        let arguments = ["stats", "--no-stream", "--format", "json"];
        let result = tool.run(&tool.command(arguments, TIMEOUT), cancel).await?;
        let result = tool.require(result, WHAT)?;
        let entries = serde_json::from_str::<Vec<Entry>>(&result.stdout).map_err(|source| {
            let what = WHAT.to_owned();
            RuntimeError::from(Error::UnexpectedOutput { what, source })
        })?;
        let now = Instant::now();
        let mut counters = self.0.lock().unwrap_or_else(PoisonError::into_inner);
        let before = std::mem::take(&mut *counters);
        let mut usage = BTreeMap::new();
        for entry in entries {
            let used = entry.cpu_usage_usec.map(Duration::from_micros);
            let cpu_percent = used.and_then(|used| percent(before.get(&entry.id)?, (used, now)));
            counters.extend(used.map(|used| (entry.id.clone(), (used, now))));
            let sample = ResourceUsage {
                cpu_percent,
                memory_used_mb: entry.memory_usage_bytes.map(|bytes| bytes / MEBIBYTE),
                memory_limit_mb: entry.memory_limit_bytes.map(|bytes| bytes / MEBIBYTE),
                disk_used_gb: None,
            };
            usage.insert(entry.id, sample);
        }
        Ok(usage)
    }
}

impl AppleContainerRuntime {
    /// What each container of this fleet uses now.
    pub(super) async fn stats(
        &self,
        cancel: &CancellationToken,
    ) -> Result<BTreeMap<InstanceId, ResourceUsage>, RuntimeError> {
        let all = self.cpu.read(&self.tool()?, cancel).await?.into_iter();
        let ours = all.filter_map(|(name, usage)| Some((self.naming.existing_instance_id(&name).ok()?, usage)));
        Ok(ours.collect())
    }
}

/// The CPU used between two samples, as a percentage of one core. `None` when the counter started again, as in a container
/// that was restarted, and when no time went by.
fn percent(before: &(Duration, Instant), now: (Duration, Instant)) -> Option<f64> {
    let used = now.0.checked_sub(before.0)?;
    let passed = now.1.saturating_duration_since(before.1);
    (!passed.is_zero()).then(|| used.as_secs_f64() / passed.as_secs_f64() * 100.0)
}
