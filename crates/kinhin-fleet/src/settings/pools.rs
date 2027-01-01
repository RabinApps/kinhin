//! What the fleet's instances are: one pool for Docker, one for each image of the VMs of Tart, and one or several named ones
//! for Apple containers.
//! `ContainerPoolRouting.swift`, `ImageRouting.swift`, `Capacity+Config.swift` and `RuntimeCapacity+Config.swift`.

use std::collections::BTreeMap;
use std::iter::once;

use kinhin_config::{
    Config, Container, Docker, HyperV, Image, JobResourceLimits, MACOS_VMS, ToolchainPlatform, tool_labels,
};
use kinhin_core::host::HostResources;
use kinhin_domain::{HostOs, LinuxPlatform, RuntimeId, ToolchainsConfig};
use kinhin_images::{TartBase, project_image_base};
use kinhin_plan::labels::{Target, best_target, unservable_reason};
use kinhin_plan::scale::{Borrow, Budget, IdleKey};
use kinhin_plan::sizing::JobSizing;
use kinhin_runtimes::{HYPERV_NOT_STRICT, WINDOWS_CONTAINERS_NOT_STRICT, strict_refusal};

use super::{General, labels};

/// The disk one container is planned with when no `disk_gb` says so, in GB. It limits nothing in the container.
const DISK_PER_CONTAINER_GB: i64 = 8;

/// The same for a VM, whose disk starts as that of its image.
const DISK_PER_VM_GB: i64 = 50;

/// Containers that are all started alike, or VMs.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Pool {
    pub(crate) runtime: RuntimeId,
    /// Its name in `container.pools`, or the image in `images:`. `None` for Docker, for the VMs of the default image and for
    /// a `container:` section without pools.
    pub(crate) name: Option<String>,
    pub(crate) image: String,
    /// The labels that say what it is. A job that asks for them lands here.
    pub(crate) labels: Vec<String>,
    /// The labels its runners register with: those, and the general names of `placement:`.
    pub(crate) registered: Vec<String>,
    /// Its own `labels:`, all of which a job has to ask for.
    own: Vec<String>,
    /// The labels of the tools in its image.
    tools: Vec<String>,
    pub(crate) platform: LinuxPlatform,
    /// The size of one container.
    pub(crate) shape: Budget,
    pub(crate) min_idle: i64,
    /// How many VMs to keep booted for it that no forge knows yet.
    pub(crate) warm: i64,
    /// Whether its VMs count for the limit that macOS has. A VM whose image does not say what it is counts.
    pub(crate) is_macos: bool,
    /// The system of its VMs, where the name of their image or its base tells.
    pub(crate) named_system: Option<HostOs>,
    /// Whether Windows runs in them.
    pub(crate) is_windows: bool,
    /// How many containers it may have, whatever the host has room for.
    pub(crate) max: Option<i64>,
    /// The disk that each new container is planned with.
    pub(crate) disk_gb: i64,
    /// Whether it takes jobs.
    pub(crate) is_enabled: bool,
    /// What in the config of the pool keeps `isolation: strict` from starting containers in it.
    pub(crate) widened: Option<String>,
}

impl Pool {
    fn docker(config: &Config, docker: &Docker) -> Self {
        Self {
            runtime: RuntimeId::Docker,
            name: None,
            image: docker.image.clone(),
            labels: labels::of_docker(&config.fleet.labels, docker),
            registered: Vec::new(),
            own: Vec::new(),
            tools: Vec::new(),
            platform: docker.platform.architecture(),
            shape: Budget::new(docker.cpus, docker.memory_gb),
            min_idle: docker.min_idle,
            warm: 0,
            is_macos: false,
            named_system: None,
            is_windows: docker.platform.is_windows(),
            max: Some(docker.max_slots),
            disk_gb: disk_gb(config, None, DISK_PER_CONTAINER_GB),
            is_enabled: true,
            widened: docker
                .platform
                .is_windows()
                .then(|| WINDOWS_CONTAINERS_NOT_STRICT.to_owned()),
        }
    }

