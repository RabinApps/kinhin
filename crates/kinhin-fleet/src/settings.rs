//! What a config asks of this engine, as one value that never changes. `Capacity+Config.swift`,
//! `RuntimeCapacity+Config.swift` and the parts of `Router.swift` that containers and the machine itself need.

mod density;
mod fitting;
mod general;
mod host;
pub(crate) mod labels;
mod network;
mod no_room;
mod places;
mod pools;
mod relay;
mod scale_sets;
mod unsupported;

use std::time::Duration;

use kinhin_config::{Account, Config, DEFAULT_IMAGE, Eta, Healing, ImageUpdateMode, ImageUpdates, Project, Route};
use kinhin_core::host::{HostResources, OS};
use kinhin_domain::{
    BuildKind, ForgeId, HostArch, HostOs, IsolationMode, IsolationPolicy, LinuxPlatform, RepoRoute, RuntimeId,
    StepFrontEnd, StepPairings, VmRecord,
};
use kinhin_images::{AppleBake, Candidate, ProjectImageLimits};
use kinhin_plan::scale::Bounds;

use crate::image_updates::Followed;
use crate::isolation::{is_strict, policy, pool_name, runtime_of};

pub(crate) use density::{Density, Systems};
pub(crate) use fitting::no_runner;
pub(crate) use general::General;
pub(crate) use host::HostPool;
pub use no_room::PoolWithoutRoom;
pub use places::{PoolLabels, RuntimePlace};
pub(crate) use pools::{Pool, Pools, Shares};
pub use unsupported::Unsupported;

/// One account, and what its runners need.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct AccountSettings {
    /// The account as it is configured.
    pub account: Account,
    /// How isolated each of its runners is.
    pub isolation: IsolationMode,
    /// The host of its server, when that is on this machine or a private network.
    pub(crate) private_server: Option<String>,
    /// A route sends jobs of its repository to the machine itself.
    pub(crate) has_host_route: bool,
}

/// What the guests get, whatever job they are for. `strict` knows better.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Guests {
    sandbox: bool,
    runner_user_sudo: bool,
    /// Every VM reaches the internet only.
    softnet: bool,
}

/// What a runner that is not strict does after its job.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum JobsPerRunner {
    /// It goes, with its instance.
    One,
    /// It takes the next one, in the same instance.
    Many,
}

/// Everything the engine takes from the config and the machine: the pools of containers that
/// serve the accounts, and the machine itself for the jobs that a route sends there.
#[derive(Clone, Debug, PartialEq)]
pub struct Settings {
    /// The system of this machine.
    pub(crate) os: HostOs,
    /// Where `strict` keeps a runner outside its guest.
    pub(crate) pairings: StepPairings,
    pub(crate) accounts: Vec<AccountSettings>,
    /// `labels:` of the config. GitHub jobs that ask for all of them are the fleet's.
    pub(crate) fleet_labels: Vec<String>,
    /// The names of `placement:`, when it is on.
    pub(crate) general: Option<General>,
    /// The containers.
    pub(crate) pools: Pools,
    /// How many of them there may be.
    pub(crate) shares: Shares,
    /// The runners on the machine itself, if a route sends jobs to them.
    pub(crate) host: Option<HostPool>,
    routes: Vec<Route>,
    pub(crate) boot_timeout: Duration,
    /// A VM that waited in the warm pool for longer is replaced.
    pub(crate) warm_max_age: Duration,
    guests: Guests,
    /// `vm.ephemeral`.
    jobs: JobsPerRunner,
    /// How many runners an instance gets.
    pub(crate) density: Density,
    /// What the config says about the systems in the VMs.
    pub(crate) systems: Systems,
    pub(crate) bounds: Bounds,
    pub(crate) disk_reserve_gb: i64,
    /// Seconds between two looks at the queue.
    pub(crate) poll_interval: u32,
    pub(crate) auto_resume: bool,
    pub(crate) healing: Healing,
    /// Whether `tart_cache:` limits what Tart pulled.
    pub(crate) has_tart_bounds: bool,
    /// Whether a project fills the toolchain cache and `toolchain_cache:` lets kinhin prune it by itself.
    pub(crate) prunes_toolchain_cache: bool,
    pub(crate) eta: Eta,
    pub(crate) image_updates: ImageUpdates,
    /// The images to look for newer bases of.
    pub(crate) followed: Vec<Followed>,
    /// What single repositories need in their VMs. Empty without VMs.
    pub(crate) projects: Vec<Project>,
    /// How many images there may be for them, and for how long.
    pub(crate) project_limits: ProjectImageLimits,
    /// For the log, when the engine starts.
    pub(crate) notes: Vec<String>,
}

