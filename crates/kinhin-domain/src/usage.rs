//! Live CPU and memory use.

use serde::{Deserialize, Serialize};

/// Live CPU and RAM use of one VM or container. Every field is optional: a probe that cannot measure a value leaves it
/// out rather than reporting 0.
#[derive(Clone, Copy, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct ResourceUsage {
    /// Containers: percent of one core (Docker's convention), so 250 means 2.5 cores busy. Tart VMs: percent of the VM's
    /// own cores (0 to 100).
    #[serde(rename = "cpuPercent", skip_serializing_if = "Option::is_none")]
    pub cpu_percent: Option<f64>,
    /// The memory in use.
    #[serde(rename = "memoryUsedMB", skip_serializing_if = "Option::is_none")]
    pub memory_used_mb: Option<i64>,
    /// The configured memory ceiling, when the source reports one.
    #[serde(rename = "memoryLimitMB", skip_serializing_if = "Option::is_none")]
    pub memory_limit_mb: Option<i64>,
    /// Disk the VM occupies on the host, in whole GB as `tart list` reports it, not its virtual size.
    #[serde(rename = "diskUsedGB", skip_serializing_if = "Option::is_none")]
    pub disk_used_gb: Option<i64>,
}

/// Live CPU and RAM use of the host machine.
#[derive(Clone, Copy, Debug, PartialEq, Serialize, Deserialize)]
pub struct HostUsage {
    /// Percent of the whole machine (0 to 100). `None` on the first sample, which has nothing to compare with.
    #[serde(rename = "cpuPercent", skip_serializing_if = "Option::is_none")]
    pub cpu_percent: Option<f64>,
    /// The memory in use.
    #[serde(rename = "memoryUsedGB")]
    pub memory_used_gb: f64,
    /// The memory the machine has.
    #[serde(rename = "memoryTotalGB")]
    pub memory_total_gb: f64,
}

#[cfg(test)]
mod tests {
    use super::*;

    // TelemetryImageCacheDiskTests.testResourceUsageDecodesWithoutDiskField
    #[test]
    fn usage_from_an_older_daemon_decodes_without_the_disk_field() {
        let usage: ResourceUsage = serde_json::from_str(r#"{"cpuPercent":12.5,"memoryUsedMB":512}"#).unwrap();
        let expected = ResourceUsage {
            cpu_percent: Some(12.5),
            memory_used_mb: Some(512),
            ..ResourceUsage::default()
        };
        assert_eq!(usage, expected);
    }

    #[test]
    fn usage_is_written_under_swifts_names() {
        let usage = ResourceUsage {
            cpu_percent: Some(12.5),
            memory_used_mb: Some(2048),
            memory_limit_mb: Some(8192),
            disk_used_gb: Some(30),
        };
        let json = r#"{"cpuPercent":12.5,"memoryUsedMB":2048,"memoryLimitMB":8192,"diskUsedGB":30}"#;
        assert_eq!(serde_json::to_string(&usage).unwrap(), json);
        assert_eq!(serde_json::to_string(&ResourceUsage::default()).unwrap(), "{}");

        let host = HostUsage {
            cpu_percent: None,
            memory_used_gb: 9.5,
            memory_total_gb: 32.0,
        };
        let json = r#"{"memoryUsedGB":9.5,"memoryTotalGB":32.0}"#;
        assert_eq!(serde_json::to_string(&host).unwrap(), json);
        assert_eq!(serde_json::from_str::<HostUsage>(json).unwrap(), host);
    }
}
