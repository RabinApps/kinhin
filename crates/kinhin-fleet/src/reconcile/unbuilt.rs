//! The named container pools without an image. `FleetReconcile+ContainerPools.swift`.
//!
//! A runner of one could only fail to start, and its failures would hold back every other Apple container. So the plan
//! leaves the pool out until its image exists.

use std::collections::BTreeSet;
use std::time::Duration;

use kinhin_domain::RuntimeId;
use tokio::time::Instant;

use crate::fleet::Fleet;
use crate::lock::lock;

/// How long one list of the images is used. A pool whose image was just made starts at most this much later.
const FRESH: Duration = Duration::from_mins(1);

/// What the last look found.
#[derive(Clone, Debug, Default)]
pub(crate) struct Unbuilt {
    /// When that was, if the images could be listed.
    at: Option<Instant>,
    pools: BTreeSet<String>,
    /// Those that the log has named and that still have none.
    named: BTreeSet<String>,
}

impl Fleet {
    /// The named container pools that start nothing for want of an image.
    pub(super) fn unbuilt_pools(&self) -> BTreeSet<String> {
        lock(&self.unbuilt).pools.clone()
    }

    /// Looks which images are missing, and names each pool once. A list that failed rules out nothing.
    pub(super) async fn find_unbuilt_pools(&self) {
        let settings = &self.parts.settings;
        let Unbuilt { at, named, .. } = lock(&self.unbuilt).clone();
        let is_fresh = at.is_some_and(|at| at.elapsed() < FRESH);
        if is_fresh || settings.pools.named().next().is_none() {
            return;
        }
        let found = match self.runtime(RuntimeId::AppleContainer).pools_without_image().await {
            Ok(pools) => Unbuilt {
                at: Some(Instant::now()),
                named: pools.clone(),
                pools,
            },
            Err(error) => {
                self.warn("engine", &format!("container image list failed: {error}"));
                Unbuilt {
                    named: named.clone(),
                    ..Unbuilt::default()
                }
            }
        };
        let missing = settings
            .pools
            .named()
            .filter(|(name, pool)| pool.is_enabled && found.pools.contains(*name) && !named.contains(*name));
        for (name, pool) in missing {
            let image = &pool.image;
            let text = format!(
                "container pool {name} skipped: its image {image} is not built (kinhin image prepare --container --pool \
                 {name}); its jobs wait"
            );
            self.warn("engine", &text);
        }
        *lock(&self.unbuilt) = found;
    }
}
