//! A changed config file. `Daemon.reload` and `FleetEngine.handOver`.

use std::sync::Arc;

use kinhin_config::{Config, Fleet as FleetSection};
use kinhin_fleet::Engine;

use super::{Fleet, Launch, Service};
use crate::workshop::Built;
use crate::{DRAIN_LEASE, Refusal};

impl Service {
    /// Puts an engine for the config file as it is now in the place of the current one. When the file is wrong, or the new
    /// engine reaches no forge, the current one goes on as it was.
    pub(super) async fn reload(&self) -> Result<(), Refusal> {
        let failed = |why: &dyn std::fmt::Display| Refusal::new(format!("reload failed: {why}"));
        let Fleet::Present(old) = self.fleet() else {
            let setup = self.set_up(Launch::AsConfigured).await;
            return setup.map_err(|error| failed(&error));
        };
        let new = self.workshop.engine().await.map_err(|error| failed(&error))?;
        if needs_no_new_engine(&old.config, &new.config) {
            let current = Built {
                config: new.config,
                ..(*old).clone()
            };
            *self.lock() = Fleet::Present(Arc::new(current));
            return Ok(());
        }
        let status = old.engine.status();
        if status.running {
            self.hand_over(&old, &new).await.map_err(|why| {
                let text = format!("rebuild did not start: {why} — keeping the previous engine");
                self.log().error("daemon", &text);
                Refusal::new(format!("restart failed: {why}"))
            })?;
        }
        *self.lock() = Fleet::Present(Arc::new(new));
        let text = format!(
            "config change required a restart — engine rebuilt (running: {}, paused: {})",
            status.running,
            status.running && status.paused
        );
        self.log().info("daemon", &text);
        Ok(())
    }

    /// Lets the engine of `new` take over the running fleet of `old`. On failure `old` runs again.
    async fn hand_over(&self, old: &Built, new: &Built) -> Result<(), String> {
        // Before anything is stopped: a config whose forges all refuse it must not end a fleet that works.
        reaches_a_forge(new).await?;
        let status = old.engine.status();
        if status.paused {
            new.engine.pause();
        }
        if status.draining {
            new.engine.drain(DRAIN_LEASE);
        }
        old.engine.detach().await;
        if let Err(error) = new.engine.start().await {
            restart(&old.engine).await;
            return Err(error.to_string());
        }
        Ok(())
    }
}

/// The old engine worked a moment ago. If it does not start now, its status says why.
async fn restart(engine: &Arc<Engine>) {
    drop(engine.start().await);
}

/// Connects the accounts until one answers.
async fn reaches_a_forge(built: &Built) -> Result<(), String> {
    let settings = &built.parts.settings;
    let mut why = String::new();
    for account in settings.accounts() {
        match built.parts.connector.connect(account, settings, None).await {
            Ok(_) => return Ok(()),
            Err(error) => why = format!("account '{}': {error}", account.account.name),
        }
    }
    Err(why)
}

/// Whether `new` asks the engine for what `old` did. `autostart:` only matters when a daemon starts.
fn needs_no_new_engine(old: &Config, new: &Config) -> bool {
    let fleet = FleetSection {
        autostart: old.fleet.autostart,
        ..new.fleet.clone()
    };
    let new = Config { fleet, ..new.clone() };
    *old == new
}
