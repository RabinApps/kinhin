//! The whole config, and how it is read.

use kinhin_domain::{ForgeId, HostFacts, HostOs, IsolationMode, LinuxPlatform, RuntimeId};

use crate::accounts::{self, Account};
use crate::alerts::{self, Alerts};
use crate::caches::{self, TartCache, ToolchainCache};
use crate::containers::{self, Container, Pool};
use crate::docker::{self, Docker};
use crate::error::ConfigError;
use crate::eta::{self, Eta};
use crate::facts::Facts;
use crate::findings::Findings;
use crate::fleet::{self, Fleet};
use crate::healing::{self, Healing};
use crate::hyperv::{self, HyperV};
use crate::image_updates::{self, ImageUpdates};
use crate::images::{self, DEFAULT_IMAGE, Image};
use crate::job_resources::{self, JobResourceLimits};
use crate::placement::{self, Placement};
use crate::projects::{self, Project};
use crate::runtimes::{self, Runtimes, Sections};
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
    /// `hyperv:`.
    pub hyperv: Option<HyperV>,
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
    /// `job_resources:`.
    pub job_resources: JobResourceLimits,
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
    let (loaded, findings) = examine(text, facts)?;
    findings.into_first().map_or(Ok(loaded), Err)
}

/// Checks whether a file with the text `old` may be replaced with one with the text `new`.
///
/// A file that loads may only become another one that loads. One that is refused already, as an unfinished setup is, may
/// also become one that still is, so that it can be put right one step at a time: what is wrong with it then has to have
/// been wrong before.
///
/// # Errors
/// [`ConfigError`] with the first thing that is wrong with `new` and was not with `old`. A text that is not YAML, or has
/// a value of the wrong kind, is always refused, as nobody could tell what else is wrong with it.
pub fn check_change(old: &str, new: &str, facts: &Facts) -> std::result::Result<(), ConfigError> {
    let (_, findings) = examine(new, facts)?;
    let known = examine(old, facts).map(|(_, findings)| findings).unwrap_or_default();
    findings.into_first_besides(&known).map_or(Ok(()), Err)
}

/// What there is to know from a file that may not load, such as that of an unfinished setup. What is wrong is as if it
/// were left out: an account, or a whole section. `None` when it cannot be read at all.
///
/// Only to look at. A fleet needs what [`load`] gives.
#[must_use]
pub fn outline(text: &str, facts: &Facts) -> Option<Config> {
    examine(text, facts).ok().map(|(loaded, _)| loaded.config)
}

/// Reads a config file and finds everything that is wrong with it, in the order Swift looks.
fn examine(text: &str, facts: &Facts) -> std::result::Result<(Loaded, Findings), ConfigError> {
    let document = yaml::parse(text)?;
    let document = document.ok_or_else(|| DecodeError::mismatch(&Path::Root, "Mapping"))?;
    let written = written::Config::decode(&document, &Path::Root)?;
    let mut findings = Findings::default();
    refuse_removed_keys(&written, &mut findings);
    let warnings = check_schema(&written, &document, &mut findings);
    let config = read(&written, facts, &mut findings);
    let mut notes = Vec::new();
    // Swift says so on Linux too, and with Tart switched off, where there are no macOS runners.
    if written.image.is_none() && config.tart_enabled && facts.host.os == HostOs::MacOs {
        notes.push(format!(
            "image: is not set, so macOS runners use the default image '{DEFAULT_IMAGE}'; set image: to name the image \
             you prepared"
        ));
    }
    notes.extend(config.sharing_notes());
    let loaded = Loaded {
        config,
        warnings,
        notes,
    };
    Ok((loaded, findings))
}

fn refuse_removed_keys(written: &written::Config, findings: &mut Findings) {
    if written.repo.is_some() {
        findings.add(format!(
            "repo: is gone — declare the forge as an accounts: entry: accounts: [{{name: github, forge: github, scope: \
             owner/name}}]. {CONFIG_MIGRATE}"
        ));
    }
    if written.gitea.is_some() || written.forgejo.is_some() {
        findings.add(format!(
            "gitea:/forgejo: are gone — declare each forge as an accounts: entry (accounts: [{{name: gitea, forge: \
             gitea, scope: ..., instance: ...}}]). {CONFIG_MIGRATE}"
        ));
    }
    if written.provision_script.is_some() {
        findings.add(format!(
            "provision_script is gone: each Tart guest OS has its own script now, tart: {{macos: {{provision_script: \
             ...}}, linux: {{provision_script: ...}}}}, and an images: entry can set its own provision_script. \
             {CONFIG_MIGRATE}"
        ));
    }
    if written.strict_runners_per_vm.is_some() {
        findings.add(
            "strict_runners_per_vm is gone: runners_per_vm now applies in every isolation mode. Remove it and set \
             runners_per_vm: N"
                .to_owned(),
        );
    }
}

