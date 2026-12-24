//! Taking jobs that cannot be served out of the demand, before anything is sized.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::RuntimeId;

use super::demand::image_jobs;
use super::{ByAccount, Input};

impl Input {
    /// Leaves the named container pools `names` out of this pass. Their queued jobs (`demand`, per account and pool) and
    /// their floors go, and they start nothing. So those jobs wait, take no room, and do not start another pool's runner,
    /// which could not take them. The pools' running instances still count for their CPU and memory.
    pub fn exclude_container_pools(&mut self, names: &BTreeSet<String>, demand: &ByAccount<BTreeMap<String, i64>>) {
        self.containers.unavailable.extend(names.iter().cloned());
        self.containers.demand.retain(|name, _| !names.contains(name));
        for by_pool in self.per_account.container_pools.values_mut() {
            by_pool.retain(|name, _| !names.contains(name));
        }
        for (account, by_pool) in demand {
            let excluded = names.iter().filter_map(|name| by_pool.get(name));
            self.drop_jobs(account, RuntimeId::AppleContainer, excluded.sum());
        }
        self.min_idle.retain(|key, _| {
            let member = key.member();
            member.runtime != RuntimeId::AppleContainer || !names.contains(member.name)
        });
    }

    /// Takes the queued jobs of `account` for the named container pool `name` out of the demand. Other accounts may still
    /// start runners of that pool.
    pub fn exclude_container_pool_for(&mut self, account: &str, name: &str) {
        let by_pool = self.per_account.container_pools.get_mut(account);
        let excluded = by_pool.and_then(|by_pool| by_pool.remove(name)).unwrap_or(0);
        if excluded <= 0 {
            return;
        }
        if let Some(jobs) = self.containers.demand.get_mut(name) {
            *jobs = (*jobs - excluded).max(0);
        }
        self.drop_jobs(account, RuntimeId::AppleContainer, excluded);
    }

    /// Takes the queued jobs of `account` for the Tart image `image` out of the demand. "" is the base image, which has
    /// the jobs no other image has.
    pub fn exclude_tart_image_for(&mut self, account: &str, image: &str) {
        let by_runtime = self.demand.get(account);
        let Some(queued) = by_runtime.and_then(|jobs| jobs.get(&RuntimeId::Tart)).copied() else {
            return;
        };
        let mut unlisted = BTreeMap::new();
        let by_image = self.per_account.images.get_mut(account).unwrap_or(&mut unlisted);
        let excluded = image_jobs(queued, by_image, image);
        if excluded <= 0 {
            return;
        }
        let listed = by_image.remove(image).unwrap_or(0);
        if let Some(jobs) = self.image_demand.get_mut(image) {
            *jobs = (*jobs - listed).max(0);
        }
        self.drop_jobs(account, RuntimeId::Tart, excluded);
    }

