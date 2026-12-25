//! What to change when not one instance of a pool fits.

use kinhin_domain::RuntimeId;

use super::{Pool, Settings};

impl Settings {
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
