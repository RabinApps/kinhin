//! Which settings this engine cannot do yet.

use kinhin_config::{
    Account, Config, Docker, Fleet, Guest, ImageUpdates, Placement, Storage, TartCache, Telemetry, ToolchainCache, Vm,
};
use kinhin_domain::{ForgeId, IsolationMode, RuntimeId};

/// The value of `max_project_images` when the config has none.
const MAX_PROJECT_IMAGES: i64 = 8;

/// A config that asks for what this engine does not do. Nothing of it is started.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
#[error(
    "the Rust engine only runs jobs in Docker or on the machine itself, for GitHub, GitLab, Gitea, \
     Forgejo and Buildkite accounts, and this config asks for more: {}. Remove these settings or use the Swift engine",
    .0.join(", ")
)]
pub struct Unsupported(pub Vec<String>);

/// The Docker pool of a `config` this engine can serve in full.
pub(super) fn check(config: &Config) -> Result<&Docker, Unsupported> {
    let docker = config.docker.as_ref().filter(|docker| docker.enabled);
    let mut found = forges(config);
    found.extend(sections(config));
    found.extend(limits(&config.fleet, &config.guest));
    found.extend(docker.into_iter().flat_map(images));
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
fn forges(config: &Config) -> Vec<String> {
    let (accounts, uses_host) = (&config.accounts, config.uses_host());
    let problem = |account: &Account| match account.forge {
        ForgeId::GitHub if account.scale_set.is_some() => Some("scale_set".to_owned()),
        ForgeId::GitHub | ForgeId::GitLab if uses_host => Some(format!(
            "forge: {}, with a route to runtime: host",
            account.forge.as_str()
        )),
        // A strict agent gets a token for one job, which this engine cannot reserve yet. With the token of the cluster its
        // job could start more agents.
        ForgeId::Buildkite if config.required_isolation(account) == IsolationMode::Strict => {
            Some("forge: buildkite without isolation: shared or none".to_owned())
        }
        ForgeId::GitHub | ForgeId::GitLab | ForgeId::Gitea | ForgeId::Forgejo | ForgeId::Buildkite => None,
        other => Some(format!("forge: {}", other.as_str())),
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
        (!config.projects.is_empty(), "projects"),
        (config.max_project_images != MAX_PROJECT_IMAGES, "max_project_images"),
        (config.toolchain_cache != ToolchainCache::default(), "toolchain_cache"),
        (config.tart_cache != TartCache::default(), "tart_cache"),
        (config.telemetry != Telemetry::default(), "telemetry"),
        (config.image_updates != ImageUpdates::default(), "image_updates"),
        (!config.tasks.is_empty(), "tasks"),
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
        (guest.image_bake_timeout.is_some(), "image_bake_timeout"),
        (guest.tart != default_guest.tart, "tart"),
    ])
}

/// How the image is made is not up to the engine, but a runner has labels for the toolchains in it.
fn images(docker: &Docker) -> Vec<String> {
    in_use([
        (docker.disk_gb.is_some(), "docker.disk_gb"),
        (docker.toolchains.is_some(), "docker.toolchains"),
        (docker.base_image.is_some(), "docker.base_image"),
        (docker.provision_script.is_some(), "docker.provision_script"),
    ])
}
