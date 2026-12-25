//! The images that are not there: of the named container pools, and of the VMs. `FleetReconcile+ContainerPools.swift` and
//! `unpreparedIdleImages` in `FleetReconcile.swift`.
//!
//! A runner of such a pool could only fail to start, and its failures would hold back every other one on the runtime. So
//! the plan leaves the pool out until its image exists. Without any image of a VM the runtime is held.

use std::collections::BTreeSet;
use std::time::Duration;

use kinhin_domain::{RuntimeError, RuntimeId};
use kinhin_plan::scale::IdleKey;
use tokio::time::Instant;

use crate::fleet::Fleet;
use crate::lock::lock;
use crate::settings::Pool;

/// How long one list of the images is used. A pool whose image was just made starts at most this much later.
const FRESH: Duration = Duration::from_mins(1);

/// What the last look found.
#[derive(Clone, Debug, Default)]
pub(crate) struct Unbuilt {
    pools: Look,
    vms: Look,
}

/// A look at the images of one runtime.
#[derive(Clone, Debug, Default)]
struct Look {
    /// When that was, if the images could be listed.
    at: Option<Instant>,
    /// The pools without an image, or the images themselves for the VMs.
    missing: BTreeSet<String>,
    /// Those that the log has named and that still have none.
    named: BTreeSet<String>,
}

impl Look {
    fn is_fresh(&self) -> bool {
        self.at.is_some_and(|at| at.elapsed() < FRESH)
    }
}

impl Fleet {
    /// The named container pools that start nothing for want of an image.
    pub(super) fn unbuilt_pools(&self) -> BTreeSet<String> {
        lock(&self.unbuilt).pools.missing.clone()
    }

    /// The pools of the VMs that start nothing for want of an image.
    pub(crate) fn unbuilt_images(&self) -> Vec<&Pool> {
        let missing = lock(&self.unbuilt).vms.missing.clone();
        let vms = self.parts.settings.pools.on(RuntimeId::Tart);
        vms.filter(|pool| missing.contains(&pool.image)).collect()
    }

    /// Whether `key` has the image that a general job needs. When the images could not be listed that is not known of a named
    /// one of the VMs, and there are other targets.
    pub(super) fn has_image(&self, key: &IdleKey) -> bool {
        let unbuilt = lock(&self.unbuilt).clone();
        match (key.on(), key.name()) {
            (RuntimeId::AppleContainer, Some(pool)) => !unbuilt.pools.missing.contains(pool),
            (RuntimeId::Tart, name) => {
                let image = &self.parts.settings.pools.of(RuntimeId::Tart, name).image;
                !unbuilt.vms.missing.contains(image) && (name.is_none() || unbuilt.vms.at.is_some())
            }
            _ => true,
        }
    }

    /// The runtime that starts nothing for want of any image.
    pub(crate) fn unbuilt_runtime(&self) -> Option<RuntimeId> {
        let all = self.parts.settings.pools.on(RuntimeId::Tart).count();
        let is_held = all > 0 && self.unbuilt_images().len() == all;
        is_held.then_some(RuntimeId::Tart)
    }

    /// Looks which images are missing, and names each once. A list that failed rules out nothing.
    pub(super) async fn find_unbuilt_pools(&self) {
        let settings = &self.parts.settings;
        let Unbuilt { pools, vms } = lock(&self.unbuilt).clone();
        if settings.pools.named().next().is_some() && !pools.is_fresh() {
            let apple = self.runtime(RuntimeId::AppleContainer);
            let missing = apple.pools_without_image().await;
            let look = self.looked("container", missing, pools.named.clone());
            for (name, pool) in settings.pools.named() {
                let is_missing = pool.is_enabled && look.missing.contains(name);
                let notice = is_missing.then(|| {
                    format!(
                        "container pool {name} is skipped: its image {} is not built. Make it with `kinhin image prepare \
                         --container --pool {name}`; its jobs wait",
                        pool.image
                    )
                });
                self.show_missing(&format!("container-image:{name}"), notice, pools.named.contains(name));
            }
            lock(&self.unbuilt).pools = look;
        }
        let images: Vec<_> = settings
            .pools
            .on(RuntimeId::Tart)
            .map(|pool| pool.image.clone())
            .collect();
        if !images.is_empty() && !vms.is_fresh() {
            let missing = self.runtime(RuntimeId::Tart).vm_images_missing(&images).await;
            let look = self.looked("Tart", missing, vms.named.clone());
            for pool in settings.pools.on(RuntimeId::Tart) {
                self.show_unbuilt_vm(pool, &look, &vms);
            }
            lock(&self.unbuilt).vms = look;
        }
    }

    fn show_unbuilt_vm(&self, pool: &Pool, now: &Look, before: &Look) {
        let image = &pool.image;
        let (source, remedy) = match pool.vm_name() {
            Some(name) => (
                format!("tart-image:{name}"),
                format!("`kinhin image prepare --image {name}`, or take it out of `images:`"),
            ),
            None => (
                "tart-image".to_owned(),
                "`kinhin image prepare`, or set `image:` to one that `tart list` shows".to_owned(),
            ),
        };
        let held = if self.parts.settings.pools.has_images() {
            format!("Tart VMs of {image} are held: this image")
        } else {
            format!("Tart VMs are held: the image {image}")
        };
        let is_missing = now.missing.contains(image);
        let notice = is_missing.then(|| format!("{held} is not on this Mac. Make it with {remedy}; their jobs wait"));
        self.show_missing(&source, notice, before.named.contains(image));
    }

    /// Shows `notice` as the alert from `source`, or takes it back. The log gets it unless it `is_named` there already.
    fn show_missing(&self, source: &str, notice: Option<String>, is_named: bool) {
        if let Some(notice) = notice.as_ref().filter(|_| !is_named) {
            self.warn("engine", notice);
        }
        self.board.alert(source, notice);
    }

    /// What a list of the images on `name` says. One that failed says nothing, and `named` stays what the log has named.
    fn looked(&self, name: &str, missing: Result<BTreeSet<String>, RuntimeError>, named: BTreeSet<String>) -> Look {
        match missing {
            Ok(missing) => Look {
                at: Some(Instant::now()),
                named: missing.clone(),
                missing,
            },
            Err(error) => {
                self.warn("engine", &format!("{name} image list failed: {error}"));
                Look {
                    named,
                    ..Look::default()
                }
            }
        }
    }
}
