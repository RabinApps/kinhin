//! `container:`: Linux runners in Apple containers, as one pool or as several.

use std::collections::BTreeMap;

use kinhin_domain::{LinuxPlatform, ToolchainsConfig};

use crate::catalog::ToolchainPlatform;
use crate::error::Result;
use crate::images::has_blank;
use crate::text::{is_word, label_set};
use crate::value::{at_least, script};
use crate::{oci, run_flags, toolchains, written};

/// `container:`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Container {
    /// The keys of the section itself, which are also what a pool has where it does not say. Its image is that of the
    /// default pool when only the pools name one.
    pub section: Pool,
    /// `container.pools`, by name. Without any, the section is the one pool: see [`Container::pools`].
    pub named_pools: Vec<Pool>,
    /// `container.registry_cache_ttl_hours`: how long the Docker Hub cache keeps a layer. 0 is for ever.
    pub registry_cache_ttl_hours: i64,
}

/// Runners that are all started alike.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Pool {
    /// Its name in `container.pools`, or `None` for the section itself.
    pub name: Option<String>,
    /// `image`: what each container runs.
    pub image: String,
    /// `base_image`: what `image` is made from, or `None` for the default one.
    pub base_image: Option<String>,
    /// `cpus`: the CPUs of each container.
    pub cpus: i64,
    /// `memory_gb`: the memory of each container in GB.
    pub memory_gb: i64,
    /// `disk_gb`: the disk a container is expected to need, or `None` for the usual. It limits nothing.
    pub disk_gb: Option<i64>,
    /// `labels` as written. See [`Pool::advertised_labels`].
    pub labels: Option<Vec<String>>,
    /// `fleet_labels`: its runners also have the labels of the fleet, except `macos`.
    pub fleet_labels: bool,
    /// `min_idle`: idle runners to keep.
    pub min_idle: i64,
    /// `max`: the most runners at once, or `None` when only the fleet has a limit.
    pub max: Option<i64>,
    /// `docker`: each container has a Docker of its own.
    pub docker: Option<InnerDocker>,
    /// `flags`: more arguments for `container run`.
    pub flags: Vec<String>,
    /// `platform`: the architecture of its containers.
    pub platform: LinuxPlatform,
    /// `enabled`: the pool takes jobs. It does not when the section is not enabled.
    pub enabled: bool,
    /// `default`: the pool takes the jobs that ask for no other pool.
    pub is_default: bool,
    /// `provision_script`: a script to run in the image when it is prepared.
    pub provision_script: Option<String>,
    /// `toolchains`: what is installed in its image.
    pub toolchains: Option<ToolchainsConfig>,
}

/// `docker:` in a container: Docker for its jobs.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct InnerDocker {
    /// `cache`: it pulls through kinhin's Docker Hub cache.
    pub cache: bool,
    /// `build_cache`: it keeps its images and layers for the next job.
    pub build_cache: bool,
    /// `build_cache_gb`: the size of what it keeps, or `None` for the usual.
    pub build_cache_gb: Option<i64>,
}

impl Container {
    /// `container:` with only an image and a platform, which has the usual rest.
    #[must_use]
    pub const fn new(image: String, platform: LinuxPlatform) -> Self {
        let section = Pool {
            name: None,
            image,
            base_image: None,
            cpus: 4,
            memory_gb: 8,
            disk_gb: None,
            labels: None,
            fleet_labels: true,
            min_idle: 0,
            max: None,
            docker: None,
            flags: Vec::new(),
            platform,
            enabled: true,
            is_default: false,
            provision_script: None,
            toolchains: None,
        };
        Self {
            section,
            named_pools: Vec::new(),
            registry_cache_ttl_hours: 336,
        }
    }

    /// Every pool: the named ones, or the section itself.
    #[must_use]
    pub fn pools(&self) -> &[Pool] {
        if self.named_pools.is_empty() {
            std::slice::from_ref(&self.section)
        } else {
            &self.named_pools
        }
    }

    /// The pools whose containers run `image`, which all have the same toolchains.
    pub fn pools_with<'a>(&'a self, image: &'a str) -> impl Iterator<Item = &'a Pool> {
        let is_same = move |pool: &&Pool| oci::runnable(&pool.image) == oci::runnable(image);
        self.pools().iter().filter(is_same)
    }

