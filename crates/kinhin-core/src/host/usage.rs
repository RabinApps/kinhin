//! How busy this machine is. Ported from `HostUsageProbe.swift`, with `sysinfo` in the place of the calls to Mach and
//! `/proc`: the first need unsafe code, and Windows would add a third kind.

use std::sync::{Mutex, PoisonError};

use kinhin_domain::HostUsage;
use sysinfo::{MemoryRefreshKind, Pid, ProcessRefreshKind, ProcessesToUpdate, System};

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

/// What this program itself uses.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct ProcessUsage {
    /// The share of one processor, so 2.5 for two and a half of them. `None` in the first sample.
    pub cpu: Option<f64>,
    /// The memory in bytes. `None` when the system does not say.
    pub memory: Option<u64>,
}

/// Measures the CPU and memory that this program uses. `ProcessUsage.swift`. As in [`UsageProbe`], the CPU counts from one
/// sample to the next.
#[derive(Default)]
pub struct ProcessProbe {
    /// `None` before the first sample. Held while the system answers.
    system: Mutex<Option<System>>,
}

impl ProcessProbe {
    /// What is in use now. Reads files: call it off the async threads.
    #[must_use]
    pub fn sample(&self) -> ProcessUsage {
        let mut system = self.system.lock().unwrap_or_else(PoisonError::into_inner);
        let is_first = system.is_none();
        *system = system.take().or_else(|| System::new().ok());
        let own = Pid::from_u32(std::process::id());
        let found = system.as_mut().and_then(|system| {
            let kind = ProcessRefreshKind::nothing().with_cpu().with_memory();
            system.refresh_processes_specifics(ProcessesToUpdate::Some(&[own]), true, kind);
            system.process(own)
        });
        ProcessUsage {
            cpu: found
                .filter(|_| !is_first)
                .map(|own| f64::from(own.cpu_usage()) / 100.0),
            memory: found.map(sysinfo::Process::memory),
        }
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

    // ProcessUsageTests
    #[test]
    fn this_program_can_be_measured() {
        let probe = ProcessProbe::default();
        let first = probe.sample();
        assert_eq!(first.cpu, None);
        assert!(first.memory.unwrap() > 1 << 20);
        assert!(probe.sample().cpu.unwrap() >= 0.0);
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
