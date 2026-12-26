//! What to change when not one instance of a pool fits.

use kinhin_domain::{RuntimeId, Timestamp};
use kinhin_plan::scale::{Budget, ContainerPool, Input};

use super::{Pool, Settings};

/// A pool of which not one instance fits on this machine, so that only another config gives its jobs a place.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PoolWithoutRoom {
    /// What the plan and the alerts call it.
    pub key: String,
    /// Its name in `container.pools`, if it has one there.
    pub container_pool: Option<String>,
    /// Why nothing starts, and what to change.
    pub reason: String,
}

impl Settings {
    /// The pools that take jobs and can never start an instance here.
    ///
    /// The engine only says so while jobs wait for one.
    #[must_use]
    pub fn pools_without_room(&self, now: Timestamp) -> Vec<PoolWithoutRoom> {
        let frame = self.plan_frame(now);
        let pools = self.pools.iter().filter(|pool| pool.is_enabled);
        let stuck = pools.filter(|pool| !frame.can_ever_start(&pool.key()));
        stuck
            .map(|pool| PoolWithoutRoom {
                key: pool.key().to_string(),
                container_pool: pool.container_name().map(str::to_owned),
                reason: self.no_room(pool),
            })
            .collect()
    }

    /// The CPUs and the memory in GB that the pools of `container.pools` share, if there are any.
    #[must_use]
    pub fn container_budget(&self) -> Option<Budget> {
        self.shares.containers
    }

    /// What the plan has to know of the config, whatever runs and waits.
    pub(crate) fn plan_frame(&self, now: Timestamp) -> Input {
        let mut input = Input::new(now, self.pools.default().runtime);
        input.runtimes = self.runtimes().collect();
        // An instance on the machine itself has no size, so only the limits of the fleet count for it.
        input.runtime_caps.clone_from(&self.shares.caps);
        input.shapes.clone_from(&self.shares.shapes);
        input.borrow.clone_from(&self.shares.borrow);
        let shape = |pool: &Pool| ContainerPool {
            shape: pool.shape,
            max: pool.max,
        };
        let named = self.pools.named();
        input.containers.pools = named.map(|(name, pool)| (name.to_owned(), shape(pool))).collect();
        if let Some((default, _)) = self.pools.named().next() {
            default.clone_into(&mut input.containers.default_pool);
        }
        input.containers.budget = self.shares.containers;
        input
    }

    /// Why jobs wait for `pool`, of which not one instance fits, and which keys of the config give it room.
    pub(crate) fn no_room(&self, pool: &Pool) -> String {
        let runtime = pool.runtime;
        let (who, size) = match runtime {
            RuntimeId::AppleContainer => {
                let who = pool.container_name().map(|name| format!("container pool {name}"));
                (
                    who.unwrap_or_else(|| "Apple container".to_owned()),
                    pool.container_key(),
                )
            }
            RuntimeId::Docker | RuntimeId::Host => ("Docker".to_owned(), "docker".to_owned()),
            RuntimeId::HyperV => ("Hyper-V".to_owned(), "hyperv".to_owned()),
            RuntimeId::Tart => ("Tart".to_owned(), "vm".to_owned()),
        };
        // The default runtime has what the others leave, whatever is written.
        let has_all = self.shares.borrow.is_some() || self.pools.runtimes().count() == 1;
        let remedy = if has_all {
            "Lower `reserve`".to_owned()
        } else if runtime == self.pools.default().runtime {
            "Lower `reserve` or the shares in `runtimes.budget`".to_owned()
        } else {
            format!("Raise `runtimes.budget.{}`", runtime.as_str())
        };
        format!(
            "{who} has no room: one instance takes {} CPUs and {} GB of memory, more than its share of this machine. \
             {remedy}, or lower the size in `{size}`; its jobs wait",
            pool.shape.cpu, pool.shape.memory_gb
        )
    }
}

#[cfg(test)]
mod tests;
