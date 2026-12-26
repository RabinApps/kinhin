//! `placement:`: the places where a job runs that asks for a general name. `Router.placementTargets` and
//! `registeredLabels` in Swift.

use std::ptr;

use kinhin_config::Config;
use kinhin_domain::RuntimeId;
use kinhin_plan::placement::{GuestOs, Size, Sizes, Target};

use super::{Pool, Pools};

/// The general names of this fleet, and what they stand for.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct General {
    pub(crate) targets: Vec<Target>,
    pub(crate) sizes: Sizes,
}

impl General {
    /// `None` while `placement:` is off. The machine itself is never a target.
    pub(super) fn new(config: &Config, pools: &Pools) -> Option<Self> {
        let placement = Some(&config.placement).filter(|placement| placement.enabled)?;
        let is_excluded = |name: &str| placement.exclude.iter().any(|excluded| excluded == name);
        let takes_part = |pool: &&Pool| {
            // The default image goes by its own name.
            let name = pool.name.as_deref().or(is_vm(pool).then_some(pool.image.as_str()));
            let is_left_out = is_excluded(section(pool.runtime)) || name.is_some_and(is_excluded);
            // There is no general name for Windows, and a job that asks for one expects another system.
            pool.is_enabled && !pool.is_windows && !is_left_out && leads_back(pools, pool)
        };
        let target = |pool: &Pool| Target {
            key: pool.key(),
            os: if pool.is_macos { GuestOs::MacOs } else { GuestOs::Linux },
            cpus: pool.shape.cpu,
            memory_gb: pool.shape.memory_gb,
            // `vm.disk_gb` is in it already, and each VM has at least that much: its disk grows to it when it is cloned. An
            // image with a larger one counts as if it had not, so no job lands where its size does not fit. A container has no
            // disk of its own.
            disk_gb: config.guest.disk_gb.filter(|_| is_vm(pool)),
            labels: pool.labels.clone(),
        };
        let size = |size: &kinhin_config::Size| Size {
            cpus: size.cpus,
            memory_gb: size.memory_gb,
            disk_gb: size.disk_gb,
        };
        let sizes = placement.sizes.iter();
        Some(Self {
            targets: pools.iter().filter(takes_part).map(target).collect(),
            sizes: sizes.map(|(name, least)| (name.clone(), size(least))).collect(),
        })
    }

    /// The general names that the runners of `pool` register with.
    pub(super) fn names_of(&self, pool: &Pool) -> Vec<String> {
        let target = self.targets.iter().find(|target| target.key == pool.key());
        target.map(|target| target.names(&self.sizes)).unwrap_or_default()
    }
}

fn is_vm(pool: &Pool) -> bool {
    pool.runtime == RuntimeId::Tart
}

/// Where the config describes `runtime`, which is how `exclude` calls it.
const fn section(runtime: RuntimeId) -> &'static str {
    match runtime {
        RuntimeId::Tart => "tart",
        RuntimeId::AppleContainer => "container",
        RuntimeId::HyperV => "hyperv",
        // The machine itself is no pool.
        RuntimeId::Docker | RuntimeId::Host => "docker",
    }
}

/// Whether a job with the labels of `pool` lands in it. A placed job finds its image by them, so one without labels of its
/// own takes no general job.
pub(super) fn leads_back(pools: &Pools, pool: &Pool) -> bool {
    !is_vm(pool) || pools.image_for(&pool.labels).is_some_and(|found| ptr::eq(found, pool))
}

#[cfg(test)]
mod tests;
