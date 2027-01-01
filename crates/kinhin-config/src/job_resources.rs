//! `job_resources:`: jobs may ask for the CPUs and memory of their VM or container with labels.

use kinhin_domain::is_size_label;

use crate::config::Config;
use crate::error::Result;
use crate::findings::Findings;
use crate::written;

/// `job_resources:`. While it is off, nothing about routing, labels or scaling changes.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct JobResourceLimits {
    /// `job_resources.enabled`.
    pub enabled: bool,
    /// `job_resources.max_cpus`: the most one job may ask for. `None` for all that its runtime may use.
    pub max_cpus: Option<i64>,
    /// `job_resources.max_memory_gb`, in the same way.
    pub max_memory_gb: Option<i64>,
}

pub(crate) fn read(written: Option<&written::JobResources>) -> Result<JobResourceLimits> {
    let Some(written) = written else {
        return Ok(JobResourceLimits::default());
    };
    for (key, value) in [("max_cpus", written.max_cpus), ("max_memory_gb", written.max_memory_gb)] {
        if value.is_some_and(|value| value < 1) {
            invalid!("job_resources.{key} must be at least 1");
        }
    }
    Ok(JobResourceLimits {
        enabled: written.enabled.unwrap_or(false),
        max_cpus: written.max_cpus,
        max_memory_gb: written.max_memory_gb,
    })
}

/// With `job_resources:` on, a label or a `placement:` name that reads as a size would mean two things.
pub(crate) fn check(config: &Config, findings: &mut Findings) {
    if !config.job_resources.enabled {
        return;
    }
    let names = config.placement.sizes.keys();
    for name in names.filter(|name| is_size_label(&format!("kinhin-{name}"))) {
        findings.add(format!(
            "placement.sizes.{name}: with job_resources on, a size name does not start with cpu or memory"
        ));
    }
    let of_accounts = config.accounts.iter().filter_map(|account| account.labels.as_ref());
    let of_pools = config.enabled_pools().filter_map(|pool| pool.labels.as_ref());
    let of_images = config.tart_images().filter_map(|image| image.labels.as_ref());
    let all = [&config.fleet.labels]
        .into_iter()
        .chain(of_accounts)
        .chain(of_pools)
        .chain(of_images);
    let first = all.flatten().filter(|label| is_size_label(label)).min();
    if let Some(label) = first {
        findings.add(format!(
            "the label '{label}' asks for a size: with job_resources on, kinhin adds such labels itself"
        ));
    }
}
