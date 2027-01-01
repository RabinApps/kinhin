//! What a job may ask for on each runtime, and the size its request comes to (`job_resources:`). `JobSizing.swift`.

use std::collections::BTreeMap;

use kinhin_domain::{JobResources, RuntimeId, SizeRequest};

use crate::scale::Budget;

/// The limits of the sizes that jobs ask for.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct JobSizing {
    /// What the instances of each runtime may use together: its share of the host, or all of it for one that borrows idle
    /// room. A runtime that is missing gives its jobs no size of their own.
    pub budgets: BTreeMap<RuntimeId, Budget>,
    /// The part of that which is the runtime's own.
    pub shares: BTreeMap<RuntimeId, Budget>,
    /// `job_resources.max_cpus`.
    pub max_cpus: Option<i64>,
    /// `job_resources.max_memory_gb`.
    pub max_memory_gb: Option<i64>,
}

/// Where a job is going to run.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct SizingTarget {
    /// The runtime.
    pub runtime: RuntimeId,
    /// What an instance there has when nobody asks.
    pub configured: Budget,
    /// Whether it is a VM of macOS.
    pub is_macos: bool,
}

impl SizingTarget {
    /// The least a guest starts with. macOS needs 4 CPUs and 4 GB, unless the config already runs it with less.
    fn least(&self) -> Budget {
        if self.is_macos {
            return Budget::new(self.configured.cpu.min(4), self.configured.memory_gb.min(4));
        }
        Budget::new(1, if self.runtime == RuntimeId::Docker { 1 } else { 2 })
    }
}

impl JobSizing {
    /// The size labels that runners may register with, which the forges are asked about.
    #[must_use]
    pub fn served_labels(&self) -> Vec<String> {
        let most = |of: fn(&Budget) -> i64, limit: Option<i64>| {
            let budget = self.budgets.values().map(of).max().unwrap_or(0);
            limit.map_or(budget, |limit| limit.min(budget))
        };
        JobResources::served_labels(
            most(|budget| budget.cpu, self.max_cpus),
            most(|budget| budget.memory_gb, self.max_memory_gb),
        )
    }