    /// Takes `excluded` jobs off the demand of `account` on `runtime`, and the entry itself once none is left.
    fn drop_jobs(&mut self, account: &str, runtime: RuntimeId, excluded: i64) {
        let left = self.account_jobs_on(account, runtime) - excluded;
        if let Some(jobs) = self.demand.get_mut(account).filter(|_| excluded > 0) {
            jobs.retain(|other, _| *other != runtime || left > 0);
            jobs.entry(runtime).and_modify(|jobs| *jobs = left);
        }
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::Timestamp;

    use super::*;
    use crate::scale::IdleKey;
    use RuntimeId::{AppleContainer, Docker, Tart};

    fn jobs(counts: &[(&str, i64)]) -> BTreeMap<String, i64> {
        counts.iter().map(|(name, jobs)| ((*name).to_owned(), *jobs)).collect()
    }

    fn input(account: &str, demand: &[(RuntimeId, i64)]) -> Input {
        let mut input = Input::new(Timestamp::from_unix_seconds(0.0).unwrap(), Tart);
        input
            .demand
            .insert(account.to_owned(), demand.iter().copied().collect());
        input
    }

    // OutsideRunnerFleetTests.testJobsForALinuxImageLeaveTheDemand
    #[test]
    fn an_excluded_image_takes_its_jobs_out_of_the_demand() {
        let mut input = input("bb", &[(Tart, 5)]);
        input.per_account.images = BTreeMap::from([("bb".to_owned(), jobs(&[("linux", 2), ("mac", 1)]))]);
        input.image_demand = jobs(&[("linux", 3), ("mac", 1)]);

        input.exclude_tart_image_for("bb", "linux");
        assert_eq!(input.account_jobs_on("bb", Tart), 3);
        assert_eq!(input.image_demand, jobs(&[("linux", 1), ("mac", 1)]));

        // Not listed: nothing to take out.
        let before = input.demand.clone();
        input.exclude_tart_image_for("bb", "linux");
        input.exclude_tart_image_for("gh", "mac");
        assert_eq!(input.demand, before);

        input.exclude_tart_image_for("bb", "");
        assert_eq!(input.account_jobs_on("bb", Tart), 1);
        input.exclude_tart_image_for("bb", "mac");
        assert_eq!(input.demand["bb"], BTreeMap::new());
        assert_eq!(input.image_demand, jobs(&[("linux", 1), ("mac", 0)]));
    }

    #[test]
    fn an_account_without_listed_images_has_only_base_jobs() {
        let mut input = input("bb", &[(Tart, 2)]);
        input.exclude_tart_image_for("bb", "");
        assert_eq!(input.demand["bb"], BTreeMap::new());
    }

    #[test]
    fn excluded_pools_lose_their_jobs_and_floors() {
        let mut input = input("github", &[(AppleContainer, 3), (Tart, 1)]);
        input.demand.insert("idle".to_owned(), BTreeMap::from([(Tart, 1)]));
        input.containers.demand = jobs(&[("big", 2), ("linux", 1)]);
        let demand = BTreeMap::from([
            ("github".to_owned(), jobs(&[("big", 2), ("linux", 1)])),
            ("idle".to_owned(), jobs(&[("linux", 0)])),
            ("gone".to_owned(), jobs(&[("big", 1)])),
        ]);
        input.per_account.container_pools = demand.clone();
        input.min_idle = [
            IdleKey::container_pool("big"),
            IdleKey::container_pool("linux"),
            IdleKey::image("big"),
        ]
        .map(|key| (key, 1))
        .into();

        input.exclude_container_pools(&BTreeSet::from(["big".to_owned()]), &demand);

        assert_eq!(input.demand["github"], BTreeMap::from([(Tart, 1), (AppleContainer, 1)]));
        assert_eq!(input.demand["idle"], BTreeMap::from([(Tart, 1)]));
        assert_eq!(input.demand.get("gone"), None);
        assert_eq!(input.containers.demand, jobs(&[("linux", 1)]));
        assert_eq!(input.containers.unavailable, BTreeSet::from(["big".to_owned()]));
        assert_eq!(input.per_account.container_pools["github"], jobs(&[("linux", 1)]));
        let floors: Vec<String> = input.min_idle.keys().map(ToString::to_string).collect();
        assert_eq!(floors, ["appleContainer/linux", "tart/big"]);
    }

    #[test]
    fn a_pool_can_be_excluded_for_one_account() {
        let mut input = input("a", &[(AppleContainer, 3), (Docker, 1)]);
        input
            .demand
            .insert("b".to_owned(), BTreeMap::from([(AppleContainer, 1)]));
        input.containers.demand = jobs(&[("big", 3)]);
        input.per_account.container_pools = BTreeMap::from([
            ("a".to_owned(), jobs(&[("big", 2), ("small", 1)])),
            ("b".to_owned(), jobs(&[("big", 1)])),
        ]);

        input.exclude_container_pool_for("a", "big");
        assert_eq!(input.demand["a"], BTreeMap::from([(AppleContainer, 1), (Docker, 1)]));
        assert_eq!(input.demand["b"], BTreeMap::from([(AppleContainer, 1)]));
        assert_eq!(input.containers.demand, jobs(&[("big", 1)]));

        // A second time, or for an account without jobs, changes nothing.
        let before = input.demand.clone();
        input.exclude_container_pool_for("a", "big");
        input.exclude_container_pool_for("gone", "big");
        assert_eq!(input.demand, before);

        // The pool's total may be missing.
        input.exclude_container_pool_for("a", "small");
        assert_eq!(input.demand["a"], BTreeMap::from([(Docker, 1)]));
        assert_eq!(input.containers.demand, jobs(&[("big", 1)]));
    }
}
