//! Which settings this engine cannot do yet.

use kinhin_config::{Account, Config, Container, Fleet, Storage, Tart, TartCache, ToolchainCache, Vm};
use kinhin_domain::{ForgeId, HostOs, IsolationMode, RuntimeId};

use super::pools::Pools;

/// The value of `max_project_images` when the config has none.
const MAX_PROJECT_IMAGES: i64 = 8;

/// A config that asks for what this engine does not do. Nothing of it is started.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
#[error(
    "the Rust engine only runs jobs in Docker, in Apple containers and Tart VMs on a Mac or, for GitHub, GitLab, Gitea, \
     Forgejo and Bitbucket accounts, on the machine itself, and this config asks for more: {}. Remove these settings or \
     use the Swift engine",
    .0.join(", ")
)]
pub struct Unsupported(pub Vec<String>);

/// The pools of a `config` this engine can serve in full on a machine with `os`.
pub(super) fn check(os: HostOs, config: &Config) -> Result<Pools, Unsupported> {
    let container = config.container.as_ref().filter(|container| {
        // Apple's runtime is for a Mac.
        os == HostOs::MacOs && container.enabled_pools().next().is_some()
    });
    let docker = config.docker.as_ref().filter(|docker| docker.enabled);
    // Without `runtimes:` there is one runtime, and Apple's comes first.
    let docker = docker.filter(|_| container.is_none() || config.runtimes.is_some());
    let mut found = forges(os, config);
    let has_scale_set = config.accounts.iter().any(|account| account.scale_set.is_some());
    found.extend(
        container
            .into_iter()
            .flat_map(|container| containers(config, container)),
    );
    let wants_tart = config.uses_tart();
    let served = Served {
        apple: container.is_some(),
        tart: wants_tart && os == HostOs::MacOs,
    };
    found.extend(in_use([
        (
            wants_tart && !served.tart,
            "Tart VMs (runtimes.tart.enabled), which only run on a Mac",
        ),
        // A set is for one runtime, and its jobs do not say which image they need.
        (
            has_scale_set && served.tart && !config.images.is_empty(),
            "scale_set with images",
        ),
    ]));
    found.extend(sections(config, served));
    found.extend(vms(config, served.tart));
    found.extend(limits(&config.fleet, served.tart));
    match Pools::new(config, docker, container, served.tart) {
        Some(pools) if found.is_empty() => Ok(pools),
        Some(_) => Err(Unsupported(found)),
        None => {
            found.insert(0, "a fleet without docker:".to_owned());
            Err(Unsupported(found))
        }
    }
}

/// Which runtimes take jobs, besides Docker.
#[derive(Clone, Copy)]
struct Served {
    apple: bool,
    tart: bool,
}

impl Served {
    const fn has(self, runtime: RuntimeId) -> bool {
        match runtime {
            // A route to the machine itself is always one. What it cannot do is told by its pool.
            RuntimeId::Docker | RuntimeId::Host => true,
            RuntimeId::AppleContainer => self.apple,
            RuntimeId::Tart => self.tart,
        }
    }

    /// What a route to a runtime that is not there is called.
    const fn missing_routes(self) -> &'static str {
        match (self.apple, self.tart) {
            (true, _) => "runtimes.routes to a VM",
            (false, true) => "runtimes.routes to an Apple container",
            (false, false) => "runtimes.routes to a VM or an Apple container",
        }
    }
}

/// The names of the settings that are in use.
fn in_use<const N: usize>(settings: [(bool, &str); N]) -> Vec<String> {
    let used = settings.into_iter().filter(|(is_used, _)| *is_used);
    used.map(|(_, name)| name.to_owned()).collect()
}

/// What the accounts ask for. A route to the machine itself can take the jobs of every account, by its pattern or by the
/// label of those runners.
fn forges(os: HostOs, config: &Config) -> Vec<String> {
    let (accounts, uses_host) = (&config.accounts, config.uses_host());
    let problem = |account: &Account| match account.forge {
        // Its runner's token is good for more jobs until the runner is removed, and a job on the machine itself can read
        // it. In a container it is revoked before the job.
        ForgeId::GitLab if config.required_isolation(account) == IsolationMode::Strict => uses_host
            .then(|| "forge: gitlab, with a route to runtime: host, without isolation: shared or none".to_owned()),
        // The archive of its runner for Windows cannot be checked.
        ForgeId::Bitbucket if uses_host && os == HostOs::Windows => {
            Some("forge: bitbucket, with a route to runtime: host on Windows".to_owned())
        }
        // Their accounts always have many repositories, so no config with both gets here.
        forge @ (ForgeId::Buildkite | ForgeId::AzureDevOps) if uses_host => {
            Some(format!("forge: {}, with a route to runtime: host", forge.as_str()))
        }
        _ => None,
    };
    let found = accounts
        .iter()
        .filter_map(|account| Some((&account.name, problem(account)?)));
    found
        .map(|(name, problem)| format!("account '{name}' ({problem})"))
        .collect()
}

