//! What one scaling decision is made from.

use std::collections::{BTreeMap, BTreeSet};

use kinhin_domain::{RuntimeId, Timestamp, VmRecord};

use super::member::Member;
use super::{Borrow, Bounds, Budget, ContainerPools, IdleKey, WarmPool, count};

/// Something for each account, by its name.
pub type ByAccount<T> = BTreeMap<String, T>;

/// What one scaling decision is made from. [`Input::new`] gives a fleet that may start nothing; set the fields that apply.
#[derive(Clone, Debug)]
pub struct Input {
    /// The time of this pass.
    pub now: Timestamp,
    /// Every instance, each with its own id.
    pub records: Vec<VmRecord>,
    /// The jobs of each account on each runtime.
    pub demand: ByAccount<BTreeMap<RuntimeId, i64>>,
    /// The accounts whose demand also counts running jobs (GitHub scale sets).
    pub includes_running: BTreeSet<String>,
    /// The accounts whose runners each start for a job that is there (Kinhin Relay). No instance of theirs waits for one.
    pub on_demand: BTreeSet<String>,
    /// The accounts with a working forge: the ones a new instance can register with.
    pub attached: BTreeSet<String>,
    /// The accounts whose queue could not be read in this pass.
    pub failed_accounts: BTreeSet<String>,
    /// When the queued jobs were created, oldest first. The account whose next job is the oldest is served first.
    pub queue_dates: ByAccount<BTreeMap<RuntimeId, Vec<Timestamp>>>,
    /// The same queue by account and Tart image or container pool.
    pub per_account: PerAccount,
    /// The queued jobs of each named Tart image. The base image ("") takes the other Tart jobs.
    pub image_demand: BTreeMap<String, i64>,
    /// The jobs the user pinned to run next.
    pub pins: Pins,
    /// How many jobs one instance takes at once. Less than 1 counts as 1.
    pub runners_per_vm: i64,
    /// Where an instance takes one job, whatever `runners_per_vm` says.
    pub single_runner: SingleRunnerTargets,
    /// The fleet-wide limits.
    pub bounds: Bounds,
    /// The runtimes that are configured.
    pub runtimes: BTreeSet<RuntimeId>,
    /// The runtime of a record that names none, and of instances started for `min_runners`.
    pub default_runtime: RuntimeId,
    /// How many instances each runtime may have. One that is missing has no limit of its own.
    pub runtime_caps: BTreeMap<RuntimeId, i64>,
    /// How many VMs of macOS there may be, on a host with VMs. `None` for no limit of their own.
    pub macos_vms: Option<MacosVms>,
    /// The runtimes that start nothing for now, after repeated failures.
    pub held_runtimes: BTreeSet<RuntimeId>,
    /// The configured size of one instance, for the runtimes capped by count. An instance that was started larger takes
    /// the room of several.
    pub shapes: BTreeMap<RuntimeId, Budget>,
    /// `min_idle`: how many registered, idle runners to keep.
    pub min_idle: BTreeMap<IdleKey, i64>,
    /// `warm_pool`: how many booted, unregistered VMs to keep.
    pub warm: WarmPool,
    /// The named container pools.
    pub containers: ContainerPools,
    /// `runtimes.borrow_idle`. `None` when it is off, or the host is not shared out between runtimes.
    pub borrow: Option<Borrow>,
    /// The accounts whose runners stay outside the guest.
    pub outside: OutsideRunners,
    /// Where an account gets no runner, by its name. Its jobs there are not in the demand.
    pub refused: BTreeSet<(String, RuntimeId)>,
}

/// The queue by account and member. Empty when it is not known in that detail.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct PerAccount {
    /// The queued jobs of each named container pool.
    pub container_pools: ByAccount<BTreeMap<String, i64>>,
    /// Every account with Tart jobs, with the jobs of each named image. Its other Tart jobs are the base image's.
    pub images: ByAccount<BTreeMap<String, i64>>,
    /// When the queued jobs were created, in the order of [`Input::queue_dates`].
    pub dates: ByAccount<BTreeMap<IdleKey, Vec<Timestamp>>>,
}

/// What the pinned jobs need, in the order of the pins.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Pins {
    /// Their runtimes. While one has unmet demand it gets the next instance.
    pub runtimes: Vec<RuntimeId>,
    /// Their Tart images, "" for the base image. While one has unmet demand, a new Tart instance clones it.
    pub images: Vec<String>,
}

/// Where an instance takes one runner, whatever `runners_per_vm` says. Empty outside `strict`.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct SingleRunnerTargets {
    /// Runtimes whose instances are never shared.
    pub runtimes: BTreeSet<RuntimeId>,
    /// Tart images whose VMs are not shared ("" is the base image).
    pub images: BTreeSet<String>,
    /// The only Tart images whose VMs may be shared. `None` while Tart was not asked which images are macOS.
    pub macos_images: Option<BTreeSet<String>>,
}

