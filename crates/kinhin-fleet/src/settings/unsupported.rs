//! Which settings this engine cannot do yet.

use kinhin_config::{Account, Config, Docker, Fleet, Guest, Placement, Storage, TartCache, ToolchainCache, Vm};
use kinhin_domain::{ForgeId, HostOs, IsolationMode, RuntimeId};

/// The value of `max_project_images` when the config has none.
const MAX_PROJECT_IMAGES: i64 = 8;

/// A config that asks for what this engine does not do. Nothing of it is started.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
#[error(
    "the Rust engine only runs jobs in Docker or, for GitHub, GitLab, Gitea, Forgejo and Bitbucket accounts, on the \
     machine itself, and this config asks for more: {}. Remove these settings or use the Swift engine",
    .0.join(", ")
)]
pub struct Unsupported(pub Vec<String>);

/// The Docker pool of a `config` this engine can serve in full on a machine with `os`.
pub(super) fn check(os: HostOs, config: &Config) -> Result<&Docker, Unsupported> {
    let docker = config.docker.as_ref().filter(|docker| docker.enabled);
    let mut found = forges(os, config);
    found.extend(sections(config));
    found.extend(limits(&config.fleet, &config.guest));
    match docker {
        Some(docker) if found.is_empty() => Ok(docker),
        Some(_) => Err(Unsupported(found)),
        None => {
            found.insert(0, "a fleet without docker:".to_owned());
            Err(Unsupported(found))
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
        // The runner holds a key that is good for many steps, so a strict one runs outside the container of its step. On
        // the machine itself a job can read it. This engine cannot do the first yet, and must go on refusing the second.
        ForgeId::Bitbucket if config.required_isolation(account) == IsolationMode::Strict => {
            Some("forge: bitbucket without isolation: shared or none".to_owned())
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

fn sections(config: &Config) -> Vec<String> {
    let runtimes = config.runtimes.as_ref();
    let image = &config.image;
    let has_image_settings = image.base_image.is_some()
        || image.labels.is_some()
        || image.toolchains.is_some()
        || image.update.is_some()
        || image.min_idle > 0;
    let is_sized = Vm {
        ephemeral: true,
        ..config.vm.clone()
    } != Vm::default();
    in_use([
        (config.container.is_some(), "container"),
        (config.tart_enabled, "Tart VMs (runtimes.tart.enabled)"),
        (
            runtimes.is_some_and(|runtimes| runtimes.default != RuntimeId::Docker),
            "runtimes.default",
        ),
        (
            runtimes.is_some_and(|runtimes| runtimes.budget.keys().any(|name| *name != RuntimeId::Docker)),
            "runtimes.budget",
        ),
        (
            runtimes.is_some_and(|runtimes| {
                let mut routes = runtimes.routes.iter();
                routes.any(|route| !matches!(route.runtime, RuntimeId::Docker | RuntimeId::Host))
            }),
            "runtimes.routes to a VM or an Apple container",
        ),
        (
            runtimes.is_some_and(|runtimes| runtimes.borrow_idle),
            "runtimes.borrow_idle",
        ),
        (!config.vm.ephemeral, "vm.ephemeral: false"),
        (is_sized, "the size in vm"),
        (has_image_settings, "the settings of the Tart image"),
        (!config.images.is_empty(), "images"),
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
        (config.tart_cache != TartCache::default(), "tart_cache"),
        (config.placement != Placement::default(), "placement"),
        (config.storage != Storage::default(), "storage"),
    ])
}

fn limits(fleet: &Fleet, guest: &Guest) -> Vec<String> {
    let (default, default_guest) = (Fleet::default(), Guest::default());
    // `isolation: strict` turns it on by itself, for Tart VMs, which this engine has none of.
    let is_strict = fleet.isolation == Some(IsolationMode::Strict);
    in_use([
        (fleet.warm_pool > 0, "warm_pool"),
        (
            fleet.warm_max_age_minutes != default.warm_max_age_minutes,
            "warm_max_age_minutes",
        ),
        (fleet.token_ttl != default.token_ttl, "token_ttl"),
        (guest.tart_path.is_some(), "tart_path"),
        (guest.softnet && !is_strict, "tart_softnet"),
        (guest.tart != default_guest.tart, "tart"),
    ])
}
