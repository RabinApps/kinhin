//! The whole config, and how it is read.

use kinhin_domain::{ForgeId, HostOs, IsolationMode, LinuxPlatform, RuntimeId};

use crate::accounts::{self, Account};
use crate::alerts::{self, Alerts};
use crate::caches::{self, TartCache, ToolchainCache};
use crate::containers::{self, Container, Pool};
use crate::docker::{self, Docker};
use crate::error::{ConfigError, Result};
use crate::eta::{self, Eta};
use crate::facts::Facts;
use crate::fleet::{self, Fleet};
use crate::healing::{self, Healing};
use crate::image_updates::{self, ImageUpdates};
use crate::images::{self, DEFAULT_IMAGE, Image};
use crate::placement::{self, Placement};
use crate::projects::{self, Project};
use crate::runtimes::{self, Runtimes};
use crate::storage::{self, Storage};
use crate::tasks::{self, Task};
use crate::telemetry::{self, Telemetry};
use crate::value::at_least;
use crate::vm::{self, Guest, Reserve, Vm};
use crate::yaml::{self, Decode, DecodeError, Node, Path};
use crate::{CONFIG_MIGRATE, min_idle, schema, toolchains, written};

/// The newest `version:` whose keys are all known here.
const SCHEMA_VERSION: i64 = 1;

/// A config that is good on the host it was loaded for. What the file leaves out has its default.
#[derive(Clone, Debug, PartialEq)]
pub struct Config {
    /// `accounts:`. Without any, the file is a template that is not filled in.
    pub accounts: Vec<Account>,
    /// The labels, how many runners there are, and how the daemon looks after them.
    pub fleet: Fleet,
    /// `vm:`.
    pub vm: Vm,
    /// How a VM starts and what its users may do.
    pub guest: Guest,
    /// The default Tart image.
    pub image: Image,
    /// `images:`: the other Tart images.
    pub images: Vec<Image>,
    /// `toolchain_cache:`.
    pub toolchain_cache: ToolchainCache,
    /// `tart_cache:`.
    pub tart_cache: TartCache,
    /// `max_project_images`: how many images of single projects are kept.
    pub max_project_images: i64,
    /// `projects:`.
    pub projects: Vec<Project>,
    /// `container:`.
    pub container: Option<Container>,
    /// `docker:`.
    pub docker: Option<Docker>,
    /// `runtimes:`. Without it, all jobs go to one runtime.
    pub runtimes: Option<Runtimes>,
    /// Whether Tart VMs take jobs: as `runtimes.tart.enabled` says, or else as the host can.
    pub tart_enabled: bool,
    /// `reserve:`.
    pub reserve: Reserve,
    /// `healing:`.
    pub healing: Healing,
    /// `telemetry:`.
    pub telemetry: Telemetry,
    /// `alerts:`.
    pub alerts: Alerts,
    /// `image_updates:`.
    pub image_updates: ImageUpdates,
    /// `tasks:`.
    pub tasks: Vec<Task>,
    /// `placement:`.
    pub placement: Placement,
    /// `eta:`.
    pub eta: Eta,
    /// Where the large folders are.
    pub storage: Storage,
}

/// A config that loaded, and what there is to say about it.
#[derive(Clone, Debug, PartialEq)]
pub struct Loaded {
    /// The config.
    pub config: Config,
    /// For the log: the keys that were ignored because the file is for a newer kinhin.
    pub warnings: Vec<String>,
    /// For someone who checks the file: what it does that they may not have meant.
    pub notes: Vec<String>,
}

/// Reads the text of a config file and checks all of it.
///
/// # Errors
/// [`ConfigError`] with the first thing that is wrong.
pub fn load(text: &str, facts: &Facts) -> std::result::Result<Loaded, ConfigError> {
    let document = yaml::parse(text)?;
    let document = document.ok_or_else(|| DecodeError::mismatch(&Path::Root, "Mapping"))?;
    let written = written::Config::decode(&document, &Path::Root)?;
    refuse_removed_keys(&written)?;
    let warnings = check_schema(&written, &document)?;
    let config = read(&written, facts)?;
    let mut notes = Vec::new();
    // Swift says so on Linux too, where there are no macOS runners.
    if written.image.is_none() && facts.host.os == HostOs::MacOs {
        notes.push(format!(
            "image: is not set, so macOS runners use the default image '{DEFAULT_IMAGE}'; set image: to name the image \
             you prepared"
        ));
    }
    notes.extend(config.sharing_notes());
    Ok(Loaded {
        config,
        warnings,
        notes,
    })
}

