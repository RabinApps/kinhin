//! An amount of CPU and memory.

use std::iter::Sum;
use std::ops::{Add, Mul, Sub};

/// An amount of CPU and memory: what is left of a host, or what one instance takes. What is left can be negative.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord)]
pub struct Budget {
    /// CPU cores.
    pub cpu: i64,
    /// Memory in GB.
    pub memory_gb: i64,
}

impl Budget {
    /// This much CPU and memory.
    #[must_use]
    pub const fn new(cpu: i64, memory_gb: i64) -> Self {
        Self { cpu, memory_gb }
    }

    /// How many instances of `shape` fit. None for a shape without CPU; a shape without memory is limited by CPU alone.
    #[must_use]
    pub fn count(self, shape: Self) -> i64 {
        if shape.cpu <= 0 {
            return 0;
        }
        let by_cpu = self.cpu / shape.cpu;
        let fitting = if shape.memory_gb > 0 {
            by_cpu.min(self.memory_gb / shape.memory_gb)
        } else {
            by_cpu
        };
        fitting.max(0)
    }

    /// Whether one instance of `shape` fits.
    #[must_use]
    pub const fn holds(self, shape: Self) -> bool {
        shape.cpu <= self.cpu && shape.memory_gb <= self.memory_gb
    }
}

impl Add for Budget {
    type Output = Self;

    fn add(self, other: Self) -> Self {
        Self::new(self.cpu + other.cpu, self.memory_gb + other.memory_gb)
    }
}

impl Sub for Budget {
    type Output = Self;

    fn sub(self, other: Self) -> Self {
        Self::new(self.cpu - other.cpu, self.memory_gb - other.memory_gb)
    }
}

impl Mul<i64> for Budget {
    type Output = Self;

    fn mul(self, times: i64) -> Self {
        Self::new(self.cpu * times, self.memory_gb * times)
    }
}

impl Sum for Budget {
    fn sum<I: Iterator<Item = Self>>(budgets: I) -> Self {
        budgets.fold(Self::default(), Add::add)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_scarcer_resource_decides_how_many_fit() {
        for (budget, shape, expected) in [
            (Budget::new(16, 64), Budget::new(4, 8), 4),
            (Budget::new(16, 20), Budget::new(4, 8), 2),
            (Budget::new(16, 0), Budget::new(4, 0), 4),
            (Budget::new(16, 64), Budget::new(0, 8), 0),
            (Budget::new(-8, 64), Budget::new(4, 8), 0),
            (Budget::new(8, -64), Budget::new(4, 8), 0),
        ] {
            assert_eq!(budget.count(shape), expected, "{shape:?} in {budget:?}");
        }
    }

    #[test]
    fn a_shape_fits_when_both_resources_do() {
        let budget = Budget::new(4, 8);
        assert!(budget.holds(Budget::new(4, 8)));
        assert!(!budget.holds(Budget::new(5, 8)));
        assert!(!budget.holds(Budget::new(4, 9)));
    }
}