impl SingleRunnerTargets {
    /// Whether every instance may be shared.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.runtimes.is_empty() && !self.depends_on_image()
    }

    /// Whether Tart images may differ in how many runners their VMs get.
    #[must_use]
    pub fn depends_on_image(&self) -> bool {
        !self.images.is_empty() || self.macos_images.is_some()
    }

    /// Whether an instance of `runtime`, and for Tart of `image`, takes one runner.
    #[must_use]
    pub fn contains(&self, runtime: RuntimeId, image: &str) -> bool {
        let is_known_other = || self.macos_images.as_ref().is_some_and(|macos| !macos.contains(image));
        self.runtimes.contains(&runtime)
            || (runtime == RuntimeId::Tart && (self.images.contains(image) || is_known_other()))
    }
}

/// How many VMs of macOS run at once, which macOS itself limits for all images together.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct MacosVms {
    /// The most of them.
    pub most: i64,
    /// The Tart images that are known to be Linux ("" is the base image). A VM of any other counts.
    pub linux_images: BTreeSet<String>,
}

/// The accounts whose runners stay outside the guest. They claim no warm VM and cannot use every runtime.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct OutsideRunners {
    /// The accounts, each with the Tart images it may not use ("" is the base image).
    pub refused_images: ByAccount<BTreeSet<String>>,
    /// Whether their steps may run in Apple containers.
    pub in_containers: bool,
    /// Whether their steps may run in Docker containers.
    pub on_docker: bool,
}

impl OutsideRunners {
    /// Whether `account` can use an instance of `runtime`, and for Tart of `image`.
    fn allow(&self, account: &str, runtime: RuntimeId, image: &str) -> bool {
        self.refused_images.get(account).is_none_or(|refused| match runtime {
            RuntimeId::Tart => !refused.contains(image),
            RuntimeId::AppleContainer => self.in_containers,
            RuntimeId::Docker => self.on_docker,
            RuntimeId::HyperV | RuntimeId::Host => false,
        })
    }
}

impl Input {
    /// The input of a fleet with nothing in it, no configured runtime and room for no instance.
    #[must_use]
    pub fn new(now: Timestamp, default_runtime: RuntimeId) -> Self {
        Self {
            now,
            records: Vec::new(),
            demand: BTreeMap::new(),
            includes_running: BTreeSet::new(),
            on_demand: BTreeSet::new(),
            attached: BTreeSet::new(),
            failed_accounts: BTreeSet::new(),
            queue_dates: BTreeMap::new(),
            per_account: PerAccount::default(),
            image_demand: BTreeMap::new(),
            pins: Pins::default(),
            runners_per_vm: 1,
            single_runner: SingleRunnerTargets::default(),
            bounds: Bounds::default(),
            runtimes: BTreeSet::new(),
            default_runtime,
            runtime_caps: BTreeMap::new(),
            macos_vms: None,
            held_runtimes: BTreeSet::new(),
            shapes: BTreeMap::new(),
            min_idle: BTreeMap::new(),
            warm: WarmPool::default(),
            containers: ContainerPools::default(),
            borrow: None,
            outside: OutsideRunners::default(),
            refused: BTreeSet::new(),
        }
    }

    /// The runtime `record` counts for: its own, or the default when it names none this build knows.
    #[must_use]
    pub fn runtime_of(&self, record: &VmRecord) -> RuntimeId {
        record.runtime_id().unwrap_or(self.default_runtime)
    }

    /// How many jobs one instance of `runtime`, and for Tart of `image` ("" is the base image), takes at once.
    #[must_use]
    pub fn jobs_per_instance(&self, runtime: RuntimeId, image: &str) -> i64 {
        if self.single_runner.contains(runtime, image) {
            1
        } else {
            self.runners_per_vm.max(1)
        }
    }

    /// The attached accounts a new instance of `runtime`, and for Tart of `image`, may be registered with. All of them
    /// when none may: the caller then drops the slot.
    #[must_use]
    pub fn accounts_served_by(&self, runtime: RuntimeId, image: &str) -> BTreeSet<&str> {
        let attached = || self.attached.iter().map(String::as_str);
        let able: BTreeSet<&str> = attached()
            .filter(|account| self.outside.allow(account, runtime, image))
            .filter(|account| !self.refused.contains(&((*account).to_owned(), runtime)))
            .collect();
        if able.is_empty() { attached().collect() } else { able }
    }

    /// The instances that should exist for the queue, within the fleet's bounds.
    pub(super) fn desired(&self) -> i64 {
        if self.single_runner.is_empty() || self.runners_per_vm <= 1 {
            let jobs = self.demand.values().flat_map(BTreeMap::values).sum();
            return self.bounds.desired(jobs, self.runners_per_vm);
        }
        // Runtimes and images differ in how many jobs an instance takes, so each needs its own instances.
        let runtimes: BTreeSet<RuntimeId> = self.demand.values().flat_map(BTreeMap::keys).copied().collect();
        let images = self
            .image_demand
            .keys()
            .filter(|image| runtimes.contains(&RuntimeId::Tart) && !image.is_empty())
            .map(|image| Member::new(RuntimeId::Tart, image));
        let whole = runtimes.iter().map(|runtime| Member::new(*runtime, ""));
        let instances = whole.chain(images).map(|member| self.queued_need(member)).sum();
        self.bounds.desired(instances, 1)
    }