    fn hyperv(config: &Config, hyperv: &HyperV) -> Self {
        Self {
            runtime: RuntimeId::HyperV,
            name: None,
            image: hyperv.image.clone(),
            labels: labels::of_hyperv(&config.fleet.labels, hyperv),
            registered: Vec::new(),
            own: Vec::new(),
            tools: Vec::new(),
            // Only x64 PCs have a runner for these VMs so far.
            platform: LinuxPlatform::Amd64,
            shape: Budget::new(hyperv.cpus, hyperv.memory_gb),
            min_idle: hyperv.min_idle,
            warm: 0,
            is_macos: false,
            named_system: None,
            is_windows: true,
            max: Some(hyperv.max_slots),
            disk_gb: disk_gb(config, None, DISK_PER_VM_GB),
            is_enabled: true,
            widened: Some(HYPERV_NOT_STRICT.to_owned()),
        }
    }

    fn apple(config: &Config, pool: &kinhin_config::Pool) -> Self {
        let tools = pool.toolchains.as_ref().map(of_tools);
        Self {
            runtime: RuntimeId::AppleContainer,
            name: pool.name.clone(),
            image: pool.image.clone(),
            labels: labels::of_apple(&config.fleet.labels, pool, labels::inherits(config, pool)),
            registered: Vec::new(),
            own: pool.labels.clone().unwrap_or_default(),
            tools: tools.unwrap_or_default(),
            platform: pool.platform,
            shape: Budget::new(pool.cpus, pool.memory_gb),
            min_idle: pool.min_idle,
            warm: 0,
            is_macos: false,
            named_system: None,
            is_windows: false,
            max: pool.max,
            disk_gb: disk_gb(config, pool.disk_gb, DISK_PER_CONTAINER_GB),
            is_enabled: pool.enabled,
            widened: strict_refusal(pool.docker.is_some(), &pool.flags),
        }
    }

    /// The VMs that are clones of `image`, which is the default one or has a `name`.
    fn tart(config: &Config, image: &Image, name: Option<&str>) -> Self {
        let vm = &config.vm;
        Self {
            runtime: RuntimeId::Tart,
            name: name.map(str::to_owned),
            image: image.name.clone(),
            labels: labels::of_tart(&config.fleet.labels, image),
            registered: Vec::new(),
            own: image.labels.clone().unwrap_or_default(),
            tools: image.derived_labels(),
            // That of the Mac.
            platform: LinuxPlatform::Arm64,
            shape: Budget::new(vm.cpu, vm.memory_gb),
            min_idle: image.min_idle,
            warm: name.map_or(config.fleet.warm_pool, |_| image.warm_pool),
            is_macos: !image.is_linux(),
            named_system: TartBase::new(&image.name)
                .system()
                .filter(|system| *system == HostOs::Linux)
                .or_else(|| TartBase::configured(image.base_image.as_deref()).system()),
            is_windows: false,
            max: None,
            // `vm.disk_gb` is in it already.
            disk_gb: disk_gb(config, None, DISK_PER_VM_GB),
            is_enabled: true,
            widened: None,
        }
    }

    /// Its name, when it is one of `container.pools`.
    pub(crate) fn container_name(&self) -> Option<&str> {
        let name = self.name.as_deref();
        name.filter(|_| self.runtime == RuntimeId::AppleContainer)
    }

    /// Its name, when it is one of `images:`.
    pub(crate) fn vm_name(&self) -> Option<&str> {
        let name = self.name.as_deref();
        name.filter(|_| self.runtime == RuntimeId::Tart)
    }

    /// What the plan counts its instances by.
    pub(crate) fn key(&self) -> IdleKey {
        match &self.name {
            Some(name) if self.runtime == RuntimeId::Tart => IdleKey::image(name),
            Some(name) => IdleKey::container_pool(name),
            None => IdleKey::runtime(self.runtime),
        }
    }

    /// The label that names it alone, if there is one.
    fn marker(&self) -> Option<String> {
        self.container_name().map(labels::of_pool)
    }

    /// The part of the config that an Apple container pool comes from.
    pub(crate) fn container_key(&self) -> String {
        let named = self.container_name().map(|name| format!("container.pools.{name}"));
        named.unwrap_or_else(|| "container".to_owned())
    }

