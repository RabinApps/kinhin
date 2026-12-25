//! The images that are not there: of the named container pools, and that of the VMs. `FleetReconcile+ContainerPools.swift`.
//!
//! A runner of such a pool could only fail to start, and its failures would hold back every other one on the runtime. So
//! the plan leaves the pool out until its image exists. The plan has no name for the only pool of VMs, so there it holds the
//! runtime.

use std::collections::BTreeSet;
use std::time::Duration;

use kinhin_domain::RuntimeId;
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
    /// What has no image, as the runtime calls it.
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

    /// The runtime that starts nothing for want of its only image.
    pub(crate) fn unbuilt_runtime(&self) -> Option<RuntimeId> {
        let is_missing = !lock(&self.unbuilt).vms.missing.is_empty();
        is_missing.then_some(RuntimeId::Tart)
    }

    /// Looks which images are missing, and names each once. A list that failed rules out nothing.
    pub(super) async fn find_unbuilt_pools(&self) {
        let settings = &self.parts.settings;
        let Unbuilt { pools, vms } = lock(&self.unbuilt).clone();
        if settings.pools.named().next().is_some() && !pools.is_fresh() {
            let look = self
                .look(RuntimeId::AppleContainer, "container", pools.named.clone())
                .await;
            let missing = settings
                .pools
                .named()
                .filter(|(name, pool)| pool.is_enabled && look.missing.contains(*name) && !pools.named.contains(*name));
            for (name, pool) in missing {
                let image = &pool.image;
                let text = format!(
                    "container pool {name} skipped: its image {image} is not there, and this version of kinhin cannot \
                     make it; its jobs wait"
                );
                self.warn("engine", &text);
            }
            lock(&self.unbuilt).pools = look;
        }
        let vm = settings.pools.on(RuntimeId::Tart).next();
        if let Some(pool) = vm.filter(|_| !vms.is_fresh()) {
            let look = self.look(RuntimeId::Tart, "Tart", vms.named.clone()).await;
            self.show_unbuilt_vm(pool, &look, &vms);
            lock(&self.unbuilt).vms = look;
        }
    }

    fn show_unbuilt_vm(&self, pool: &Pool, now: &Look, before: &Look) {
        let is_missing = !now.missing.is_empty();
        let notice = is_missing.then(|| {
            format!(
                "Tart VMs are held: the image {} is not on this Mac, and this version cannot make it. Prepare it with \
                 the Swift engine (kinhin image prepare), or set `image:` to one that `tart list` shows; their jobs wait",
                pool.image
            )
        });
        if let Some(notice) = notice.as_ref().filter(|_| before.named.is_empty()) {
            self.warn("engine", notice);
        }
        self.board.alert("tart-image", notice);
    }

    async fn look(&self, runtime: RuntimeId, name: &str, named: BTreeSet<String>) -> Look {
        match self.runtime(runtime).pools_without_image().await {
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