/// Refuses unknown keys. In a file for a newer kinhin they are fine, and give the warnings that are returned.
fn check_schema(written: &written::Config, document: &Node, findings: &mut Findings) -> Vec<String> {
    let version = written.version.unwrap_or(1);
    if version < 1 {
        findings.add(format!(
            "version must be a positive integer (the current schema is {SCHEMA_VERSION})"
        ));
    }
    let unknown = schema::unknown_keys(document);
    if version > SCHEMA_VERSION {
        let warning = |key: &String| {
            format!("{key} (config version {version} is newer than this kinhin's {SCHEMA_VERSION}; ignoring)")
        };
        return unknown.iter().map(warning).collect();
    }
    let all = unknown.join("; ");
    for key in unknown {
        let text = format!(
            "{all}. Unknown keys are rejected so a typo cannot silently fall back to a default; remove the key, or \
             prefix a top-level note with 'x-'"
        );
        findings.add_marked(key, ConfigError::Invalid(text));
    }
    Vec::new()
}

/// Reads the sections in the order Swift does, so that of several errors the same one comes first. A section that is
/// wrong counts as left out for the checks after it.
fn read(written: &written::Config, facts: &Facts, findings: &mut Findings) -> Config {
    let host = &facts.host;
    let native = LinuxPlatform::native(host.arch);
    let accounts = accounts::read(written.accounts.as_deref().unwrap_or_default(), findings);
    let fleet_keys = (
        (&written.labels, &written.min_runners, &written.max_runners),
        (
            &written.warm_pool,
            &written.warm_max_age_minutes,
            &written.runners_per_vm,
        ),
        (&written.isolation, &written.poll_interval, &written.token_ttl),
    );
    let fleet = findings.keep(&fleet_keys, fleet::read(written));
    let vm = findings.keep(&written.vm, vm::read(written.vm.as_ref()));
    let platform = images::platform(written.base_image.as_deref());
    let toolchains = toolchains::read_target(written.toolchains.as_ref(), "toolchains", platform);
    let toolchains = findings.keep(&(&written.toolchains, &written.base_image), toolchains);
    let image_keys = (
        (&written.image, &written.base_image, &written.toolchains),
        (&written.image_labels, &written.image_min_idle, &written.images),
        &fleet_keys,
    );
    let images = images::read(written, toolchains, &fleet, facts.naming);
    let (image, images) = findings.keep(&image_keys, images);
    let guest = vm::read_guest(written, &vm, fleet.isolation == Some(IsolationMode::Strict));
    let guest_keys = (
        (&written.tart, &written.vm, &written.disk_gb),
        (&written.vm_boot_timeout, &written.image_bake_timeout),
    );
    let guest = findings.keep(&guest_keys, guest);
    findings.keep(&image_keys, images::check_default(&image, &images, &fleet));
    let toolchain_cache = caches::read_toolchain_cache(written.toolchain_cache.as_ref());
    let toolchain_cache = findings.keep(&written.toolchain_cache, toolchain_cache);
    let tart_cache = caches::read_tart_cache(written.tart_cache.as_ref());
    let tart_cache = findings.keep(&written.tart_cache, tart_cache);
    let max_project_images = at_least(written.max_project_images, 1, "max_project_images", "");
    let max_project_images = findings.keep(&written.max_project_images, max_project_images);
    let projects = projects::read(written.projects.as_deref().unwrap_or_default());
    let projects = findings.keep(&written.projects, projects);
    let container = written.container.as_ref();
    let container = container.map(|written| containers::read(written, native)).transpose();
    let container = findings.keep(&written.container, container);
    let docker = written.docker.as_ref();
    let docker = docker.map(|written| docker::read(written, native)).transpose();
    let docker = findings.keep(&written.docker, docker);
    let hyperv = written.hyperv.as_ref().map(hyperv::read).transpose();
    let hyperv = findings.keep(&written.hyperv, hyperv);
    let sections = Sections {
        container: container.as_ref(),
        docker: docker.as_ref(),
        hyperv: hyperv.as_ref(),
    };
    let runtimes = read_runtimes(written, sections, host, findings);
    let has_tart = RuntimeId::Tart.is_available(host);
    let job_resources = job_resources::read(written.job_resources.as_ref());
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
        hyperv,
        tart_enabled: runtimes.as_ref().map_or(has_tart, |runtimes| runtimes.tart_enabled),
        runtimes,
        reserve: findings.keep(&written.reserve, vm::read_reserve(written.reserve.as_ref())),
        healing: findings.keep(
            &written.healing,
            healing::read(written.healing.as_ref(), host.os.noun()),
        ),
        telemetry: findings.keep(&written.telemetry, telemetry::read(written.telemetry.as_ref(), facts)),
        alerts: findings.keep(&written.alerts, alerts::read(written.alerts.as_ref())),
        image_updates: findings.keep(
            &written.image_updates,
            image_updates::read(written.image_updates.as_ref()),
        ),
        tasks: findings.keep(
            &written.tasks,
            tasks::read(written.tasks.as_deref().unwrap_or_default(), facts),
        ),
        placement: findings.keep(&written.placement, placement::read(written.placement.as_ref())),
        job_resources: findings.keep(&written.job_resources, job_resources),
        eta: findings.keep(&written.eta, eta::read(written.eta.as_ref())),
        storage: findings.keep(
            &(
                (&written.tart_home, &written.container_app_root),
                (&written.registry_cache_path, &written.toolchain_cache_path),
            ),
            storage::read(written),
        ),
    };
    check(&config, host.os, findings);
    config
}

