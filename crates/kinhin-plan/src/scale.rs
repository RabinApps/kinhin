//! How many instances to start, for which account and where, and which idle ones to delete.
//!
//! Ported from `ScalePlan.swift`, its extensions and `Autoscaler.swift`. The caller fills an [`Input`] for one pass and
//! [`Plan::make`] decides everything at once, so the parts cannot disagree.
//!
//! Forges count their demand in two ways. Most report the jobs that wait: a busy instance's job has left the queue, so
//! that instance covers none of it. A GitHub scale set reports every assigned job, also the running ones, so there a
//! busy instance covers its own ([`Input::includes_running`]).
//!
//! Counts are signed, as in Swift: a limit minus what is in use can be negative, for example after a reload lowered it.

mod account;
mod borrow;
mod bounds;
mod budget;
mod capacity;
mod containers;
mod demand;
mod disk;
mod exclude;
mod input;
mod instance;
mod member;
mod min_idle;
mod plan;
mod removal;
mod room;
mod sized;
mod spawn;
mod tart_image;
mod warm;

pub use borrow::Borrow;
pub use bounds::{Bounds, active_count};
pub use budget::Budget;
pub use containers::{ContainerPool, ContainerPools};
pub use disk::{Disk, DiskAdmission, DiskShortage, admit_by_disk};
pub use input::{ByAccount, Input, MacosVms, OutsideRunners, PerAccount, Pins, SingleRunnerTargets};
pub use member::IdleKey;
pub use plan::{Plan, ScaleDown, Slot, SlotReason};
pub use room::Room;
pub use sized::{SizedJob, SizedJobs, SlotSize};
pub use warm::{WarmPool, is_resized};

/// How many there are.
fn count<T>(items: impl IntoIterator<Item = T>) -> i64 {
    items.into_iter().map(|_| 1).sum()
}

/// How many groups of `size` hold `items`, the last one perhaps not full. `size` is at least 1.
fn groups(items: i64, size: i64) -> i64 {
    items.div_euclid(size) + i64::from(items.rem_euclid(size) != 0)
}

/// `count` as a number of items to take; 0 when it is negative.
fn at_least_none(count: i64) -> usize {
    usize::try_from(count).unwrap_or(0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn groups_round_up() {
        for (items, size, expected) in [(0, 3, 0), (1, 3, 1), (3, 3, 1), (4, 3, 2), (-1, 2, 0), (-4, 2, -2)] {
            assert_eq!(groups(items, size), expected, "{items} in {size}");
        }
    }

    #[test]
    fn a_negative_count_takes_nothing() {
        assert_eq!([-1, 0, 2].map(at_least_none), [0, 0, 2]);
        assert_eq!(count(["a", "b"]), 2);
    }
}
