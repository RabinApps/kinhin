//! The fleet-wide limits, and the count they allow.

use kinhin_domain::VmRecord;

use super::{count, groups};

/// How many instances the whole fleet may have.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Bounds {
    /// `min_runners`: how many to keep without any job.
    pub min_runners: i64,
    /// `max_runners`.
    pub max_runners: i64,
    /// The most the host has room for.
    pub capacity: i64,
}

impl Bounds {
    /// The most instances the fleet may have.
    #[must_use]
    pub fn cap(self) -> i64 {
        self.max_runners.min(self.capacity)
    }

    /// How many instances should exist for `jobs` when each takes `runners_per_vm` of them. The cap wins over
    /// `min_runners`.
    #[must_use]
    pub fn desired(self, jobs: i64, runners_per_vm: i64) -> i64 {
        groups(jobs, runners_per_vm.max(1))
            .max(self.min_runners)
            .min(self.cap())
    }

    /// How many jobs the fleet can run at once.
    #[must_use]
    pub fn job_capacity(self, runners_per_vm: i64) -> i64 {
        self.cap() * runners_per_vm.max(1)
    }
}

/// How many of `records` are a runner, or on their way to being one.
#[must_use]
pub fn active_count(records: &[VmRecord]) -> i64 {
    count(records.iter().filter(|record| record.phase.is_active()))
}

#[cfg(test)]
mod tests {
    use kinhin_domain::{Timestamp, VmPhase};

    use super::*;

    fn bounds(min_runners: i64, max_runners: i64, capacity: i64) -> Bounds {
        Bounds {
            min_runners,
            max_runners,
            capacity,
        }
    }

    // AutoscalerTests

    #[test]
    fn the_desired_count_follows_the_queue_within_the_bounds() {
        for (jobs, bounds, per_vm, expected) in [
            (0, bounds(0, 4, 4), 1, 0),
            (3, bounds(0, 4, 4), 1, 3),
            // max_runners, then the host, bind.
            (10, bounds(0, 4, 4), 1, 4),
            (10, bounds(0, 8, 2), 1, 2),
            // min_runners is a floor that yields to the host.
            (0, bounds(2, 4, 4), 1, 2),
            (0, bounds(3, 4, 1), 1, 1),
            // Several jobs per instance: rounded up, and min_runners still counts instances.
            (12, bounds(0, 4, 4), 6, 2),
            (5, bounds(0, 4, 4), 2, 3),
            (0, bounds(2, 4, 4), 3, 2),
            (40, bounds(0, 8, 2), 8, 2),
        ] {
            assert_eq!(
                bounds.desired(jobs, per_vm),
                expected,
                "{jobs} jobs, {bounds:?}, {per_vm} per VM"
            );
        }
    }

    #[test]
    fn less_than_one_runner_per_vm_counts_as_one() {
        for jobs in [0, 1, 3, 7, 20] {
            let bounds = bounds(2, 4, 8);
            assert_eq!(bounds.desired(jobs, 0), bounds.desired(jobs, 1));
        }
        assert_eq!(bounds(0, 2, 4).job_capacity(0), 2);
    }

    #[test]
    fn the_job_capacity_is_the_capped_instances_times_their_runners() {
        assert_eq!(bounds(0, 2, 2).job_capacity(6), 12);
        assert_eq!(bounds(0, 4, 2).job_capacity(3), 6);
        assert_eq!(bounds(0, 2, 4).job_capacity(1), 2);
    }

    #[test]
    fn deleting_and_failed_instances_are_not_active() {
        let now = Timestamp::from_unix_seconds(1_800_000_000.0).unwrap();
        let records = [
            VmPhase::Ready,
            VmPhase::Busy,
            VmPhase::Booting,
            VmPhase::Deleting,
            VmPhase::Failed,
        ]
        .map(|phase| VmRecord::new(phase.as_str(), phase, now));
        assert_eq!(active_count(&records), 3);
    }
}