    /// The jobs of every account on `runtime`.
    pub(super) fn jobs_on(&self, runtime: RuntimeId) -> i64 {
        self.demand.values().filter_map(|jobs| jobs.get(&runtime)).sum()
    }

    /// The jobs of `account` on `runtime`.
    pub(super) fn account_jobs_on(&self, account: &str, runtime: RuntimeId) -> i64 {
        let jobs = self.demand.get(account).and_then(|jobs| jobs.get(&runtime));
        jobs.copied().unwrap_or(0)
    }

    /// Whether idle runners of one Tart image must not count for the queued jobs of another. That is so when an image has
    /// a floor, when images take different numbers of jobs, and when several accounts have Tart jobs.
    pub(super) fn tells_images_apart(&self) -> bool {
        let has_floor = |(key, floor): (&IdleKey, &i64)| key.member().runtime == RuntimeId::Tart && *floor > 0;
        count(&self.per_account.images) > 1
            || (self.runners_per_vm > 1 && self.single_runner.depends_on_image())
            || self.min_idle.iter().any(has_floor)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use RuntimeId::{AppleContainer, Docker, Host, Tart};

    fn names(names: &[&str]) -> BTreeSet<String> {
        names.iter().map(|name| (*name).to_owned()).collect()
    }

    #[test]
    fn a_shared_vm_needs_a_macos_image_that_may_be_shared() {
        let none = SingleRunnerTargets::default();
        assert!(none.is_empty());
        assert!(!none.contains(Tart, ""));

        let config_only = SingleRunnerTargets {
            runtimes: BTreeSet::from([Docker]),
            images: names(&["linux"]),
            macos_images: None,
        };
        let asked = SingleRunnerTargets {
            macos_images: Some(names(&["", "linux"])),
            ..config_only.clone()
        };
        for (runtime, image, by_config, by_tart) in [
            (Docker, "", true, true),
            (AppleContainer, "linux", false, false),
            (Tart, "", false, false),
            (Tart, "linux", true, true),
            (Tart, "unknown", false, true),
        ] {
            assert_eq!(config_only.contains(runtime, image), by_config, "{runtime:?} {image}");
            assert_eq!(asked.contains(runtime, image), by_tart, "{runtime:?} {image}");
        }
        let runtimes_only = SingleRunnerTargets {
            images: BTreeSet::new(),
            ..config_only
        };
        assert!(!runtimes_only.is_empty());
        assert!(!runtimes_only.depends_on_image());
    }

    // OutsideRunnerFleetTests.testTheScalePlanLetsContainersServeOnlyWhenTheyMay and its Docker counterpart
    #[test]
    fn an_outside_runner_uses_only_the_runtimes_it_may() {
        let mut input = Input::new(Timestamp::from_unix_seconds(0.0).unwrap(), Tart);
        input.attached = names(&["bb", "gh"]);
        let both = BTreeSet::from(["bb", "gh"]);
        let other = BTreeSet::from(["gh"]);
        assert_eq!(input.accounts_served_by(Host, ""), both);

        input.outside.refused_images = BTreeMap::from([("bb".to_owned(), names(&["linux"]))]);
        for (in_containers, on_docker) in [(false, false), (true, false), (false, true)] {
            input.outside.in_containers = in_containers;
            input.outside.on_docker = on_docker;
            let expected = |may| if may { &both } else { &other };
            assert_eq!(&input.accounts_served_by(AppleContainer, ""), expected(in_containers));
            assert_eq!(&input.accounts_served_by(Docker, ""), expected(on_docker));
            assert_eq!(input.accounts_served_by(Host, ""), other);
            assert_eq!(input.accounts_served_by(Tart, ""), both);
            assert_eq!(input.accounts_served_by(Tart, "linux"), other);
        }

        input.attached = names(&["bb"]);
        assert_eq!(input.accounts_served_by(Host, ""), BTreeSet::from(["bb"]));
    }

    #[test]
    fn a_top_up_goes_to_an_account_that_is_not_refused_there() {
        let mut input = Input::new(Timestamp::from_unix_seconds(0.0).unwrap(), Docker);
        input.attached = names(&["old", "new"]);
        input.refused = BTreeSet::from([("old".to_owned(), Docker)]);
        assert_eq!(input.accounts_served_by(Docker, ""), BTreeSet::from(["new"]));
        assert_eq!(input.accounts_served_by(Host, ""), BTreeSet::from(["new", "old"]));
    }
}
