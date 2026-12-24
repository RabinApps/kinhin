//! Named container pools (`container.pools:`).
//!
//! Each pool has its own labels, so an idle runner of one cannot take a job of another. A new instance goes to the pool
//! with the most unmet jobs that still fits: under its own maximum, and within the CPU and memory the pools share.

use std::cmp::Reverse;
use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{RuntimeId, VmRecord};

use super::instance::Instance;
use super::member::Member;
use super::{Budget, Input, count};

/// One named container pool.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct ContainerPool {
    /// What one instance takes.
    pub shape: Budget,
    /// `max`: how many instances it may have.
    pub max: Option<i64>,
}

/// The named container pools. Without any, the `container:` section is one pool that only its count limits.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct ContainerPools {
    /// The pools by name.
    pub pools: BTreeMap<String, ContainerPool>,
    /// The pool an instance without a known pool counts for.
    pub default_pool: String,
    /// The CPU and memory the pools share. `None` for no limit but the count.
    pub budget: Option<Budget>,
    /// The queued jobs of each pool.
    pub demand: BTreeMap<String, i64>,
    /// The pools that may start nothing in this pass.
    pub unavailable: BTreeSet<String>,
}

impl ContainerPools {
    /// The pool an instance started in `pool` counts for: that one while it is configured, else the default. "" without
    /// named pools.
    pub(super) fn resolve<'a>(&'a self, pool: Option<&str>) -> &'a str {
        if self.pools.is_empty() {
            return "";
        }
        pool.and_then(|name| self.pools.get_key_value(name))
            .map_or(&self.default_pool, |(name, _)| name)
    }

    /// The pools by name.
    pub(super) fn iter(&self) -> impl Iterator<Item = (Member<'_>, ContainerPool)> {
        self.pools
            .iter()
            .map(|(name, pool)| (Member::new(RuntimeId::AppleContainer, name), *pool))
    }
}

/// How many of `instances` count for `member`.
pub(super) fn count_of(member: Member<'_>, instances: &[Instance<'_>]) -> i64 {
    count(instances.iter().filter(|instance| instance.member == member))
}

impl Input {
    /// The named pool an Apple container `record` counts for: its own while it is configured, else the default. "" without
    /// named pools.
    #[must_use]
    pub fn container_pool_of(&self, record: &VmRecord) -> &str {
        self.containers.resolve(record.pool.as_deref())
    }

    /// The CPU and memory that the named pools' instances take.
    pub(super) fn container_usage(&self, instances: &[Instance<'_>]) -> Budget {
        let containers = instances
            .iter()
            .filter(|instance| instance.member.runtime == RuntimeId::AppleContainer);
        containers
            .filter_map(|instance| {
                let pool = self.containers.pools.get(instance.member.name)?;
                Some(instance.size_or(pool.shape))
            })
            .sum()
    }

    /// Whether one more instance of the named pool `name` fits beside `instances`.
    pub(super) fn container_pool_fits(&self, name: &str, instances: &[Instance<'_>]) -> bool {
        let Some(pool) = self.containers.pools.get(name) else {
            return false;
        };
        let member = Member::new(RuntimeId::AppleContainer, name);
        let is_full = pool.max.is_some_and(|max| count_of(member, instances) >= max);
        if is_full || self.containers.unavailable.contains(name) {
            return false;
        }
        if let Some(borrow) = &self.borrow {
            return self
                .free_room(borrow, RuntimeId::AppleContainer, instances)
                .holds(pool.shape);
        }
        self.containers
            .budget
            .is_none_or(|budget| (budget - self.container_usage(instances)).holds(pool.shape))
    }

    /// The named pool a new instance starts in: of those that fit, the one with the most unmet jobs, and the first by name
    /// among equals. `None` when jobs wait and none of their pools fits: another pool's runner could not take them. With
    /// no job waiting, the default pool, else the first that fits.
    pub(super) fn choose_container_pool(&self, instances: &[Instance<'_>]) -> Option<&str> {
        let fits = |name: &str| self.container_pool_fits(name, instances);
        let waiting: Vec<(i64, &str)> = self
            .containers
            .iter()
            .map(|(member, _)| (self.unmet_of(member, instances), member.name))
            .filter(|(unmet, _)| *unmet > 0)
            .collect();
        if waiting.is_empty() {
            let default = self.containers.default_pool.as_str();
            let mut by_name = self.containers.pools.keys().map(String::as_str);
            return Some(default)
                .filter(|name| fits(name))
                .or_else(|| by_name.find(|name| fits(name)));
        }
        let fitting = waiting.into_iter().filter(|(_, name)| fits(name));
        fitting
            .max_by_key(|(unmet, name)| (*unmet, Reverse(*name)))
            .map(|(_, name)| name)
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::{Timestamp, VmPhase};

    use super::*;

    fn record(pool: Option<&str>) -> VmRecord {
        let now = Timestamp::from_unix_seconds(0.0).unwrap();
        let mut record = VmRecord::new("kinhin-1", VmPhase::Ready, now);
        record.set_runtime_id(Some(RuntimeId::AppleContainer));
        record.pool = pool.map(str::to_owned);
        record
    }

    fn input(budget: Budget) -> Input {
        let mut input = Input::new(Timestamp::from_unix_seconds(0.0).unwrap(), RuntimeId::AppleContainer);
        let pool = ContainerPool {
            shape: Budget::new(2, 7),
            max: None,
        };
        input.containers.pools = BTreeMap::from([("linux".to_owned(), pool)]);
        "linux".clone_into(&mut input.containers.default_pool);
        input.containers.budget = Some(budget);
        input
    }

    // OutsideRunnerFleetTests.testAnOutsideContainerInstanceCountsAgainstTheContainerBudget
    #[test]
    fn an_instance_counts_against_the_shared_budget() {
        let record = record(Some("linux"));
        let roomy = input(Budget::new(4, 14));
        assert_eq!(roomy.runtime_of(&record), RuntimeId::AppleContainer);
        let running = [roomy.instance(&record)];
        assert_eq!(roomy.container_usage(&running), Budget::new(2, 7));
        assert!(roomy.container_pool_fits("linux", &running));
        assert!(!roomy.container_pool_fits("gone", &running));

        let full = input(Budget::new(2, 7));
        assert!(!full.container_pool_fits("linux", &[full.instance(&record)]));
    }

    #[test]
    fn an_instance_of_an_unknown_pool_counts_for_the_default_pool() {
        let mut input = input(Budget::new(4, 14));
        for pool in [None, Some("gone"), Some("linux")] {
            assert_eq!(input.container_pool_of(&record(pool)), "linux");
            assert_eq!(input.idle_key_of(&record(pool)).to_string(), "appleContainer/linux");
        }
        // A default that is no pool either takes nothing of the budget.
        "gone".clone_into(&mut input.containers.default_pool);
        let lost = record(None);
        assert_eq!(input.container_usage(&[input.instance(&lost)]), Budget::default());

        input.containers = ContainerPools::default();
        assert_eq!(input.container_pool_of(&record(Some("linux"))), "");
    }
}
