//! What a config asks of this engine, as one value that never changes. `Capacity+Config.swift`,
//! `RuntimeCapacity+Config.swift` and the parts of `Router.swift` that containers and the machine itself need.

mod host;
pub(crate) mod labels;
mod network;
mod pools;
mod scale_sets;
mod unsupported;

use std::time::Duration;

use kinhin_config::{Account, Config, DEFAULT_IMAGE, Eta, Healing, ImageUpdates, Route, Tart};
use kinhin_core::host::{HostResources, OS};
use kinhin_domain::{
    BuildKind, HostArch, HostOs, IsolationMode, IsolationPolicy, JobOrigin, LinuxPlatform, RepoRoute, RuntimeId,
    StepFrontEnd, StepPairings, VmRecord,
};
use kinhin_images::Candidate;
use kinhin_plan::scale::Bounds;

use crate::isolation::{policy, runtime_of};

pub(crate) use host::HostPool;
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
    /// The containers.
    pub(crate) pools: Pools,
    /// How many of them there may be.
    pub(crate) shares: Shares,
    /// The runners on the machine itself, if a route sends jobs to them.
    pub(crate) host: Option<HostPool>,
    routes: Vec<Route>,
    pub(crate) boot_timeout: Duration,
    guests: Guests,
    /// How many runners each instance gets.
    pub(crate) runners: i64,
    pub(crate) bounds: Bounds,
    pub(crate) disk_reserve_gb: i64,
    /// Seconds between two looks at the queue.
    pub(crate) poll_interval: u32,
    pub(crate) auto_resume: bool,
    pub(crate) healing: Healing,
    pub(crate) eta: Eta,
    pub(crate) image_updates: ImageUpdates,
    /// The image to look for a newer base of, if any.
    pub(crate) followed: Option<Candidate>,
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
        let pools = unsupported::check(os, config)?;
        let accounts: Vec<_> = config
            .accounts
            .iter()
            .map(|account| AccountSettings::new(config, account))
            .collect();
        let shares = Shares::new(config, &pools, host);
        // Only an image in Docker is made and followed by this engine.
        let docker = config
            .docker
            .as_ref()
            .filter(|_| pools.on(RuntimeId::Docker).next().is_some());
        let routes = config.runtimes.as_ref().map(|runtimes| runtimes.routes.clone());
        let routes = routes.unwrap_or_default();
        Ok(Self {
            os,
            pairings: StepPairings::served(BuildKind::Release, |_| None),
            host: HostPool::new(config, &routes),
            routes,
            fleet_labels: config.fleet.labels.clone(),
            boot_timeout: Duration::from_secs(u64::try_from(config.guest.boot_timeout).unwrap_or(0)),
            guests: Guests {
                sandbox: config.guest.runner_sandbox,
                runner_user_sudo: config.guest.runner_user_sudo,
                // Without VMs nobody asks.
                softnet: config.guest.softnet && pools.on(RuntimeId::Tart).next().is_some(),
            },
            runners: runners(&accounts, config.fleet.runners_per_vm),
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
            eta: config.eta.clone(),
            followed: docker.and_then(|docker| Candidate::followed(docker, config.image_updates.mode)),
            image_updates: config.image_updates.clone(),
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

    /// The image in Docker, the one that this engine makes and follows. "" without Docker.
    pub(crate) fn docker_image(&self) -> &str {
        let mut docker = self.pools.on(RuntimeId::Docker);
        docker.next().map(|pool| pool.image.as_str()).unwrap_or_default()
    }

    /// Whether a VM for jobs that need `mode` reaches the internet only. A container has other means.
    pub(crate) fn has_softnet(&self, runtime: RuntimeId, mode: IsolationMode) -> bool {
        runtime == RuntimeId::Tart && (self.guests.softnet || mode == IsolationMode::Strict)
    }

    /// The pool that `record`'s container is from.
    pub(crate) fn pool_of(&self, record: &VmRecord) -> &Pool {
        self.pools.of(runtime_of(record), record.pool.as_deref())
    }

    /// What the runtime needs to know to build `record`'s instance and its runners.
    pub(crate) fn route_of(&self, record: &VmRecord) -> RepoRoute {
        self.route(policy(record), self.pool_of(record))
    }

    /// The same for a new instance from `pool`.
    pub(crate) fn route(&self, isolation: IsolationPolicy, pool: &Pool) -> RepoRoute {
        let sandbox = self.guests.sandbox && isolation.mode != IsolationMode::Strict;
        RepoRoute {
            runner_user_sudo: self.guests.runner_user_sudo && isolation.runner_user_sudo && !sandbox,
            runner_sandbox: sandbox,
            isolation,
            container_pool: pool.name.clone(),
            // The runtime takes the repository from the forge; Swift passes the scope of the GitHub account here.
            ..RepoRoute::new("", &pool.image, true, self.boot_timeout)
        }
    }

    /// Whether an instance that is not strict has what `runner_sandbox` and `runner_user_sudo` ask for now.
    pub(crate) fn meets_guest_settings(&self, record: &VmRecord) -> bool {
        // A runner that is alone and has no sandbox is the guest's own user, who has sudo whatever the setting says.
        let is_shared = record.runners.unwrap_or(self.runners) > 1;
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
            private_server: account.instance.as_deref().and_then(network::private_host),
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
        (has_tart && is_made(config)).then(|| {
            format!(
                "base_image, toolchains and tart: only say how image {image} is made, and this version makes no Tart \
                 images. Prepare it with the Swift engine: kinhin image prepare"
            )
        }),
        (image != DEFAULT_IMAGE && !has_tart)
            .then(|| format!("image: {image} is not used: it is for macOS VMs. Containers run docker.image")),
        (config.uses_host() && config.guest.runner_sandbox).then(|| {
            "runner_sandbox is on, but it is for containers: runners on this machine itself have none".to_owned()
        }),
    ];
    notes.into_iter().flatten().collect()
}

/// Whether the config says how the Tart image is made.
fn is_made(config: &Config) -> bool {
    let image = &config.image;
    image.base_image.is_some() || image.toolchains.is_some() || config.guest.tart != Tart::default()
}

/// How many runners each instance gets. A strict container has one, and one strict account is enough for that: the plan
/// counts with one figure.
fn runners(accounts: &[AccountSettings], configured: i64) -> i64 {
    let strictest = accounts.iter().map(|account| account.isolation).min();
    let policy = IsolationPolicy::new(strictest.unwrap_or(IsolationMode::Strict), false, JobOrigin::Unknown);
    policy.effective_runners_per_vm(configured.max(1))
}

#[cfg(test)]
pub(crate) mod tests;