impl Settings {
    /// Takes what this engine can do from `config`, for this machine, which has `host`.
    ///
    /// # Errors
    /// [`Unsupported`] with everything in `config` that this engine cannot do.
    pub fn new(config: &Config, host: &HostResources) -> Result<Self, Unsupported> {
        Self::on(OS, config, host)
    }

    /// The same for a machine with `os`.
    ///
    /// # Errors
    /// As for [`new`](Self::new).
    pub fn on(os: HostOs, config: &Config, host: &HostResources) -> Result<Self, Unsupported> {
        let mut pools = unsupported::check(os, config)?;
        let general = General::new(config, &pools);
        pools.register(general.as_ref());
        let accounts: Vec<_> = config
            .accounts
            .iter()
            .map(|account| AccountSettings::new(config, account))
            .collect();
        let shares = Shares::new(config, &pools, host);
        let has_vms = pools.on(RuntimeId::Tart).next().is_some();
        let routes = config.runtimes.as_ref().map(|runtimes| runtimes.routes.clone());
        let routes = routes.unwrap_or_default();
        Ok(Self {
            os,
            pairings: StepPairings::served(BuildKind::Release, |_| None),
            host: HostPool::new(config, &routes),
            routes,
            fleet_labels: config.fleet.labels.clone(),
            general,
            boot_timeout: Duration::from_secs(u64::try_from(config.guest.boot_timeout).unwrap_or(0)),
            warm_max_age: Duration::from_mins(u64::try_from(config.fleet.warm_max_age_minutes).unwrap_or(0)),
            guests: Guests {
                sandbox: config.guest.runner_sandbox,
                runner_user_sudo: config.guest.runner_user_sudo,
                // Without VMs nobody asks.
                softnet: config.guest.softnet && has_vms,
            },
            jobs: if config.vm.ephemeral {
                JobsPerRunner::One
            } else {
                JobsPerRunner::Many
            },
            density: Density::new(config, &accounts, has_vms),
            systems: Systems::new(config),
            bounds: Bounds {
                min_runners: config.fleet.min_runners,
                max_runners: config.fleet.max_runners,
                // Not the free disk, as Swift does: a fleet that starts on a full disk would stay without runners after
                // someone made room. Each spawn looks at it instead, and says so when it is short.
                capacity: shares.total.min(config.fleet.max_runners),
            },
            disk_reserve_gb: config.reserve.disk_gb,
            poll_interval: u32::try_from(config.fleet.poll_interval).unwrap_or(u32::MAX),
            auto_resume: config.fleet.auto_resume,
            healing: config.healing.clone(),
            has_tart_bounds: config.tart_cache.is_bounded(),
            prunes_toolchain_cache: config.toolchain_cache.auto_prune
                && config.projects.iter().any(|project| project.share_cache),
            eta: config.eta.clone(),
            followed: followed(config, &pools),
            image_updates: config.image_updates.clone(),
            projects: config.projects.iter().filter(|_| has_vms).cloned().collect(),
            project_limits: ProjectImageLimits {
                most: usize::try_from(config.max_project_images).unwrap_or_default(),
                max_age_days: u32::try_from(config.toolchain_cache.max_age_days).unwrap_or_default(),
            },
            notes: notes(config, &pools, &shares, host.arch),
            accounts,
            pools,
            shares,
        })
    }

    /// The same, where `strict` serves `pairings`. Without this it serves what a release serves.
    #[must_use]
    pub fn serving(self, pairings: StepPairings) -> Self {
        Self { pairings, ..self }
    }

    /// The accounts, in the order of the config.
    #[must_use]
    pub fn accounts(&self) -> &[AccountSettings] {
        &self.accounts
    }

    /// The account `name`, if it is configured.
    pub(crate) fn account(&self, name: &str) -> Option<&AccountSettings> {
        self.accounts
            .iter()
            .find(|account| account.account.name.as_str() == name)
    }

