//! What a config asks of this engine, as one value that never changes. `Capacity+Config.swift`,
//! `RuntimeCapacity+Config.swift` and the parts of `Router.swift` that a Docker pool and the machine itself need.

mod host;
pub(crate) mod labels;
mod network;
mod scale_sets;
mod unsupported;

use std::time::Duration;

use kinhin_config::{Account, Config, DEFAULT_IMAGE, Eta, Healing, ImageUpdates, Route};
use kinhin_core::host::{HostResources, OS};
use kinhin_domain::{HostOs, IsolationMode, IsolationPolicy, JobOrigin, LinuxPlatform, RepoRoute, VmRecord};
use kinhin_images::Candidate;
use kinhin_plan::scale::{Bounds, Budget};

pub(crate) use host::HostPool;
pub use unsupported::Unsupported;

/// The disk one container is planned with when `disk_gb` does not say, in GB. It limits nothing in the container.
const DISK_PER_CONTAINER_GB: i64 = 8;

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

/// Everything the engine takes from the config and the machine: one Docker pool that serves the
/// accounts, and the machine itself for the jobs that a route sends there.
#[derive(Clone, Debug, PartialEq)]
pub struct Settings {
    /// The system of this machine.
    pub(crate) os: HostOs,
    pub(crate) accounts: Vec<AccountSettings>,
    /// `labels:` of the config. GitHub jobs that ask for all of them are the fleet's.
    pub(crate) fleet_labels: Vec<String>,
    /// The labels the runners in Docker register with.
    labels: Vec<String>,
    /// The runners on the machine itself, if a route sends jobs to them.
    pub(crate) host: Option<HostPool>,
    routes: Vec<Route>,
    pub(crate) image: String,
    pub(crate) boot_timeout: Duration,
    sandbox: bool,
    runner_user_sudo: bool,
    /// How many runners each instance gets.
    pub(crate) runners: i64,
    /// The size of one instance.
    pub(crate) shape: Budget,
    pub(crate) bounds: Bounds,
    /// How many instances Docker has room for, whatever `max_runners` says.
    pub(crate) docker_cap: i64,
    pub(crate) min_idle: i64,
    pub(crate) disk_per_instance_gb: i64,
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
        let docker = unsupported::check(os, config)?;
        let accounts: Vec<_> = config
            .accounts
            .iter()
            .map(|account| AccountSettings::new(config, account))
            .collect();
        let shape = Budget::new(docker.cpus, docker.memory_gb);
        let usable = Budget::new(
            (i64::from(host.logical_cores) - config.reserve.cpu).max(0),
            (i64::from(host.memory_gb) - config.reserve.memory_gb).max(0),
        );
        let docker_cap = usable.count(shape).min(docker.max_slots);
        let disk_per_instance_gb = config.guest.disk_gb.map_or(DISK_PER_CONTAINER_GB, |size| size.max(0));
        let routes = config.runtimes.as_ref().map(|runtimes| runtimes.routes.clone());
        let routes = routes.unwrap_or_default();
        Ok(Self {
            os,
            host: HostPool::new(config, &routes),
            routes,
            fleet_labels: config.fleet.labels.clone(),
            labels: labels::of_docker(&config.fleet.labels, docker),
            image: docker.image.clone(),
            boot_timeout: Duration::from_secs(u64::try_from(config.guest.boot_timeout).unwrap_or(0)),
            sandbox: config.guest.runner_sandbox,
            runner_user_sudo: config.guest.runner_user_sudo,
            runners: runners(&accounts, config.fleet.runners_per_vm),
            shape,
            bounds: Bounds {
                min_runners: config.fleet.min_runners,
                max_runners: config.fleet.max_runners,
                // Not the free disk, as Swift does: a fleet that starts on a full disk would stay without runners after
                // someone made room. Each spawn looks at it instead, and says so when it is short.
                capacity: docker_cap.min(config.fleet.max_runners),
            },
            docker_cap,
            min_idle: docker.min_idle,
            disk_per_instance_gb,
            disk_reserve_gb: config.reserve.disk_gb,
            poll_interval: u32::try_from(config.fleet.poll_interval).unwrap_or(u32::MAX),
            auto_resume: config.fleet.auto_resume,
            healing: config.healing.clone(),
            eta: config.eta.clone(),
            followed: Candidate::followed(docker, config.image_updates.mode),
            image_updates: config.image_updates.clone(),
            notes: notes(config, docker.platform.is_emulated(host.arch), docker_cap),
            accounts,
        })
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

    /// What the runtime needs to know to build `record`'s instance and its runners.
    pub(crate) fn route(&self, isolation: IsolationPolicy) -> RepoRoute {
        let sandbox = self.sandbox && isolation.mode != IsolationMode::Strict;
        RepoRoute {
            runner_user_sudo: self.runner_user_sudo && isolation.runner_user_sudo && !sandbox,
            runner_sandbox: sandbox,
            isolation,
            // The runtime takes the repository from the forge; Swift passes the scope of the GitHub account here.
            ..RepoRoute::new("", &self.image, true, self.boot_timeout)
        }
    }

    /// Whether an instance that is not strict has what `runner_sandbox` and `runner_user_sudo` ask for now.
    pub(crate) fn meets_guest_settings(&self, record: &VmRecord) -> bool {
        // A runner that is alone and has no sandbox is the guest's own user, who has sudo whatever the setting says.
        let is_shared = record.runners.unwrap_or(self.runners) > 1;
        let sudo_fits = !is_shared || self.runner_user_sudo || record.runner_sudo == Some(false);
        (!self.sandbox || record.sandbox == Some(true)) && sudo_fits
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

    /// Its name.
    pub(crate) fn name(&self) -> &str {
        self.account.name.as_str()
    }
}

/// What someone who reads the config would not expect. `image` is not served, which is no reason to refuse a config: it
/// only names a macOS VM.
fn notes(config: &Config, is_emulated: bool, docker_cap: i64) -> Vec<String> {
    let image = &config.image.name;
    let notes = [
        is_emulated.then(|| LinuxPlatform::EMULATION_NOTICE.to_owned()),
        (docker_cap < 1).then(|| {
            "this machine has no room for a runner: `reserve` and the size in `docker` leave none, or `max_slots` is 0"
                .to_owned()
        }),
        (image != DEFAULT_IMAGE)
            .then(|| format!("image: {image} is not used: it is for macOS VMs. Containers run docker.image")),
        (config.uses_host() && config.guest.runner_sandbox).then(|| {
            "runner_sandbox is on, but it is for containers: runners on this machine itself have none".to_owned()
        }),
    ];
    notes.into_iter().flatten().collect()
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
