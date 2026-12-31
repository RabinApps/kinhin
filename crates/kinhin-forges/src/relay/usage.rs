//! The CPU and memory a job used, for Relay to size the next one. `RelayUsageSamples.swift`.

use kinhin_domain::ResourceUsage;
use serde::Serialize;

/// Samples of one job's instance.
#[derive(Debug)]
pub(super) struct Samples {
    cpus: u32,
    memory_mb: u32,
    /// Whether a sample's percentage is of all cores of the instance, and not of one.
    of_all_cores: bool,
    cpu: Vec<f64>,
    memory: Vec<i64>,
}

/// The summary that goes with the end of a job. A short spike shows in the peak, not in the 95th percentile.
#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Usage {
    /// From 0 to 1, of the instance's cores.
    cpu_p95: f64,
    cpu_peak: f64,
    memory_p95_mb: i64,
    memory_peak_mb: i64,
    cpus: u32,
    memory_mb: u32,
    samples: usize,
}

impl Samples {
    pub(super) fn new(cpus: u32, memory_mb: u32, of_all_cores: bool) -> Self {
        Self {
            cpus: cpus.max(1),
            memory_mb: memory_mb.max(1),
            of_all_cores,
            cpu: Vec::new(),
            memory: Vec::new(),
        }
    }

    pub(super) fn add(&mut self, usage: &ResourceUsage) {
        let cores = if self.of_all_cores { 1.0 } else { f64::from(self.cpus) };
        let percent = usage
            .cpu_percent
            .filter(|percent| percent.is_finite() && *percent >= 0.0);
        self.cpu
            .extend(percent.map(|percent| (percent / 100.0 / cores).min(1.0)));
        self.memory.extend(usage.memory_used_mb.filter(|memory| *memory >= 0));
    }

    /// `None` for a job that ended before the first sample.
    pub(super) fn summary(mut self) -> Option<Usage> {
        let samples = self.cpu.len().max(self.memory.len());
        self.cpu.sort_by(f64::total_cmp);
        self.memory.sort_unstable();
        (samples > 0).then(|| Usage {
            cpu_p95: p95(&self.cpu),
            cpu_peak: self.cpu.last().copied().unwrap_or_default(),
            memory_p95_mb: p95(&self.memory),
            memory_peak_mb: self.memory.last().copied().unwrap_or_default(),
            cpus: self.cpus,
            memory_mb: self.memory_mb,
            samples,
        })
    }
}

/// The smallest of the `sorted` values that 95% of them do not exceed.
fn p95<T: Copy + Default>(sorted: &[T]) -> T {
    let rank = (sorted.len() * 95).div_ceil(100);
    sorted.get(rank.saturating_sub(1)).copied().unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    fn sample(cpu_percent: Option<f64>, memory_used_mb: Option<i64>) -> ResourceUsage {
        ResourceUsage {
            cpu_percent,
            memory_used_mb,
            ..ResourceUsage::default()
        }
    }

    // RelayUsageSamplesTests
    #[test]
    fn a_spike_shows_in_the_peak_only() {
        let mut samples = Samples::new(4, 8192, false);
        for _ in 0..19 {
            samples.add(&sample(Some(100.0), Some(1000)));
        }
        samples.add(&sample(Some(900.0), Some(4000)));
        let usage = serde_json::to_value(samples.summary()).unwrap();
        let expected = json!({"cpuP95": 0.25, "cpuPeak": 1.0, "memoryP95Mb": 1000, "memoryPeakMb": 4000, "cpus": 4,
            "memoryMb": 8192, "samples": 20});
        assert_eq!(usage, expected);
    }

    #[test]
    fn what_cannot_be_a_reading_is_left_out() {
        let mut samples = Samples::new(0, 0, true);
        samples.add(&sample(Some(f64::NAN), Some(-1)));
        samples.add(&sample(Some(-1.0), None));
        samples.add(&sample(None, Some(5)));
        let usage = samples.summary().unwrap();
        assert_eq!((usage.cpus, usage.memory_mb, usage.samples), (1, 1, 1));
        assert_eq!((usage.cpu_peak, usage.memory_p95_mb), (0.0, 5));
        assert!(Samples::new(1, 1, true).summary().is_none());
    }
}
