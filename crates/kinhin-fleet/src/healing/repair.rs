//! Carrying a repair out. `perform` in `FleetEngine+Healing.swift`.

use std::collections::BTreeSet;
use std::sync::Arc;

use futures_util::future::OptionFuture;
use kinhin_config::IdleReclaim;
use kinhin_domain::RuntimeId;
use kinhin_plan::healing::{Abilities, Ending, Order, Remediation, RemediationKind};
use tokio_util::sync::CancellationToken;

use super::Setback;
use crate::fleet::{Fleet, supervised};
use crate::lock::lock;

/// What the user reads about a repair that the end of the engine cut short.
const INTERRUPTED: &str = "interrupted (the engine stopped)";

/// What the user would read about a repair that this engine does not have.
const NOT_POSSIBLE: &str = "this version of kinhin cannot do that yet";

/// The repairs this engine can carry out. Recycling an instance is not among them because the sweep does it by itself and
/// only records it.
#[derive(Clone, Debug, PartialEq, Eq)]
enum Repair {
    /// Try the accounts that are not attached now. Holds the one it is about.
    Attach(String),
    /// Install what runs jobs on the machine itself.
    InstallHostAgent,
    /// Remove the instances an idle fleet can spare.
    Reclaim,
    /// Make an image again, from a newer base. Holds its key.
    UpdateImage(String),
    /// Remove what Tart pulled beyond the bounds of the config.
    PruneTartCache,
    /// Remove the downloads of toolchains beyond the bounds of the config.
    PruneToolchainCache,
}

impl Repair {
    fn of(fix: &Remediation) -> Option<Self> {
        match (fix.kind, fix.subject.as_deref()) {
            (RemediationKind::RetryForgeAttach, Some(account)) => Some(Self::Attach(account.to_owned())),
            (RemediationKind::RepairRuntime, Some(runtime)) if runtime == RuntimeId::Host.as_str() => {
                Some(Self::InstallHostAgent)
            }
            (RemediationKind::ReclaimIdleInstances, _) => Some(Self::Reclaim),
            (RemediationKind::UpdateImage, Some(image)) => Some(Self::UpdateImage(image.to_owned())),
            (RemediationKind::PruneTartCache, _) => Some(Self::PruneTartCache),
            (RemediationKind::PruneToolchainCache, _) => Some(Self::PruneToolchainCache),
            _ => None,
        }
    }
}

impl Fleet {
    /// What the rules may propose.
    pub(super) fn abilities(&self) -> Abilities {
        let mut ruled_out = BTreeSet::new();
        if !self.parts.settings.prunes_toolchain_cache {
            ruled_out.insert(RemediationKind::PruneToolchainCache);
        }
        if !self.parts.settings.has_tart_bounds {
            ruled_out.insert(RemediationKind::PruneTartCache);
        }
        if self.healing().idle_reclaim == IdleReclaim::Off {
            ruled_out.insert(RemediationKind::ReclaimIdleInstances);
        }
        Abilities {
            ruled_out,
            installs_docker: !cfg!(target_os = "linux"),
            can: |fix| Repair::of(fix).is_some(),
        }
    }

    /// Carries `order` out and records how it ended.
    pub(super) async fn carry_out(self: &Arc<Self>, order: Order, run: &CancellationToken) {
        let Order { id, fix } = order;
        let summary = fix.summary();
        self.info("healing", &format!("begins: {summary}"));
        let (fleet, token) = (Arc::clone(self), run.clone());
        let work = Repair::of(&fix).map(|repair| {
            let work = async move { fleet.perform(repair, &token).await };
            supervised(&self.tasks, work)
        });
        // Only what this engine can do is ever proposed, so there is always work.
        let done = OptionFuture::from(work).await;
        let done = done.unwrap_or(Ok(Err(Setback::Failed(NOT_POSSIBLE.to_owned()))));
        let result = done.unwrap_or_else(|panic| Err(Setback::Failed(panic.to_string())));
        let (ending, detail) = match result {
            Ok(detail) => (Ending::Succeeded, detail),
            Err(Setback::Failed(problem)) => (Ending::Failed, problem),
            Err(Setback::Deferred(reason)) => (Ending::Deferred, reason),
        };
        let detail = self.redacted(&detail);
        let text = match ending {
            Ending::Succeeded => format!("{summary}: {detail}"),
            Ending::Failed => format!("{summary} failed: {detail}"),
            Ending::Deferred => format!("{summary} deferred: {detail}"),
        };
        if ending == Ending::Failed {
            self.warn("healing", &text);
        } else {
            self.info("healing", &text);
        }
        // Otherwise the problem would seem to have outlived its repair.
        self.healer.repaired();
        lock(&self.healer.agent).finish(&id, ending, detail.as_str(), self.now.get());
        self.publish_healing();
    }

    async fn perform(self: &Arc<Self>, repair: Repair, run: &CancellationToken) -> Result<String, Setback> {
        match repair {
            Repair::Attach(account) => self.attach_now(&account).await,
            Repair::InstallHostAgent => {
                let install = self.parts.healing.repairs.install_host_agent();
                let installed = run.run_until_cancelled(install).await;
                let installed = installed.unwrap_or_else(|| Err(INTERRUPTED.to_owned()));
                let detail = installed.map_err(Setback::Failed)?;
                // The starts that failed for want of it say nothing any more.
                self.start_worked(RuntimeId::Host);
                self.wake.notify_one();
                Ok(detail)
            }
            Repair::Reclaim => self.reclaim(run).await,
            Repair::UpdateImage(image) => self.update_image(&image, run).await.map_err(Setback::Failed),
            Repair::PruneTartCache => {
                let repairs = &self.parts.healing.repairs;
                repairs.prune_pulled_images(self.now.get(), run).await
            }
            Repair::PruneToolchainCache => {
                let repairs = &self.parts.healing.repairs;
                repairs.prune_toolchain_cache(self.now.get(), run).await
            }
        }
    }

    /// Tries every account that is not attached, without waiting for the next turn.
    async fn attach_now(self: &Arc<Self>, account: &str) -> Result<String, Setback> {
        if self.forge(account).is_some() {
            return Ok(format!("account {account} was attached already; nothing was changed"));
        }
        self.attach_detached().await;
        if self.forge(account).is_none() {
            return Err(Setback::Failed(format!("account {account} is still detached")));
        }
        self.wake.notify_one();
        Ok(format!("re-attached account {account}"))
    }
}