    /// The size of an instance for `request` on `target`: what was asked, else what is configured.
    ///
    /// # Errors
    /// Why no instance can be started for it, now or later.
    pub fn size(&self, request: &SizeRequest, target: &SizingTarget) -> Result<Budget, String> {
        let asked = match request {
            SizeRequest::Valid(asked) => asked,
            SizeRequest::Invalid(reason) => return Err(reason.clone()),
        };
        let runtime = target.runtime.as_str();
        let Some(budget) = self.budgets.get(&target.runtime) else {
            return Err(format!("jobs on {runtime} cannot choose their CPUs and memory"));
        };
        let least = target.least();
        if let Some(cpus) = asked.cpus {
            if cpus < least.cpu {
                return Err(format!("{cpus} CPUs are too few: a macOS VM needs {}", least.cpu));
            }
            if let Some(most) = self.max_cpus.filter(|most| cpus > *most) {
                return Err(format!(
                    "it asks for {cpus} CPUs, more than job_resources.max_cpus ({most})"
                ));
            }
            if cpus > budget.cpu {
                return Err(format!(
                    "it asks for {cpus} CPUs, but {runtime} may use {} here",
                    budget.cpu
                ));
            }
        }
        if let Some(memory_gb) = asked.memory_gb {
            if memory_gb < least.memory_gb {
                let guest = if target.is_macos {
                    "a macOS VM".to_owned()
                } else {
                    format!("a runner on {runtime}")
                };
                return Err(format!(
                    "{memory_gb} GB of memory is too little: {guest} needs {}",
                    least.memory_gb
                ));
            }
            if let Some(most) = self.max_memory_gb.filter(|most| memory_gb > *most) {
                return Err(format!(
                    "it asks for {memory_gb} GB of memory, more than job_resources.max_memory_gb ({most})"
                ));
            }
            if memory_gb > budget.memory_gb {
                return Err(format!(
                    "it asks for {memory_gb} GB of memory, but {runtime} may use {} GB here",
                    budget.memory_gb
                ));
            }
        }
        // The configured half never makes a request too big for the host.
        Ok(Budget::new(
            asked.cpus.unwrap_or_else(|| target.configured.cpu.min(budget.cpu)),
            asked
                .memory_gb
                .unwrap_or_else(|| target.configured.memory_gb.min(budget.memory_gb)),
        ))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use RuntimeId::{AppleContainer, Docker, Host, HyperV, Tart};

    fn sizing() -> JobSizing {
        let budgets = BTreeMap::from([
            (Tart, Budget::new(12, 24)),
            (Docker, Budget::new(6, 12)),
            (AppleContainer, Budget::new(6, 12)),
            (HyperV, Budget::new(6, 12)),
        ]);
        JobSizing {
            shares: budgets.clone(),
            budgets,
            max_cpus: Some(10),
            max_memory_gb: Some(20),
        }
    }

    fn ask(cpus: Option<i64>, memory_gb: Option<i64>) -> SizeRequest {
        SizeRequest::Valid(JobResources { cpus, memory_gb })
    }

    // JobSizingTests
    #[test]
    fn every_size_that_cannot_be_had_says_why() {
        for (runtime, is_macos, cpus, memory_gb, expected) in [
            (Tart, true, Some(8), Some(16), Ok((8, 16))),
            // The other half is the configured one.
            (Tart, true, Some(8), None, Ok((8, 8))),
            (Tart, true, None, Some(16), Ok((4, 16))),
            (
                Host,
                false,
                Some(1),
                None,
                Err("jobs on host cannot choose their CPUs and memory"),
            ),
            (Tart, true, Some(2), None, Err("2 CPUs are too few: a macOS VM needs 4")),
            (
                Tart,
                true,
                None,
                Some(2),
                Err("2 GB of memory is too little: a macOS VM needs 4"),
            ),
            (Tart, false, Some(1), Some(2), Ok((1, 2))),
            (
                Tart,
                false,
                None,
                Some(1),
                Err("1 GB of memory is too little: a runner on tart needs 2"),
            ),
            (Docker, false, Some(1), Some(1), Ok((1, 1))),
            (
                AppleContainer,
                false,
                None,
                Some(1),
                Err("1 GB of memory is too little: a runner on appleContainer needs 2"),
            ),
            (HyperV, false, Some(6), Some(12), Ok((6, 12))),
            (
                Tart,
                true,
                Some(11),
                None,
                Err("it asks for 11 CPUs, more than job_resources.max_cpus (10)"),
            ),
            (
                Docker,
                false,
                Some(7),
                None,
                Err("it asks for 7 CPUs, but docker may use 6 here"),
            ),
            (
                Tart,
                true,
                None,
                Some(21),
                Err("it asks for 21 GB of memory, more than job_resources.max_memory_gb (20)"),
            ),
            (
                Docker,
                false,
                None,
                Some(13),
                Err("it asks for 13 GB of memory, but docker may use 12 GB here"),
            ),
            // Both are wrong: the CPUs are told first.
            (
                Docker,
                false,
                Some(7),
                Some(13),
                Err("it asks for 7 CPUs, but docker may use 6 here"),
            ),
        ] {
            let target = SizingTarget {
                runtime,
                configured: Budget::new(4, 8),
                is_macos,
            };
            let size = sizing().size(&ask(cpus, memory_gb), &target);
            let expected = expected.map(|(cpu, memory_gb)| Budget::new(cpu, memory_gb));
            assert_eq!(
                size,
                expected.map_err(str::to_owned),
                "{runtime:?} {cpus:?} {memory_gb:?}"
            );
        }
    }

    #[test]
    fn a_label_that_is_no_size_keeps_its_reason() {
        let target = SizingTarget {
            runtime: Host,
            configured: Budget::default(),
            is_macos: false,
        };
        let request = SizeRequest::Invalid("why".to_owned());
        assert_eq!(sizing().size(&request, &target), Err("why".to_owned()));
    }

    #[test]
    fn a_mac_that_runs_with_less_may_be_asked_for_that() {
        let target = SizingTarget {
            runtime: Tart,
            configured: Budget::new(2, 3),
            is_macos: true,
        };
        assert_eq!(sizing().size(&ask(Some(2), Some(3)), &target), Ok(Budget::new(2, 3)));
        sizing().size(&ask(Some(1), None), &target).unwrap_err();
    }

    #[test]
    fn the_configured_half_fits_the_host() {
        let target = SizingTarget {
            runtime: Docker,
            configured: Budget::new(8, 32),
            is_macos: false,
        };
        assert_eq!(sizing().size(&ask(Some(2), None), &target), Ok(Budget::new(2, 12)));
        assert_eq!(sizing().size(&ask(None, Some(2)), &target), Ok(Budget::new(6, 2)));
    }

    #[test]
    fn the_served_labels_stop_at_the_lowest_limit() {
        let last = |sizing: &JobSizing| {
            let labels = sizing.served_labels();
            let last = |kind: &str| labels.iter().rfind(|label| label.starts_with(kind)).cloned();
            (last("kinhin-cpu"), last("kinhin-memory"))
        };
        let of = |cpu: &str, memory: &str| (Some(cpu.to_owned()), Some(memory.to_owned()));
        assert_eq!(last(&sizing()), of("kinhin-cpu-10", "kinhin-memory-20gb"));
        let unlimited = JobSizing {
            max_cpus: None,
            max_memory_gb: None,
            ..sizing()
        };
        assert_eq!(last(&unlimited), of("kinhin-cpu-12", "kinhin-memory-24gb"));
        assert!(JobSizing::default().served_labels().is_empty());
    }
}