    /// Whether a record or a slot means this pool with `name`. The default image can also be called by its own name, and an
    /// image for projects is a clone of it.
    fn is_called(&self, name: Option<&str>) -> bool {
        let is_own_image = || self.runtime == RuntimeId::Tart && name == Some(&self.image);
        self.name.as_deref() == name || is_own_image() || name.is_some_and(|name| self.is_base_of(name))
    }

    /// Whether `image` is one for projects that is made from the image of this pool.
    fn is_base_of(&self, image: &str) -> bool {
        self.runtime == RuntimeId::Tart && self.name.is_none() && project_image_base(image) == Some(&self.image)
    }

    fn target(&self) -> Target {
        Target::new(&self.own, &self.tools)
    }

    /// Whether it takes jobs, and its runners register with `label`.
    pub(super) fn offers(&self, label: &str) -> bool {
        self.is_enabled && self.registered.iter().any(|own| own.eq_ignore_ascii_case(label))
    }

    fn has_every(&self, asked: &[String]) -> bool {
        let has = |label: &String| {
            self.own
                .iter()
                .chain(&self.tools)
                .any(|own| own.eq_ignore_ascii_case(label))
        };
        asked.iter().all(has)
    }
}

fn of_tools(toolchains: &ToolchainsConfig) -> Vec<String> {
    tool_labels(toolchains, ToolchainPlatform::Linux)
}

/// The `disk_gb` of the fleet comes before that of a pool.
fn disk_gb(config: &Config, own: Option<i64>, usual: i64) -> i64 {
    config.guest.disk_gb.or(own).unwrap_or(usual).max(0)
}

/// Every pool of the fleet. There is always one, where a job runs that nothing is said about.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Pools {
    default: Pool,
    /// The others. The default one of a runtime is before its others.
    rest: Vec<Pool>,
}

impl Pools {
    /// Those of a `config` in which one of `docker`, `hyperv`, `container` and, with `has_tart`, the VMs takes the jobs that no route
    /// is about.
    pub(super) fn new(
        config: &Config,
        docker: Option<&Docker>,
        hyperv: Option<&HyperV>,
        container: Option<&Container>,
        has_tart: bool,
    ) -> Option<Self> {
        let apple = container.into_iter().flat_map(|container| {
            let default = container.default_pool();
            let others = container.pools().iter().filter(|pool| pool.name != default.name);
            once(default).chain(others).map(|pool| Pool::apple(config, pool))
        });
        let docker = docker.map(|docker| Pool::docker(config, docker));
        let hyperv = hyperv.map(|hyperv| Pool::hyperv(config, hyperv));
        let base = has_tart.then(|| Pool::tart(config, &config.image, None));
        let images = config.images.iter().filter(|_| has_tart);
        let tart = base
            .into_iter()
            .chain(images.map(|image| Pool::tart(config, image, Some(&image.name))));
        let default = config.runtimes.as_ref().map(|runtimes| runtimes.default);
        let mut all: Vec<_> = apple.chain(docker).chain(hyperv).chain(tart).collect();
        all.sort_by_key(|pool| default.is_some_and(|default| pool.runtime != default));
        let mut all = all.into_iter();
        let default = all.next()?;
        Some(Self {
            default,
            rest: all.collect(),
        })
    }

    /// Settles what the runners register with, where `general` has the names of `placement:`.
    pub(super) fn register(&mut self, general: Option<&General>) {
        for pool in once(&mut self.default).chain(&mut self.rest) {
            let names = general.map(|general| general.names_of(pool)).unwrap_or_default();
            let is_new = |name: &String| !pool.labels.iter().any(|label| label.eq_ignore_ascii_case(name));
            pool.registered = [pool.labels.clone(), names.into_iter().filter(is_new).collect()].concat();
        }
    }

    pub(crate) fn iter(&self) -> impl Iterator<Item = &Pool> {
        once(&self.default).chain(&self.rest)
    }

    pub(crate) fn default(&self) -> &Pool {
        &self.default
    }