    /// How many jobs the fleet can run at once, where `systems` are those in its VMs.
    pub(crate) fn job_capacity(&self, systems: &Systems) -> i64 {
        self.density.job_capacity(self.bounds, &self.shares.caps, systems)
    }

    /// Whether a VM for jobs that need `mode` reaches the internet only. A container has other means.
    pub(crate) fn has_softnet(&self, runtime: RuntimeId, mode: IsolationMode) -> bool {
        runtime == RuntimeId::Tart && (self.guests.softnet || mode == IsolationMode::Strict)
    }

    /// The pool that `record`'s instance is from.
    pub(crate) fn pool_of(&self, record: &VmRecord) -> &Pool {
        self.pools.of(runtime_of(record), pool_name(record))
    }

    /// What the runtime needs to know to build `record`'s instance and its runners.
    pub(crate) fn route_of(&self, record: &VmRecord) -> RepoRoute {
        let route = RepoRoute {
            ephemeral: !self.reuses(record),
            ..self.route(policy(record), self.pool_of(record))
        };
        match self.pools.project_image(pool_name(record)) {
            Some(image) => RepoRoute {
                image: image.to_owned(),
                ..route
            },
            None => route,
        }
    }

    /// Whether each runner of an account with `isolation` gets a sandbox. A strict instance has one runner, and nothing to
    /// keep it from.
    pub(crate) fn is_sandboxed(&self, isolation: IsolationMode) -> bool {
        self.guests.sandbox && isolation != IsolationMode::Strict
    }

    /// The same for a new instance from `pool`.
    pub(crate) fn route(&self, isolation: IsolationPolicy, pool: &Pool) -> RepoRoute {
        let sandbox = self.is_sandboxed(isolation.mode);
        RepoRoute {
            runner_user_sudo: self.guests.runner_user_sudo && isolation.runner_user_sudo && !sandbox,
            runner_sandbox: sandbox,
            isolation,
            container_pool: pool.container_name().map(str::to_owned),
            // The runtime takes the repository from the forge; Swift passes the scope of the GitHub account here.
            ..RepoRoute::new("", &pool.image, true, self.boot_timeout)
        }
    }

    /// Whether the runners of `record`'s instance may take one job after another. Never where a job must not find what
    /// another one left: a strict instance serves one job whatever `vm.ephemeral` says, as in Swift, and so does a runner on
    /// the machine itself.
    pub(crate) fn reuses(&self, record: &VmRecord) -> bool {
        self.jobs == JobsPerRunner::Many && !is_strict(record) && runtime_of(record) != RuntimeId::Host
    }

    /// Whether `record`'s runners, if they are registered, have every label that they would get now. A job that asks for a
    /// new one would wait for ever beside them. One that does not say which it has is from an earlier build.
    pub(crate) fn has_labels(&self, record: &VmRecord) -> bool {
        record.registered_labels.as_ref().is_none_or(|own| {
            let has = |label: &String| own.iter().any(|own| own.eq_ignore_ascii_case(label));
            self.labels_of(record).iter().all(has)
        })
    }

    /// Whether an instance that is not strict has what `runner_sandbox` and `runner_user_sudo` ask for now.
    pub(crate) fn meets_guest_settings(&self, record: &VmRecord) -> bool {
        // A runner that is alone and has no sandbox is the guest's own user, who has sudo whatever the setting says.
        let is_shared = record.runners.unwrap_or(self.density.most()) > 1;
        let sudo_fits = !is_shared || self.guests.runner_user_sudo || record.runner_sudo == Some(false);
        let softnet_fits =
            !self.guests.softnet || runtime_of(record) != RuntimeId::Tart || record.softnet == Some(true);
        (!self.guests.sandbox || record.sandbox == Some(true)) && sudo_fits && softnet_fits
    }
}

impl AccountSettings {
    fn new(config: &Config, account: &Account) -> Self {
        let mut routes = config.runtimes.iter().flat_map(|runtimes| &runtimes.routes);
        Self {
            account: account.clone(),
            isolation: config.required_isolation(account),
            // A runner of Kinhin Relay only talks to GitHub.
            private_server: (account.forge != ForgeId::KinhinRelay)
                .then(|| account.instance.as_deref().and_then(network::private_host))
                .flatten(),
            has_host_route: routes.any(|route| host::sends_to_host(route, &account.scope)),
        }
    }