    /// The pool that the container of a record is in: the one that the record names, or else the default one.
    #[must_use]
    pub fn pool_or_default(&self, name: Option<&str>) -> &Pool {
        let named = self.pools().iter().find(|pool| pool.name.as_deref() == name);
        named.unwrap_or_else(|| self.default_pool())
    }

    /// The pools that take jobs.
    pub fn enabled_pools(&self) -> impl Iterator<Item = &Pool> {
        self.pools().iter().filter(|pool| pool.enabled)
    }

    /// The pool for jobs that no pool's labels claim: the one marked as the default, or else the one with the fewest
    /// labels. Only when no pool is enabled is it one that takes no jobs.
    #[must_use]
    pub fn default_pool(&self) -> &Pool {
        let rank = |pool: &&Pool| {
            let labels = pool.labels.as_ref().map_or(0, Vec::len);
            // The first of equals is taken, and the pools are sorted by name.
            (!pool.enabled, !pool.is_default, labels)
        };
        self.pools().iter().min_by_key(rank).unwrap_or(&self.section)
    }
}

impl Pool {
    /// The labels its runners register with besides those of the fleet: its own and those of its toolchains.
    #[must_use]
    pub fn advertised_labels(&self) -> Option<Vec<String>> {
        toolchains::advertised_labels(
            self.labels.as_deref(),
            self.toolchains.as_ref(),
            ToolchainPlatform::Linux,
        )
    }

    /// The key it is configured under.
    pub(crate) fn key(&self) -> String {
        self.name.as_deref().map_or_else(|| "container".to_owned(), pool_key)
    }

    /// Its name in an error about `container.pools`.
    fn label(&self) -> &str {
        self.name.as_deref().unwrap_or_default()
    }

    fn check_labels(&self, key: &str) -> Result<()> {
        let derived = toolchains::derived_labels(self.toolchains.as_ref(), ToolchainPlatform::Linux);
        toolchains::refuse_derived(self.labels.as_deref(), &derived, key)
    }
}

fn pool_key(name: &str) -> String {
    format!("container.pools.{name}")
}

/// Reads `container:`. `native` is the architecture of the host.
pub(crate) fn read(written: &written::Container, native: LinuxPlatform) -> Result<Container> {
    let mut container = Container::new(String::new(), native);
    let section = &mut container.section;
    // With pools, each can name its image itself.
    if written.image.is_some() || written.pools.is_none() {
        let image = written.image.as_deref().unwrap_or_default();
        if image.is_empty() {
            invalid!("container.image must not be empty (a Linux OCI image baked with runner agents)");
        }
        section.image = oci::runner_image(image, "container.image")?;
    }
    section.cpus = at_least(written.cpus, 1, "container.cpus", "")?.unwrap_or(section.cpus);
    section.memory_gb = at_least(written.memory_gb, 2, "container.memory_gb", "")?.unwrap_or(section.memory_gb);
    section.platform = platform(written.platform.as_deref(), "container.platform")?.unwrap_or(native);
    section.min_idle = at_least(written.min_idle, 0, "container.min_idle", "")?.unwrap_or(0);
    let ttl = written.registry_cache_ttl_hours;
    let range = 0..=87_600;
    if let Some(ttl) = ttl.filter(|ttl| !range.contains(ttl)) {
        invalid!(
            "container.registry_cache_ttl_hours must be between 0 (cached layers never expire) and {}, got {ttl}",
            range.end()
        );
    }
    section.base_image = oci::base_image(written.base_image.as_deref(), "container.base_image")?;
    section.flags = written.flags.clone().unwrap_or_default();
    run_flags::check(&section.flags, "container.flags")?;
    let linux = ToolchainPlatform::Linux;
    section.toolchains = toolchains::read_target(written.toolchains.as_ref(), "container.toolchains", linux)?;
    section.labels.clone_from(&written.labels);
    section.check_labels("container.labels")?;
    section.fleet_labels = written.fleet_labels.unwrap_or(true);
    section.enabled = written.enabled.unwrap_or(true);
    section.provision_script = script(written.provision_script.as_deref(), "container.provision_script")?;
    section.docker = inner_docker(written.docker, "container")?;
    section.disk_gb = at_least(written.disk_gb, 1, "container.disk_gb", "")?;
    container.registry_cache_ttl_hours = ttl.unwrap_or(container.registry_cache_ttl_hours);
    if let Some(pools) = &written.pools {
        container.named_pools = read_pools(pools, &container.section)?;
    }
    if container.section.image.is_empty() {
        container.section.image = container.default_pool().image.clone();
    }
    Ok(container)
}