    /// Those on `runtime`, its default first.
    pub(crate) fn on(&self, runtime: RuntimeId) -> impl Iterator<Item = &Pool> {
        self.iter().filter(move |pool| pool.runtime == runtime)
    }

    /// The pool `name` on `runtime`. A record can name one that is gone, or be from a runtime that is: then it counts for
    /// the default.
    pub(crate) fn of(&self, runtime: RuntimeId, name: Option<&str>) -> &Pool {
        let is_named = |pool: &&Pool| pool.name.is_some() && pool.name.as_deref() == name;
        let named = self.on(runtime).find(is_named);
        let named = named.or_else(|| self.on(runtime).find(|pool| pool.is_called(name)));
        named.or_else(|| self.on(runtime).next()).unwrap_or(&self.default)
    }

    /// Whether VMs of the image `name` are made, or with `None` of the default one.
    pub(crate) fn has_image(&self, name: Option<&str>) -> bool {
        self.on(RuntimeId::Tart).any(|pool| pool.is_called(name)) || name.is_none()
    }

    /// `image`, if it is one for projects that is a clone of the default image.
    pub(crate) fn project_image<'a>(&self, image: Option<&'a str>) -> Option<&'a str> {
        let is_other = |name: &&str| self.on(RuntimeId::Tart).any(|pool| pool.name.as_deref() == Some(*name));
        let image = image.filter(|image| !is_other(image));
        image.filter(|image| self.on(RuntimeId::Tart).any(|pool| pool.is_base_of(image)))
    }

    /// The pools of `container.pools`.
    pub(crate) fn named(&self) -> impl Iterator<Item = (&str, &Pool)> {
        self.iter().filter_map(|pool| Some((pool.container_name()?, pool)))
    }

    /// Whether the VMs of Tart have more than one image.
    pub(crate) fn has_images(&self) -> bool {
        self.on(RuntimeId::Tart).nth(1).is_some()
    }

    /// The pool of the VMs for a job with the labels `asked`: that of the best match among the images, else that of the
    /// default one. A named image comes before the default one among equals.
    pub(crate) fn image_for(&self, asked: &[String]) -> Option<&Pool> {
        let mut images: Vec<_> = self.on(RuntimeId::Tart).collect();
        images.sort_by_key(|pool| pool.name.is_none());
        let targets: Vec<_> = images.iter().map(|pool| pool.target()).collect();
        let best = best_target(&targets, asked, &[]).and_then(|index| images.get(index).copied());
        best.or_else(|| self.on(RuntimeId::Tart).next())
    }

    /// Why no VM could run a job with the labels `asked`, if none could.
    pub(crate) fn unservable(&self, asked: &[String]) -> Option<String> {
        let targets: Vec<_> = self.on(RuntimeId::Tart).map(Pool::target).collect();
        let base = self.on(RuntimeId::Tart).next()?;
        unservable_reason(asked, &targets, &base.labels)
    }

    /// The runtimes with a pool that takes jobs.
    pub(crate) fn runtimes(&self) -> impl Iterator<Item = RuntimeId> {
        let used = |runtime: &RuntimeId| self.on(*runtime).any(|pool| pool.is_enabled);
        let all = [
            RuntimeId::AppleContainer,
            RuntimeId::Docker,
            RuntimeId::HyperV,
            RuntimeId::Tart,
        ];
        all.into_iter().filter(used)
    }

    /// The named pool whose own label is one of `asked`.
    pub(super) fn marked(&self, asked: &[String]) -> Option<&Pool> {
        let is_asked = |marker: &String| asked.iter().any(|label| label.eq_ignore_ascii_case(marker));
        let mut pools = self.iter();
        pools.find(|pool| pool.marker().as_ref().is_some_and(is_asked))
    }

    /// The Apple container pool for a job with the labels `asked`: the one it names, else the best match among those of
    /// the architecture it asks for, else the default. `None` when none has what it asks for: a runner of another pool
    /// could not take it.
    pub(crate) fn for_labels(&self, asked: &[String]) -> Option<&Pool> {
        if let Some(pool) = self.marked(asked) {
            return Some(pool);
        }
        let platform = platform_of(asked);
        let mut able: Vec<_> = self
            .on(RuntimeId::AppleContainer)
            .filter(|pool| platform.is_none_or(|platform| pool.platform == platform))
            .collect();
        able.sort_by(|one, other| one.name.cmp(&other.name));
        let targets: Vec<_> = able.iter().map(|pool| pool.target()).collect();
        // Also those that only a pool of the other architecture has.
        let apple = self.on(RuntimeId::AppleContainer);
        let tools: Vec<_> = apple.flat_map(|pool| &pool.tools).cloned().collect();
        let best = best_target(&targets, asked, &tools).and_then(|index| able.get(index).copied());
        best.or_else(|| {
            let is_tool = |label: &&String| tools.iter().any(|tool| tool.eq_ignore_ascii_case(label));
            let wanted: Vec<_> = asked.iter().filter(is_tool).cloned().collect();
            able.retain(|pool| pool.has_every(&wanted));
            let default = self.on(RuntimeId::AppleContainer).next().map(|pool| &pool.name);
            able.into_iter()
                .min_by_key(|pool| (Some(&pool.name) != default, pool.own.len()))
        })
    }

    /// The pool on `runtime` that a job with the labels `asked` is counted for.
    pub(super) fn taking(&self, runtime: RuntimeId, asked: &[String]) -> Option<&Pool> {
        match runtime {
            RuntimeId::AppleContainer => self.for_labels(asked),
            RuntimeId::Tart => self.image_for(asked),
            RuntimeId::Docker | RuntimeId::HyperV | RuntimeId::Host => self.on(runtime).next(),
        }
    }
}

