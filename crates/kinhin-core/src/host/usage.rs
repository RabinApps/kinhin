//! How busy this machine is. Ported from `HostUsageProbe.swift`, with `sysinfo` in the place of the calls to Mach and
//! `/proc`: the first need unsafe code, and Windows would add a third kind.

use std::sync::{Mutex, PoisonError};

use kinhin_domain::HostUsage;
use sysinfo::{MemoryRefreshKind, System};

/// Measures the CPU and memory in use. The CPU counts from one sample to the next, so the first has none. Samples have to
/// be 0.2 seconds apart, or the CPU of the later one is that of the earlier.
pub struct UsageProbe {
    /// `None` on a system that nobody can measure. Held while the system answers, which takes no I/O but its own.
    machine: Mutex<Option<Machine>>,
}

struct Machine {
    system: System,
    /// Whether the CPU was read before.
    has_baseline: bool,
}

impl UsageProbe {
    /// A probe that has measured nothing yet.
    #[must_use]
    pub fn new() -> Self {
        let machine = System::new().ok().map(|system| Machine {
            system,
            has_baseline: false,
        });
        Self {
            machine: Mutex::new(machine),
        }
    }

    /// What is in use now. `None` when the machine does not say. Reads files: call it off the async threads.
    #[must_use]
    pub fn sample(&self) -> Option<HostUsage> {
        let mut machine = self.machine.lock().unwrap_or_else(PoisonError::into_inner);
        let Machine { system, has_baseline } = machine.as_mut()?;
        system.refresh_memory_specifics(MemoryRefreshKind::nothing().with_ram());
        system.refresh_cpu_usage();
        let cpu = has_baseline.then(|| system.global_cpu_usage());
        *has_baseline = true;
        usage(system.used_memory(), system.total_memory(), cpu)
    }
}

impl Default for UsageProbe {
    fn default() -> Self {
        Self::new()
    }
}

/// The memory is in bytes.
fn usage(used: u64, total: u64, cpu: Option<f32>) -> Option<HostUsage> {
    let is_known = total > 0;
    is_known.then(|| HostUsage {
        // Rounding can take it a little over the edge.
        cpu_percent: cpu.map(|percent| f64::from(percent).clamp(0.0, 100.0)),
        memory_used_gb: gb(used),
        memory_total_gb: gb(total),
    })
}

/// To the megabyte, which is more than anyone shows.
fn gb(bytes: u64) -> f64 {
    f64::from(u32::try_from(bytes >> 20).unwrap_or(u32::MAX)) / 1_024.0
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_machine_that_does_not_say_how_much_memory_it_has_is_not_measured() {
        assert_eq!(usage(1, 0, Some(5.0)), None);
        let unknown = UsageProbe {
            machine: Mutex::new(None),
        };
        assert_eq!(unknown.sample(), None);
    }

    // HostUsageProbeTests.testFirstSampleHasNoCPUPercent
    #[test]
    fn memory_is_in_gigabytes_and_the_cpu_in_percent() {
        let expected = HostUsage {
            cpu_percent: None,
            memory_used_gb: 8.5,
            memory_total_gb: 16.0,
        };
        assert_eq!(usage(17 << 29, 16 << 30, None), Some(expected));
        for (cpu, percent) in [(50.0, 50.0), (100.1, 100.0), (-0.1, 0.0)] {
            let found = usage(17 << 29, 16 << 30, Some(cpu)).unwrap();
            assert_eq!(found.cpu_percent, Some(percent));
        }
    }

    // HostUsageProbeTests.testSystemProbeReturnsSaneValues
    #[test]
    fn this_machine_can_be_measured() {
        let probe = UsageProbe::default();
        let first = probe.sample().unwrap();
        assert_eq!(first.cpu_percent, None);
        assert!(first.memory_used_gb > 0.0 && first.memory_used_gb <= first.memory_total_gb);
        let percent = probe.sample().unwrap().cpu_percent.unwrap();
        assert!((0.0..=100.0).contains(&percent), "{percent}");
    }
}