/// What an Apple `container` can have that this engine does not give it.
fn containers(config: &Config, container: &Container) -> Vec<String> {
    let mut docker = container.enabled_pools().filter_map(|pool| pool.docker);
    let has_scale_set = config.accounts.iter().any(|account| account.scale_set.is_some());
    in_use([
        (
            docker.any(|docker| docker.cache || docker.build_cache),
            "container.docker with a cache (write docker: {cache: false})",
        ),
        (
            has_scale_set && !container.named_pools.is_empty(),
            "scale_set with container.pools",
        ),
    ])
}

fn sections(config: &Config, served: Served) -> Vec<String> {
    let runtimes = config.runtimes.as_ref();
    let has_disks = config.placement.sizes.values().any(|size| size.disk_gb.is_some());
    in_use([
        (config.container.is_some() && !served.apple, "container"),
        (
            runtimes.is_some_and(|runtimes| !served.has(runtimes.default)),
            "runtimes.default",
        ),
        (
            runtimes.is_some_and(|runtimes| runtimes.budget.keys().any(|name| !served.has(*name))),
            "runtimes.budget",
        ),
        (
            runtimes.is_some_and(|runtimes| runtimes.routes.iter().any(|route| !served.has(route.runtime))),
            served.missing_routes(),
        ),
        (
            !served.apple && !served.tart && runtimes.is_some_and(|runtimes| runtimes.borrow_idle),
            "runtimes.borrow_idle",
        ),
        (!config.vm.ephemeral, "vm.ephemeral: false"),
        (!config.images.is_empty() && !served.tart, "images"),
        // Images of single projects, and the cache that comes with them, are only for VMs. Docker's runners do follow the
        // `isolation` of a project, which is all that is left.
        (
            config
                .projects
                .iter()
                .any(|project| project.toolchains.is_some() || project.repo_file || project.share_cache),
            "projects with toolchains, repo_file or share_cache",
        ),
        (config.max_project_images != MAX_PROJECT_IMAGES, "max_project_images"),
        (config.toolchain_cache != ToolchainCache::default(), "toolchain_cache"),
        (config.tart_cache != TartCache::default() && !served.tart, "tart_cache"),
        (
            // Its queue is asked for the labels of the fleet and of the pools alone, so it would hide such a job.
            config.placement.enabled && config.accounts.iter().any(|account| account.forge == ForgeId::GitHub),
            "placement with a GitHub account",
        ),
        (
            // A clone has the disk of its image, which this engine does not look up.
            config.placement.enabled && has_disks && served.tart && !config.images.is_empty(),
            "placement.sizes with disk_gb, next to images",
        ),
    ])
}

/// What a config says about VMs. Without any, all of that is for the Swift engine.
fn vms(config: &Config, has_tart: bool) -> Vec<String> {
    let (image, guest) = (&config.image, &config.guest);
    let is_sized = Vm {
        ephemeral: true,
        ..config.vm.clone()
    } != Vm::default();
    let is_described = image.base_image.is_some()
        || image.labels.is_some()
        || image.toolchains.is_some()
        || image.update.is_some()
        || image.min_idle > 0;
    // `isolation: strict` turns it on by itself.
    let is_strict = config.fleet.isolation == Some(IsolationMode::Strict);
    let mut storage = config.storage.clone();
    if has_tart {
        storage.tart_home = None;
    }
    in_use([
        (is_sized && !has_tart, "the size in vm"),
        (is_described && !has_tart, "the settings of the Tart image"),
        (storage != Storage::default(), "storage"),
        (guest.tart_path.is_some() && !has_tart, "tart_path"),
        (guest.softnet && !is_strict && !has_tart, "tart_softnet"),
        (guest.tart != Tart::default() && !has_tart, "tart"),
    ])
}

fn limits(fleet: &Fleet, has_tart: bool) -> Vec<String> {
    let default = Fleet::default();
    in_use([
        (fleet.warm_pool > 0 && !has_tart, "warm_pool"),
        (
            fleet.warm_max_age_minutes != default.warm_max_age_minutes && !has_tart,
            "warm_max_age_minutes",
        ),
        (fleet.token_ttl != default.token_ttl, "token_ttl"),
    ])
}