/// The architecture that the labels `asked` name. Both name none: no runner has both.
fn platform_of(asked: &[String]) -> Option<LinuxPlatform> {
    let names = |platform: LinuxPlatform| {
        let mut asked = asked.iter();
        asked.any(|label| label.eq_ignore_ascii_case(platform.runner_label()))
    };
    match (names(LinuxPlatform::Amd64), names(LinuxPlatform::Arm64)) {
        (true, false) => Some(LinuxPlatform::Amd64),
        (false, true) => Some(LinuxPlatform::Arm64),
        _ => None,
    }
}

/// How the host is shared out.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Shares {
    /// How many instances each runtime has room for, whatever `max_runners` says.
    pub(crate) caps: BTreeMap<RuntimeId, i64>,
    /// What the named pools share.
    pub(crate) containers: Option<Budget>,
    /// The size of the smallest container on each runtime.
    pub(crate) shapes: BTreeMap<RuntimeId, Budget>,
    /// `runtimes.borrow_idle`.
    pub(crate) borrow: Option<Borrow>,
    /// How many instances there may be in all.
    pub(crate) total: i64,
    /// What each runtime may use, without what it may borrow.
    parts: BTreeMap<RuntimeId, Budget>,
    /// What all of them may use.
    usable: Budget,
}

