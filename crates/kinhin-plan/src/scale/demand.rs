//! Which jobs wait without an instance that can take them.

use std::borrow::Borrow;
use std::collections::BTreeMap;

use kinhin_domain::{RuntimeId, VmPhase};

use super::instance::Instance;
use super::member::Member;
use super::{Input, count, groups};

/// What an account's demand counts.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
enum DemandKind {
    /// The jobs that wait.
    Queued,
    /// The jobs that wait, and the ones that run.
    QueuedAndRunning,
}

/// The jobs for the Tart image `image`, of `queued` Tart jobs. The base image ("") has the jobs that no named image has,
/// and never fewer than `by_image` lists for it.
pub(super) fn image_jobs<K: Borrow<str> + Ord>(queued: i64, by_image: &BTreeMap<K, i64>, image: &str) -> i64 {
    let listed = by_image.get(image).copied().unwrap_or(0);
    if !image.is_empty() {
        return listed;
    }
    let named: i64 = by_image
        .iter()
        .filter(|(name, _)| !(*name).borrow().is_empty())
        .map(|(_, jobs)| jobs)
        .sum();
    listed.max(queued - named)
}

impl Input {
    /// Whether `instance` covers demand of its account. A busy one covers only demand that counts running jobs, and a
    /// retiring one none.
    pub(super) fn covers(&self, instance: &Instance<'_>) -> bool {
        !instance.is_retiring
            && (instance.phase != VmPhase::Busy || self.kind_of(instance.account) == DemandKind::QueuedAndRunning)
    }

    /// Whether `instance` is, or will be, free for a job of `member`.
    pub(super) fn is_free_for(&self, member: Member<'_>, instance: &Instance<'_>) -> bool {
        instance.member == member && instance.phase != VmPhase::Warm && self.covers(instance)
    }

    /// How many instances each runtime needs beyond `instances`. A runtime that needs none is left out.
    pub(super) fn unmet(&self, instances: &[Instance<'_>]) -> BTreeMap<RuntimeId, i64> {
        let mut jobs: BTreeMap<(RuntimeId, DemandKind), i64> = BTreeMap::new();
        for (account, by_runtime) in &self.demand {
            for (runtime, count) in by_runtime {
                *jobs.entry((*runtime, self.kind_of(Some(account)))).or_default() += (*count).max(0);
            }
        }
        let mut unmet: BTreeMap<RuntimeId, i64> = BTreeMap::new();
        for ((runtime, kind), jobs) in jobs {
            let supply = count(instances.iter().filter(|instance| {
                instance.member.runtime == runtime && self.kind_of(instance.account) == kind && self.covers(instance)
            }));
            let wanted = groups(jobs, self.jobs_per_instance(runtime, ""));
            *unmet.entry(runtime).or_default() += (wanted - supply).max(0);
        }
        // An idle runner of one image or pool is no supply for the jobs of another.
        if self.tells_images_apart() {
            let named = self.image_demand.keys().filter(|image| !image.is_empty());
            let images = named.map(String::as_str).chain([""]);
            let members = images.map(|image| Member::new(RuntimeId::Tart, image));
            let tart = unmet.entry(RuntimeId::Tart).or_default();
            let of_images = self.unmet_across(members, instances);
            // Above, the jobs of every image count with the runners in a VM of the base image. Where another image has more,
            // that asks for VMs which no job waits for.
            let has_one_density = self.runners_per_vm <= 1 || !self.single_runner.depends_on_image();
            *tart = if has_one_density {
                of_images.max(*tart)
            } else {
                of_images
            };
        }
        let pools = self.containers.iter().map(|(member, _)| member);
        let containers = unmet.entry(RuntimeId::AppleContainer).or_default();
        *containers = self.unmet_across(pools, instances).max(*containers);
        unmet.retain(|_, count| *count > 0);
        unmet
    }

    /// How many instances `member` needs beyond `instances`. Negative when it has spare ones and the queue is not known
    /// per account.
    pub(super) fn unmet_of(&self, member: Member<'_>, instances: &[Instance<'_>]) -> i64 {
        self.unmet_by_account(member, instances)
            .unwrap_or_else(|| self.queued_need(member) - self.free_for(member, instances))
    }