/// A `platform:` value.
pub(crate) fn platform(raw: Option<&str>, key: &str) -> Result<Option<LinuxPlatform>> {
    let Some(raw) = raw else { return Ok(None) };
    let platform = LinuxPlatform::from_config_value(raw);
    if platform.is_none() {
        invalid!("{key} must be linux/arm64 or linux/amd64, got \"{raw}\"");
    }
    Ok(platform)
}

fn inner_docker(written: Option<written::DockerSetting>, key: &str) -> Result<Option<InnerDocker>> {
    let Some(written) = written else { return Ok(None) };
    let build_cache_gb = at_least(written.build_cache_gb, 1, &format!("{key}.docker.build_cache_gb"), "")?;
    Ok(written.enabled.then_some(InnerDocker {
        cache: written.cache.unwrap_or(true),
        build_cache: written.build_cache.unwrap_or(false),
        build_cache_gb,
    }))
}

fn read_pools(written: &BTreeMap<String, written::Pool>, section: &Pool) -> Result<Vec<Pool>> {
    if written.is_empty() {
        invalid!("container.pools must name at least one pool (remove it to run the container: section as one pool)");
    }
    let pools = written.iter().map(|(name, entry)| read_pool(name, entry, section));
    let pools = pools.collect::<Result<Vec<Pool>>>()?;
    let marked: Vec<&str> = pools.iter().filter(|pool| pool.is_default).map(Pool::label).collect();
    if marked.len() > 1 {
        let names = marked.join(" and ");
        invalid!(
            "container.pools {names} are marked default: true — one pool takes the jobs no pool's labels claim; keep \
             default: true on one of them (or on none, to use the pool with the fewest labels)"
        );
    }
    let mut earlier: Vec<&Pool> = Vec::with_capacity(pools.len());
    for pool in &pools {
        check_pair(pool, &earlier)?;
        earlier.push(pool);
    }
    Ok(pools)
}

