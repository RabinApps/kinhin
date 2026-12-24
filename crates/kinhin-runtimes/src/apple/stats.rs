//! The CPU and memory in use by the containers. The Apple half of `ContainerManager+Stats.swift`.

use std::collections::BTreeMap;
use std::sync::PoisonError;
use std::time::Duration;

use kinhin_domain::{InstanceId, ResourceUsage, RuntimeError};
use serde::Deserialize;
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use super::AppleContainerRuntime;
use crate::Error;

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

impl AppleContainerRuntime {
    /// What each container of this fleet uses now. `container` only counts the CPU time, so the first look at a container
    /// gives no percentage.
    pub(super) async fn stats(
        &self,
        cancel: &CancellationToken,
    ) -> Result<BTreeMap<InstanceId, ResourceUsage>, RuntimeError> {
        let tool = self.tool()?;
        let arguments = ["stats", "--no-stream", "--format", "json"];
        let result = tool.run(&tool.command(arguments, TIMEOUT), cancel).await?;
        let result = tool.require(result, WHAT)?;
        let entries = serde_json::from_str::<Vec<Entry>>(&result.stdout).map_err(|source| {
            let what = WHAT.to_owned();
            RuntimeError::from(Error::UnexpectedOutput { what, source })
        })?;
        let now = Instant::now();
        let mut counters = self.cpu.lock().unwrap_or_else(PoisonError::into_inner);
        let before = std::mem::take(&mut *counters);
        let mut usage = BTreeMap::new();
        for entry in entries {
            let Ok(id) = self.naming.existing_instance_id(&entry.id) else {
                continue;
            };
            let used = entry.cpu_usage_usec.map(Duration::from_micros);
            let cpu_percent = used.and_then(|used| percent(before.get(&id)?, (used, now)));
            counters.extend(used.map(|used| (id.clone(), (used, now))));
            let sample = ResourceUsage {
                cpu_percent,
                memory_used_mb: entry.memory_usage_bytes.map(|bytes| bytes / MEBIBYTE),
                memory_limit_mb: entry.memory_limit_bytes.map(|bytes| bytes / MEBIBYTE),
                disk_used_gb: None,
            };
            usage.insert(id, sample);
        }
        Ok(usage)
    }
}

/// The CPU used between two samples, as a percentage of one core. `None` when the counter started again, as in a container
/// that was restarted, and when no time went by.
fn percent(before: &(Duration, Instant), now: (Duration, Instant)) -> Option<f64> {
    let used = now.0.checked_sub(before.0)?;
    let passed = now.1.saturating_duration_since(before.1);
    (!passed.is_zero()).then(|| used.as_secs_f64() / passed.as_secs_f64() * 100.0)
}
