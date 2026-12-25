//! The CPU and memory in use by the containers. The Docker half of `ContainerManager+Stats.swift`.

use std::collections::BTreeMap;
use std::time::Duration;

use kinhin_domain::{InstanceId, ResourceUsage, RuntimeError};
use serde::Deserialize;
use tokio_util::sync::CancellationToken;

use super::DockerRuntime;
use crate::Tool;

/// Docker measures for a second or two before it answers.
const TIMEOUT: Duration = Duration::from_secs(20);

/// What a size ends with, and how many MB it stands for. The longer ends come first: each of them ends with a `B`.
const UNITS: [(&str, f64); 9] = [
    ("TiB", 1_048_576.0),
    ("GiB", 1_024.0),
    ("MiB", 1.0),
    ("KiB", 1.0 / 1_024.0),
    ("TB", 1_000_000.0),
    ("GB", 1_000.0),
    ("MB", 1.0),
    ("kB", 0.001),
    ("B", 1.0 / 1_048_576.0),
];

/// A line of `docker stats`.
#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
struct Line {
    name: String,
    /// `12.34%`, of one core.
    #[serde(rename = "CPUPerc")]
    cpu: Option<String>,
    /// `512MiB / 2GiB`, the memory in use and its limit.
    mem_usage: Option<String>,
}

impl Line {
    fn usage(&self) -> ResourceUsage {
        let cpu = self.cpu.as_deref().and_then(|cpu| cpu.trim().strip_suffix('%'));
        let mut sizes = self.mem_usage.as_deref().unwrap_or_default().split('/').map(megabytes);
        ResourceUsage {
            // Docker writes `--` for a container that is just ending.
            cpu_percent: cpu.and_then(|cpu| cpu.parse().ok()),
            memory_used_mb: sizes.next().flatten(),
            memory_limit_mb: sizes.next().flatten(),
            disk_used_gb: None,
        }
    }
}

/// What each running container uses now, by its name, also of those that are not kinhin's.
pub(crate) async fn read(
    tool: &Tool,
    cancel: &CancellationToken,
) -> Result<BTreeMap<String, ResourceUsage>, RuntimeError> {
    let arguments = ["stats", "--no-stream", "--no-trunc", "--format", "{{json .}}"];
    let result = tool.run(&tool.command(arguments, TIMEOUT), cancel).await?;
    let result = tool.require(result, "docker: reading container stats")?;
    // Docker mixes warnings in.
    let lines = result
        .output_lines()
        .filter_map(|line| serde_json::from_str::<Line>(line).ok());
    Ok(lines.map(|line| (line.name.clone(), line.usage())).collect())
}

impl DockerRuntime {
    /// What each container of this fleet uses now.
    pub(super) async fn stats(
        &self,
        cancel: &CancellationToken,
    ) -> Result<BTreeMap<InstanceId, ResourceUsage>, RuntimeError> {
        let all = read(&self.tool()?, cancel).await?.into_iter();
        let ours = all.filter_map(|(name, usage)| Some((self.naming.existing_instance_id(&name).ok()?, usage)));
        Ok(ours.collect())
    }
}

/// `1.5GiB` is 1536. `None` for what is no size.
fn megabytes(size: &str) -> Option<i64> {
    let size = size.trim();
    let mut units = UNITS.into_iter();
    let (number, factor) = units.find_map(|(unit, factor)| Some((size.strip_suffix(unit)?, factor)))?;
    let megabytes = number.trim().parse::<f64>().ok()? * factor;
    // Through text, as Rust has no conversion that says when a number does not fit.
    format!("{:.0}", megabytes.round()).parse().ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    // ContainerStatsTests.testMegabytesParsing
    #[test]
    fn sizes_are_in_megabytes() {
        for (size, expected) in [
            ("2GiB", Some(2_048)),
            (" 1.5GiB ", Some(1_536)),
            ("1TiB", Some(1_048_576)),
            ("256KiB", Some(0)),
            ("900kB", Some(1)),
            ("2.5 GB", Some(2_500)),
            ("1048576B", Some(1)),
            ("0B", Some(0)),
            ("lots", None),
            ("--", None),
            ("xMiB", None),
            ("", None),
            ("infMiB", None),
        ] {
            assert_eq!(megabytes(size), expected, "{size:?}");
        }
    }
}