fn read_pool(name: &str, written: &written::Pool, section: &Pool) -> Result<Pool> {
    let key = pool_key(name);
    if !is_pool_name(name) {
        invalid!(
            "container.pools: '{name}' is not a valid pool name: use lowercase letters, digits and '-', starting and \
             ending with a letter or digit, at most 32 characters (it becomes the runner label \
             kinhin-container-<name>)"
        );
    }
    // What the pool does not say comes from the section.
    let mut pool = section.clone();
    pool.name = Some(name.to_owned());
    let image = written.image.as_deref().unwrap_or(&section.image);
    if image.is_empty() {
        invalid!("{key}.image is required when container.image is not set");
    }
    pool.image = oci::runner_image(image, &format!("{key}.image"))?;
    pool.cpus = at_least(written.cpus, 1, &format!("{key}.cpus"), "")?.unwrap_or(pool.cpus);
    pool.disk_gb = at_least(written.disk_gb, 1, &format!("{key}.disk_gb"), "")?.or(pool.disk_gb);
    pool.memory_gb = at_least(written.memory_gb, 2, &format!("{key}.memory_gb"), "")?.unwrap_or(pool.memory_gb);
    pool.platform = platform(written.platform.as_deref(), &format!("{key}.platform"))?.unwrap_or(pool.platform);
    if has_blank(written.labels.as_deref().unwrap_or_default()) {
        invalid!("{key}.labels must not contain empty labels");
    }
    pool.min_idle = at_least(written.min_idle, 0, &format!("{key}.min_idle"), "")?.unwrap_or(pool.min_idle);
    pool.max = at_least(written.max, 1, &format!("{key}.max"), "")?;
    if let Some(max) = pool.max.filter(|max| pool.min_idle > *max) {
        invalid!("{key}.min_idle ({}) must be <= {key}.max ({max})", pool.min_idle);
    }
    if let Some(base) = oci::base_image(written.base_image.as_deref(), &format!("{key}.base_image"))? {
        pool.base_image = Some(base);
    }
    if let Some(flags) = &written.flags {
        run_flags::check(flags, &format!("{key}.flags"))?;
        pool.flags.clone_from(flags);
    }
    // A pool that says anything about Docker says all of it.
    if written.docker.is_some() {
        pool.docker = inner_docker(written.docker, &key)?;
    }
    let linux = ToolchainPlatform::Linux;
    let toolchains = toolchains::read_target(written.toolchains.as_ref(), &format!("{key}.toolchains"), linux)?;
    pool.toolchains = toolchains.or(pool.toolchains);
    let labels_key = match &written.labels {
        Some(labels) => {
            pool.labels = Some(labels.clone());
            format!("{key}.labels")
        }
        None => format!("container.labels (inherited by {key})"),
    };
    pool.check_labels(&labels_key)?;
    pool.fleet_labels = written.fleet_labels.unwrap_or(pool.fleet_labels);
    pool.enabled = written.enabled.unwrap_or(true) && section.enabled;
    pool.is_default = written.is_default.unwrap_or(false);
    let provision_script = script(written.provision_script.as_deref(), &format!("{key}.provision_script"))?;
    pool.provision_script = provision_script.or(pool.provision_script);
    Ok(pool)
}

/// The name is part of a runner label, `kinhin-container-<name>`.
#[must_use]
pub fn is_pool_name(name: &str) -> bool {
    let is_end = |c: char| c.is_ascii_lowercase() || c.is_ascii_digit();
    name.len() <= 32 && is_word(name, is_end, |c| is_end(c) || c == '-') && name.ends_with(is_end)
}

/// Two pools need labels that tell them apart. If they run the same image, it is prepared once, so everything about
/// that has to be the same too.
fn check_pair(pool: &Pool, earlier: &[&Pool]) -> Result<()> {
    let name = pool.label();
    let labels = |pool: &Pool| (label_set(&pool.advertised_labels().unwrap_or_default()), pool.platform);
    let own_labels = labels(pool);
    if let Some(other) = earlier.iter().find(|other| labels(other) == own_labels) {
        invalid!(
            "container.pools {} and {name} have the same labels and platform, so jobs could not tell them apart (give \
             each pool a label of its own)",
            other.label()
        );
    }
    let image = &pool.image;
    // The last one: errors name the nearest pool with the image.
    let same_image = |other: &&&Pool| oci::runnable(&other.image) == oci::runnable(image);
    let Some(other) = earlier.iter().rev().find(same_image) else {
        return Ok(());
    };
    let pair = format!("container.pools {} and {name} both run image {image}", other.label());
    if other.base_image != pool.base_image {
        invalid!("{pair} but name different base_image values; one image is baked from one base");
    }
    if other.platform != pool.platform {
        invalid!(
            "{pair} but for different platforms; one image is baked for one platform (give the {} pool an image of its \
             own)",
            pool.platform.as_str()
        );
    }
    if other.provision_script != pool.provision_script {
        invalid!(
            "{pair} but resolve to different provision_script values; one image is baked with one script (give a pool \
             an image of its own)"
        );
    }
    if selected(other) != selected(pool) {
        invalid!(
            "{pair} but resolve to different toolchains; one image is baked with one set (give a pool an image of its \
             own)"
        );
    }
    Ok(())
}

/// The toolchains of a pool, `None` when they name nothing to install.
fn selected(pool: &Pool) -> Option<&ToolchainsConfig> {
    let has_entries = |toolchains: &&ToolchainsConfig| {
        let lists = [&toolchains.specs, &toolchains.brew, &toolchains.stacks];
        lists.into_iter().flatten().any(|list| !list.is_empty())
    };
    pool.toolchains.as_ref().filter(has_entries)
}