    /// Whether no guest may hold the credential of its runners: it is good for more than one job.
    pub(crate) fn needs_outside_runner(&self) -> bool {
        self.isolation == IsolationMode::Strict && self.has_outside_front_end()
    }

    /// Whether there is a way to keep its runners outside their guests.
    pub(crate) fn has_outside_front_end(&self) -> bool {
        StepFrontEnd::of(self.account.forge).is_some()
    }

    /// Whether Kinhin Relay sends its jobs.
    pub(crate) fn is_relay(&self) -> bool {
        self.account.forge == ForgeId::KinhinRelay
    }

    /// Its name.
    pub(crate) fn name(&self) -> &str {
        self.account.name.as_str()
    }
}

/// What someone who reads the config would not expect. Without Tart `image` is not served, which is no reason to refuse a
/// config: it only names a macOS VM.
fn notes(config: &Config, pools: &Pools, shares: &Shares, arch: HostArch) -> Vec<String> {
    let image = &config.image.name;
    let has_tart = pools.on(RuntimeId::Tart).next().is_some();
    let is_emulated = pools
        .iter()
        .any(|pool| pool.is_enabled && pool.platform.is_emulated(arch));
    let has_room = |runtime| shares.caps.get(&runtime).is_none_or(|cap| *cap > 0);
    let is_full = |runtime| pools.runtimes().any(|used| used == runtime) && !has_room(runtime);
    let notes = [
        is_emulated.then(|| LinuxPlatform::EMULATION_NOTICE.to_owned()),
        is_full(RuntimeId::Docker).then(|| {
            "this machine has no room for a runner: `reserve` and the size in `docker` leave none, or `max_slots` is 0"
                .to_owned()
        }),
        is_full(RuntimeId::AppleContainer).then(|| {
            "this machine has no room for an Apple container: `reserve`, `runtimes.budget` and the size in `container` \
             leave none"
                .to_owned()
        }),
        is_full(RuntimeId::Tart).then(|| {
            "this machine has no room for a Tart VM: `reserve`, `runtimes.budget` and the size in `vm` leave none"
                .to_owned()
        }),
        is_full(RuntimeId::HyperV).then(|| {
            "this machine has no room for a Hyper-V VM: `reserve`, `runtimes.budget` and the size in `hyperv` leave none"
                .to_owned()
        }),
        (image != DEFAULT_IMAGE && !has_tart)
            .then(|| format!("image: {image} is not used: it is for macOS VMs. Containers run docker.image")),
        (!config.vm.ephemeral).then(|| {
            "vm.ephemeral is false: a VM or container that is not `isolation: strict` serves one job after another, and \
             each job finds the files and processes that the last one left. Use it only for code you trust"
                .to_owned()
        }),
        (config.uses_host() && config.guest.runner_sandbox).then(|| {
            "runner_sandbox is on, but it is for containers: runners on this machine itself have none".to_owned()
        }),
    ];
    notes.into_iter().flatten().collect()
}

/// The images that `pools` start from.
fn followed(config: &Config, pools: &Pools) -> Vec<Followed> {
    let usual = config.image_updates.mode;
    let is_used = |runtime| pools.on(runtime).next().is_some();
    let docker = config.docker.as_ref().filter(|_| is_used(RuntimeId::Docker));
    let docker = docker.and_then(Candidate::docker).map(|image| (image, usual));
    let vms = config.tart_images().filter(|_| is_used(RuntimeId::Tart));
    let vms = vms.filter_map(|image| Some((Candidate::tart(image)?, image.update.unwrap_or(usual))));
    let containers = config.container.as_ref();
    let containers = containers.filter(|_| is_used(RuntimeId::AppleContainer));
    let containers = containers.map(|container| AppleBake::all(container, None));
    let containers = containers.into_iter().flatten();
    let containers = containers.filter_map(|bake| Some((Candidate::container(&bake)?, usual)));
    vms.chain(docker)
        .chain(containers)
        .filter(|(_, mode)| *mode != ImageUpdateMode::Off)
        .map(|(image, mode)| Followed { image, mode })
        .collect()
}

#[cfg(test)]
pub(crate) mod tests;
