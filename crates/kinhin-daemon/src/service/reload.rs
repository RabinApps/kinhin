//! A changed config file. `Daemon.reload` and `FleetEngine.handOver`.

use std::collections::BTreeMap;
use std::sync::Arc;

use kinhin_config::{Config, Fleet as FleetSection, Telemetry};
use kinhin_domain::{VmRecord, counted};
use kinhin_fleet::Engine;
use kinhin_schema::rpc::{ConfigEditReply, ConfigEditReplyOutcome};
use tokio::task::spawn_blocking;

use super::{FileNote, Fleet, Launch, Service};
use crate::workshop::{Built, Gap};
use crate::{Answer, ConfigChange, DRAIN_LEASE, Refusal, SetupError};

impl Service {
    /// Changes the config file, and reads it again as Swift's app does after an edit. A file that is saved but that the
    /// engine refuses stays: the answer says why it is not in use.
    pub(super) async fn edit_config(&self, revision: String, change: ConfigChange) -> Result<Answer, Refusal> {
        let workshop = self.workshop.clone();
        let work = spawn_blocking(move || {
            let outcome = workshop.change_config(&revision, &change);
            let outcome = outcome.map_err(|error| Refusal::new(workshop.without_secrets(&error.to_string(), None)))?;
            Ok::<_, Refusal>((outcome, workshop.config_reply()))
        });
        let (outcome, config) = work.await.unwrap_or_else(|error| Err(error.into()))?;
        let is_saved = outcome == ConfigEditReplyOutcome::Saved;
        let reloaded = if is_saved { self.reload().await } else { Ok(()) };
        let problem = reloaded
            .err()
            .map(|why| self.workshop.without_secrets(why.reason(), None));
        Answer::with(&ConfigEditReply {
            config,
            outcome,
            reload_problem: problem,
        })
    }

    /// Puts an engine for the config file as it is now in the place of the current one. When the file is wrong, or the new
    /// engine reaches no forge, the current one goes on as it was. Only one that is stopped goes when there is no file at all.
    pub(super) async fn reload(&self) -> Result<(), Refusal> {
        let failed = |why: &dyn std::fmt::Display| Refusal::new(format!("reload failed: {why}"));
        let Fleet::Present(old) = self.fleet() else {
            let setup = self.set_up(Launch::AsConfigured).await;
            // How the start went is in the status.
            return setup.map(drop).map_err(|error| failed(&error));
        };
        // Before the file is loaded: if it changes meanwhile, this says nothing about the new one.
        let revision = self.config_revision().await;
        let replaced = self.replace(&old).await;
        let mut notes = self.notes();
        notes.refused = None;
        match &replaced {
            Ok(()) => notes.used = revision,
            Err(why) => {
                let problem = Some(why.reason().to_owned());
                notes.refused = revision.map(|revision| FileNote { revision, problem });
            }
        }
        drop(notes);
        replaced
    }

    async fn replace(&self, old: &Built) -> Result<(), Refusal> {
        let new = match self.workshop.engine().await {
            Ok(new) => new,
            Err(error) => {
                // Nothing is left to go on with, as after a reset. The engine would only keep the old tokens and files.
                if matches!(error, SetupError::NoConfig(_)) && !old.engine.status().running {
                    *self.lock() = Fleet::Missing(Gap::from(&error));
                    let text = "the config is gone and the fleet is stopped; waiting for a new setup";
                    self.log().info("daemon", text);
                    self.telemetry.apply(&Telemetry::default()).await;
                }
                return Err(Refusal::new(format!("reload failed: {error}")));
            }
        };
        let wanted = new.config.telemetry.clone();
        let status = old.engine.status();
        if needs_no_new_engine(&old.config, &new.config) {
            let current = Built {
                config: new.config,
                ..old.clone()
            };
            *self.lock() = Fleet::Present(Arc::new(current));
            self.telemetry.apply(&wanted).await;
            if status.start_retry_at.is_some() {
                // What kept the fleet from its start may be what was changed.
                old.engine.poll_now();
            }
            return Ok(());
        }
        if status.running || status.start_retry_at.is_some() {
            keeps_every_instance(&status.records, &old.config, &new.config)?;
        }
        if status.start_retry_at.is_some() {
            // No more attempts with the old config. Nothing runs that a new one could end, so it is taken in any case.
            old.engine.detach().await;
        }
        if status.running {
            self.hand_over(old, &new).await.map_err(|why| {
                let text = format!("rebuild did not start: {why} — keeping the previous engine");
                self.log().error("daemon", &text);
                Refusal::new(format!("restart failed: {why}"))
            })?;
        }
        let engine = Arc::clone(&new.engine);
        *self.lock() = Fleet::Present(Arc::new(new));
        self.telemetry.apply(&wanted).await;
        let text = format!(
            "config change required a restart — engine rebuilt (running: {}, paused: {})",
            status.running,
            status.running && status.paused
        );
        self.log().info("daemon", &text);
        if status.start_retry_at.is_some() {
            // How it went is in the status.
            drop(self.start_engine(&engine).await);
        }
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

/// Refuses a config without an account that still has instances, or with that account on another server or scope: the new
/// engine could not follow their jobs and would remove them. A reload never ends a job.
fn keeps_every_instance(records: &[VmRecord], old: &Config, new: &Config) -> Result<(), Refusal> {
    let place = |config: &Config, name: &str| {
        let mut accounts = config.accounts.iter();
        let account = accounts.find(|account| account.name.as_str() == name)?;
        Some((account.forge, account.scope.clone(), account.instance.clone()))
    };
    let is_left =
        |account: &str| place(new, account).is_none_or(|new| place(old, account).is_some_and(|old| old != new));
    let mut left = BTreeMap::<&str, usize>::new();
    for record in records.iter().filter(|record| record.phase.is_active()) {
        // One that lost its record can run a job of any account, and only that account's forge can tell.
        let (account, is_left) = record.platform.as_deref().map_or_else(
            || {
                let is_any_left = old.accounts.iter().any(|account| is_left(account.name.as_str()));
                ("account not known yet", is_any_left)
            },
            |account| (account, is_left(account)),
        );
        if is_left {
            *left.entry(account).or_default() += 1;
        }
    }
    if left.is_empty() {
        return Ok(());
    }
    let left: Vec<_> = left
        .into_iter()
        .map(|(account, count)| format!("{account} ({})", counted(count, "instance", "instances")))
        .collect();
    Err(Refusal::new(format!(
        "not reloaded: the new config removes or moves an account that still has runners: {}. They and their jobs go on with \
         the old config. Reload again when they are gone, or stop the fleet first",
        left.join(", ")
    )))
}

/// The old engine worked a moment ago. If it does not start now, its status says why.
async fn restart(engine: &Arc<Engine>) {
    drop(engine.start_or_keep_trying().await);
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

/// Whether `new` asks the engine for what `old` did. `autostart:` only matters when a daemon starts, and `alerts:`,
/// `tasks:` and `telemetry:` are looked at outside the engine.
fn needs_no_new_engine(old: &Config, new: &Config) -> bool {
    let fleet = FleetSection {
        autostart: old.fleet.autostart,
        ..new.fleet.clone()
    };
    let new = Config {
        fleet,
        alerts: old.alerts.clone(),
        tasks: old.tasks.clone(),
        telemetry: old.telemetry.clone(),
        ..new.clone()
    };
    *old == new
}