/// The rules about several sections.
fn check(config: &Config, os: HostOs, findings: &mut Findings) {
    config.check_host_scopes(os, findings);
    config.check_ephemeral(findings);
    findings.keep(&(), config.check_shared_vms());
    min_idle::check(config, findings);
    job_resources::check(config, findings);
}

/// `runtimes:`, as far as this host can have them. It can only name what `sections` have.
fn read_runtimes(
    written: &written::Config,
    sections: Sections<'_>,
    host: &HostFacts,
    findings: &mut Findings,
) -> Option<Runtimes> {
    let runtimes = written.runtimes.as_ref();
    let runtimes = runtimes.map(|written| runtimes::read(written, sections, host));
    let enabled = (
        sections.container.map(|container| container.enabled_pools().count()),
        sections.docker.map(|docker| docker.enabled),
        sections.hyperv.map(|hyperv| hyperv.enabled),
    );
    let runtimes = findings.keep(&(&written.runtimes, enabled), runtimes.transpose());
    runtimes::for_host(runtimes, sections, host, findings)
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

    /// The images of the VMs: the default one, then those of `images:`.
    pub fn tart_images(&self) -> impl Iterator<Item = &Image> {
        [&self.image].into_iter().chain(&self.images)
    }

    /// The Apple container pools that take jobs.
    pub(crate) fn enabled_pools(&self) -> impl Iterator<Item = &Pool> {
        self.container.iter().flat_map(Container::enabled_pools)
    }

    /// Whether jobs run in Tart VMs. Without `runtimes:` only when there is nothing else.
    #[must_use]
    pub fn uses_tart(&self) -> bool {
        let has_others = self.enabled_pools().next().is_some() || self.enabled_docker().is_some();
        self.tart_enabled && (self.runtimes.is_some() || !has_others)
    }

    /// `docker:`, when it takes jobs.
    pub(crate) fn enabled_docker(&self) -> Option<&Docker> {
        self.docker.as_ref().filter(|docker| docker.enabled)
    }

    /// `hyperv:`, when it takes jobs.
    #[must_use]
    pub fn enabled_hyperv(&self) -> Option<&HyperV> {
        self.hyperv.as_ref().filter(|hyperv| hyperv.enabled)
    }

    /// The runner on the host registers for all of its account's scope, whatever the routes say, so with one each
    /// account has to be a single repository. The engine also refuses a GitLab path that turns out to be a group.
    fn check_host_scopes(&self, os: HostOs, findings: &mut Findings) {
        let accounts = self.accounts.iter().filter(|_| self.uses_host());
        for Account { name, scope, .. } in accounts.filter(|account| !account.is_single_repository()) {
            findings.add(format!(
                "account '{name}' (scope '{scope}') would expose host mode to everything in that scope: the host \
                 runner registers at the account's scope, so any workflow there could run unisolated on {}. With a \
                 runtime 'host' route, give every account a single-repository scope (owner/name)",
                os.machine()
            ));
        }
    }

    /// A GitLab runner takes one job and is gone, so a VM that is kept would stay empty.
    fn check_ephemeral(&self, findings: &mut Findings) {
        let accounts = self.accounts.iter().filter(|_| !self.vm.ephemeral);
        for Account { name, .. } in accounts.filter(|account| account.forge == ForgeId::GitLab) {
            findings.add(format!(
                "account '{name}': GitLab runners take one job and delete themselves, so vm.ephemeral must be true (a \
                 persistent VM would sit idle after its first job)"
            ));
        }
    }
}