impl Shares {
    pub(super) fn new(config: &Config, pools: &Pools, host: &HostResources) -> Self {
        let usable = Budget::new(
            (i64::from(host.logical_cores) - config.reserve.cpu).max(0),
            (i64::from(host.memory_gb) - config.reserve.memory_gb).max(0),
        );
        let used: Vec<_> = pools.runtimes().collect();
        let parts = parts(config, usable, &used, pools.default().runtime);
        let shapes: BTreeMap<_, _> = used.iter().map(|on| (*on, smallest(pools, *on))).collect();
        let slots_of = |runtime| pools.on(runtime).find_map(|pool| pool.max);
        let slots = slots_of(RuntimeId::Docker);
        let borrows = config.runtimes.as_ref().is_some_and(|runtimes| runtimes.borrow_idle);
        // The runners on the machine itself have no part. They count in the total, so with them a Mac has room for more
        // than its two VMs, whose cap stays.
        let has_host_runners = config.uses_host();
        let (mut caps, mut total) = (BTreeMap::new(), 0);
        for (runtime, part) in &parts {
            let most = match runtime {
                RuntimeId::Docker | RuntimeId::HyperV => slots_of(*runtime),
                // With a Linux image among them, only the plan can say how many of them macOS allows.
                RuntimeId::Tart => pools.on(RuntimeId::Tart).all(|pool| pool.is_macos).then_some(MACOS_VMS),
                RuntimeId::AppleContainer | RuntimeId::Host => None,
            };
            let fitting = |of: Budget| of.count(smallest(pools, *runtime));
            let count = |of: Budget| fitting(of).min(most.unwrap_or(i64::MAX));
            caps.insert(*runtime, count(*part));
            // Whoever may borrow can grow past its part, and the plan then keeps all of them within the host. VMs only lend.
            let can_grow = borrows && !matches!(runtime, RuntimeId::Tart | RuntimeId::HyperV);
            total += match runtime {
                RuntimeId::Tart if has_host_runners => fitting(*part),
                _ => count(if can_grow { usable } else { *part }),
            };
        }
        // Without a share of the host it has no limit but its own.
        if let Some(slots) = slots {
            caps.entry(RuntimeId::Docker).or_insert(slots);
        }
        // All the memory of a VM is taken while it runs, so these never get more than there is.
        if let Some(slots) = slots_of(RuntimeId::HyperV) {
            let fitting = usable.count(smallest(pools, RuntimeId::HyperV)).min(slots);
            caps.entry(RuntimeId::HyperV).or_insert(fitting);
        }
        let has_names = pools.named().next().is_some();
        let containers = parts.get(&RuntimeId::AppleContainer).copied().unwrap_or_default();
        Self {
            caps,
            containers: has_names.then_some(containers),
            borrow: borrows.then_some(Borrow {
                usable,
                shapes: shapes.clone(),
                docker_max_slots: slots,
            }),
            shapes,
            total,
            parts,
            usable,
        }
    }

    /// What jobs may ask for with `limits`, while `job_resources:` is on. `JobSizing.make`.
    pub(super) fn sizing(&self, limits: &JobResourceLimits) -> Option<JobSizing> {
        let budget = |(runtime, part): (&RuntimeId, &Budget)| {
            // VMs only lend.
            let borrows = self.borrow.is_some() && matches!(runtime, RuntimeId::AppleContainer | RuntimeId::Docker);
            (*runtime, if borrows { self.usable } else { *part })
        };
        limits.enabled.then(|| JobSizing {
            budgets: self.parts.iter().map(budget).collect(),
            shares: self.parts.clone(),
            max_cpus: limits.max_cpus,
            max_memory_gb: limits.max_memory_gb,
        })
    }
}

/// What the smallest instance on `runtime` takes. The plan counts with it, and then asks whether the pool's own fits.
fn smallest(pools: &Pools, runtime: RuntimeId) -> Budget {
    let of = |size: fn(&Pool) -> i64| pools.on(runtime).filter(|pool| pool.is_enabled).map(size).min();
    let (cpu, memory_gb) = (of(|pool| pool.shape.cpu), of(|pool| pool.shape.memory_gb));
    Budget::new(cpu.unwrap_or(0), memory_gb.unwrap_or(0))
}

/// What the runtimes may use of `usable`: each its `runtimes.budget`, and the `default` one what is left. A share of one
/// that is not used is left too.
fn parts(config: &Config, usable: Budget, used: &[RuntimeId], default: RuntimeId) -> BTreeMap<RuntimeId, Budget> {
    let mut parts = BTreeMap::new();
    let mut left = usable;
    for (runtime, weight) in config.runtimes.iter().flat_map(|runtimes| &runtimes.budget) {
        if used.contains(runtime) && *runtime != default {
            let own = Budget::new(part(usable.cpu, *weight), part(usable.memory_gb, *weight));
            left = left - own;
            parts.insert(*runtime, own);
        }
    }
    parts.insert(default, Budget::new(left.cpu.max(0), left.memory_gb.max(0)));
    parts
}

/// The whole number just below `weight` times `whole`.
fn part(whole: i64, weight: f64) -> i64 {
    let whole = u32::try_from(whole).unwrap_or(0);
    let most = f64::from(whole) * weight;
    let fits = (1..=whole).take_while(|count| f64::from(*count) <= most);
    fits.last().map_or(0, i64::from)
}

#[cfg(test)]
mod tests;