fn refuse_removed_keys(written: &written::Config) -> Result<()> {
    if written.repo.is_some() {
        invalid!(
            "repo: is gone — declare the forge as an accounts: entry: accounts: [{{name: github, forge: github, scope: \
             owner/name}}]. {CONFIG_MIGRATE}"
        );
    }
    if written.gitea.is_some() || written.forgejo.is_some() {
        invalid!(
            "gitea:/forgejo: are gone — declare each forge as an accounts: entry (accounts: [{{name: gitea, forge: \
             gitea, scope: ..., instance: ...}}]). {CONFIG_MIGRATE}"
        );
    }
    if written.provision_script.is_some() {
        invalid!(
            "provision_script is gone: each Tart guest OS has its own script now, tart: {{macos: {{provision_script: \
             ...}}, linux: {{provision_script: ...}}}}, and an images: entry can set its own provision_script. \
             {CONFIG_MIGRATE}"
        );
    }
    if written.strict_runners_per_vm.is_some() {
        invalid!(
            "strict_runners_per_vm is gone: runners_per_vm now applies in every isolation mode. Remove it and set \
             runners_per_vm: N"
        );
    }
    Ok(())
}

/// Refuses unknown keys. In a file for a newer kinhin they are fine, and give the warnings that are returned.
fn check_schema(written: &written::Config, document: &Node) -> Result<Vec<String>> {
    let version = written.version.unwrap_or(1);
    if version < 1 {
        invalid!("version must be a positive integer (the current schema is {SCHEMA_VERSION})");
    }
    let unknown = schema::unknown_keys(document);
    if version > SCHEMA_VERSION {
        let warning = |key: &String| {
            format!("{key} (config version {version} is newer than this kinhin's {SCHEMA_VERSION}; ignoring)")
        };
        return Ok(unknown.iter().map(warning).collect());
    }
    if !unknown.is_empty() {
        invalid!(
            "{}. Unknown keys are rejected so a typo cannot silently fall back to a default; remove the key, or prefix \
             a top-level note with 'x-'",
            unknown.join("; ")
        );
    }
    Ok(unknown)
}

/// Reads the sections in the order Swift does, so that of several errors the same one is reported.
fn read(written: &written::Config, facts: &Facts) -> Result<Config> {
    let native = LinuxPlatform::native(facts.host.arch);
    let accounts = accounts::read(written.accounts.as_deref().unwrap_or_default())?;
    let fleet = fleet::read(written)?;
    let vm = vm::read(written.vm.as_ref())?;
    let platform = images::platform(written.base_image.as_deref());
    let toolchains = toolchains::read_target(written.toolchains.as_ref(), "toolchains", platform)?;
    let (image, images) = images::read(written, toolchains, &fleet, facts.naming)?;
    let guest = vm::read_guest(written, &vm, fleet.isolation == Some(IsolationMode::Strict))?;
    images::check_default(&image, &images, &fleet)?;
    let toolchain_cache = caches::read_toolchain_cache(written.toolchain_cache.as_ref())?;
    let tart_cache = caches::read_tart_cache(written.tart_cache.as_ref())?;
    let max_project_images = at_least(written.max_project_images, 1, "max_project_images", "")?;
    let projects = projects::read(written.projects.as_deref().unwrap_or_default())?;
    let container = written
        .container
        .as_ref()
        .map(|written| containers::read(written, native))
        .transpose()?;
    let docker = written
        .docker
        .as_ref()
        .map(|written| docker::read(written, native))
        .transpose()?;
    let runtimes = written.runtimes.as_ref();
    let runtimes = runtimes.map(|written| runtimes::read(written, container.as_ref(), docker.as_ref(), &facts.host));
    let runtimes = runtimes::for_host(runtimes.transpose()?, container.as_ref(), docker.as_ref(), &facts.host)?;
    let has_tart = RuntimeId::Tart.is_available(&facts.host);
    let config = Config {
        accounts,
        fleet,
        vm,
        guest,
        image,
        images,
        toolchain_cache,
        tart_cache,
        max_project_images: max_project_images.unwrap_or(8),
        projects,
        container,
        docker,
        tart_enabled: runtimes.as_ref().map_or(has_tart, |runtimes| runtimes.tart_enabled),
        runtimes,
        reserve: vm::read_reserve(written.reserve.as_ref())?,
        healing: healing::read(written.healing.as_ref(), facts.host.os.noun())?,
        telemetry: telemetry::read(written.telemetry.as_ref(), facts)?,
        alerts: alerts::read(written.alerts.as_ref())?,
        image_updates: image_updates::read(written.image_updates.as_ref())?,
        tasks: tasks::read(written.tasks.as_deref().unwrap_or_default(), facts)?,
        placement: placement::read(written.placement.as_ref())?,
        eta: eta::read(written.eta.as_ref())?,
        storage: storage::read(written)?,
    };
    config.check_host_scopes()?;
    config.check_ephemeral()?;
    config.check_shared_vms()?;
    min_idle::check(&config)?;
    Ok(config)
}