    /// How many instances the queued jobs of `member` need.
    pub(super) fn queued_need(&self, member: Member<'_>) -> i64 {
        let jobs = if member.is_container_pool() {
            self.containers.demand.get(member.name).copied().unwrap_or(0)
        } else {
            let queued = self.jobs_on(member.runtime);
            if member.runtime == RuntimeId::Tart {
                image_jobs(queued, &self.image_demand, member.name)
            } else {
                queued
            }
        };
        groups(jobs, self.jobs_per_instance(member.runtime, member.name))
    }

    /// How many instances `member` is short of its queued jobs and its `min_idle` floor together. 0 without a floor.
    pub(super) fn idle_shortfall(&self, member: Member<'_>, instances: &[Instance<'_>]) -> i64 {
        let floor = self.min_idle.get(&member.to_key()).copied().unwrap_or(0);
        if floor <= 0 {
            return 0;
        }
        (self.queued_need(member) + floor - self.free_for(member, instances)).max(0)
    }

    /// Each account's queued jobs for `member`, without the accounts that have none. `None` when the queue is not known
    /// per account for it.
    pub(super) fn account_demand(&self, member: Member<'_>) -> Option<BTreeMap<&str, i64>> {
        let pools = &self.per_account.container_pools;
        let images = &self.per_account.images;
        let mut demand: BTreeMap<&str, i64> = if member.is_container_pool() && !pools.is_empty() {
            let jobs = |by_pool: &BTreeMap<String, i64>| by_pool.get(member.name).copied().unwrap_or(0);
            pools
                .iter()
                .map(|(account, by_pool)| (account.as_str(), jobs(by_pool)))
                .collect()
        } else if member.runtime == RuntimeId::Tart && !images.is_empty() {
            let queued = |account| self.account_jobs_on(account, RuntimeId::Tart);
            images
                .iter()
                .map(|(account, by_image)| (account.as_str(), image_jobs(queued(account), by_image, member.name)))
                .collect()
        } else {
            return None;
        };
        demand.retain(|_, jobs| *jobs > 0);
        Some(demand)
    }

    /// As [`Input::unmet_of`], with each account's jobs against its own instances: a runner registered with one account
    /// cannot take the job of another. An instance of no known account serves any of them.
    fn unmet_by_account(&self, member: Member<'_>, instances: &[Instance<'_>]) -> Option<i64> {
        let demand = self.account_demand(member)?;
        let free: Vec<Option<&str>> = instances
            .iter()
            .filter(|instance| self.is_free_for(member, instance))
            .map(|instance| instance.account)
            .collect();
        let free_with = |account| count(free.iter().filter(|other| **other == account));
        let jobs_per_instance = self.jobs_per_instance(member.runtime, member.name);
        let unmet: i64 = demand
            .into_iter()
            .map(|(account, jobs)| (groups(jobs, jobs_per_instance) - free_with(Some(account))).max(0))
            .sum();
        Some((unmet - free_with(None)).max(0))
    }

    fn unmet_across<'a>(&self, members: impl Iterator<Item = Member<'a>>, instances: &[Instance<'_>]) -> i64 {
        members.map(|member| self.unmet_of(member, instances).max(0)).sum()
    }

    fn free_for(&self, member: Member<'_>, instances: &[Instance<'_>]) -> i64 {
        count(instances.iter().filter(|instance| self.is_free_for(member, instance)))
    }

    /// What the demand of `account` counts. An instance without an account counts as one of jobs that wait.
    fn kind_of(&self, account: Option<&str>) -> DemandKind {
        if self.includes_running.contains(account.unwrap_or_default()) {
            DemandKind::QueuedAndRunning
        } else {
            DemandKind::Queued
        }
    }
}