impl Config {
    /// Whether a route sends jobs to the host itself.
    #[must_use]
    pub fn uses_host(&self) -> bool {
        let mut routes = self.runtimes.iter().flat_map(|runtimes| &runtimes.routes);
        routes.any(|route| route.runtime == RuntimeId::Host)
    }

    /// The images that jobs ask for by label: `images:`, and the default one when it has labels of its own or is a
    /// Linux image, whose runners must not have the fleet's `macos`. Its `min_idle` is 0 here, as the scaler keeps that
    /// apart.
    #[must_use]
    pub fn labelled_images(&self) -> Vec<Image> {
        let default = &self.image;
        let is_labelled = default.labels.is_some() || !default.derived_labels().is_empty();
        let default = (is_labelled || default.is_linux()).then(|| Image {
            min_idle: 0,
            ..default.clone()
        });
        self.images.iter().cloned().chain(default).collect()
    }

    /// The default image and the others.
    pub(crate) fn tart_images(&self) -> impl Iterator<Item = &Image> {
        [&self.image].into_iter().chain(&self.images)
    }

    /// The Apple container pools that take jobs.
    pub(crate) fn enabled_pools(&self) -> impl Iterator<Item = &Pool> {
        self.container.iter().flat_map(Container::enabled_pools)
    }

    /// `docker:`, when it takes jobs.
    pub(crate) fn enabled_docker(&self) -> Option<&Docker> {
        self.docker.as_ref().filter(|docker| docker.enabled)
    }

    /// The runner on the host registers for all of its account's scope, whatever the routes say, so with one each
    /// account has to be a single repository. The engine also refuses a GitLab path that turns out to be a group.
    fn check_host_scopes(&self) -> Result<()> {
        let mut accounts = self.accounts.iter().filter(|_| self.uses_host());
        if let Some(Account { name, scope, .. }) = accounts.find(|account| !account.is_single_repository()) {
            invalid!(
                "account '{name}' (scope '{scope}') would expose host mode to everything in that scope: the host \
                 runner registers at the account's scope, so any workflow there could run unisolated on your Mac. With \
                 a runtime 'host' route, give every account a single-repository scope (owner/name)"
            );
        }
        Ok(())
    }

    /// A GitLab runner takes one job and is gone, so a VM that is kept would stay empty.
    fn check_ephemeral(&self) -> Result<()> {
        let mut accounts = self.accounts.iter().filter(|_| !self.vm.ephemeral);
        if let Some(account) = accounts.find(|account| account.forge == ForgeId::GitLab) {
            invalid!(
                "account '{}': GitLab runners take one job and delete themselves, so vm.ephemeral must be true (a \
                 persistent VM would sit idle after its first job)",
                account.name
            );
        }
        Ok(())
    }
}
