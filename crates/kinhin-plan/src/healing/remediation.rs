//! The repairs: a closed list. `Remediation.swift`.

use serde::{Deserialize, Serialize};

use super::raw::raw_enum;

raw_enum! {
    /// A repair kinhin knows.
    pub enum RemediationKind {
        /// Remove what is left of an instance.
        RecycleInstance = "recycle_instance",
        /// Attach an account now instead of after its wait.
        RetryForgeAttach = "retry_forge_attach",
        /// Shrink the toolchain cache by its policy.
        PruneToolchainCache = "prune_toolchain_cache",
        /// Shrink Tart's cache by `tart_cache:`.
        PruneTartCache = "prune_tart_cache",
        /// Start Apple's container system.
        StartContainerSystem = "start_container_system",
        /// Delete images that nothing uses.
        PruneImages = "prune_images",
        /// Install a missing runtime.
        RepairRuntime = "repair_runtime",
        /// Reinstall or roll back Tart.
        RepairTart = "repair_tart",
        /// Store a new token. kinhin never does this by itself.
        ReplaceToken = "replace_token",
        /// Prepare an image.
        PrepareImage = "prepare_image",
        /// Remove an instance by hand.
        InspectInstance = "inspect_instance",
        /// Any other step of the setup.
        ReviewSetup = "review_setup",
        /// Build an image again from its registry source as it is now.
        UpdateImage = "update_image",
        /// Remove the instances an idle fleet can spare. Does nothing while the fleet has work.
        ReclaimIdleInstances = "reclaim_idle_instances",
    }
}

raw_enum! {
    /// Who may start a repair.
    pub enum Tier {
        /// kinhin itself, unless `healing.auto` is `none`.
        Automatic = "automatic",
        /// kinhin, once the user approved it: it is slow or cannot be undone.
        Approval = "approval",
        /// Only the user can do it. kinhin says how.
        Manual = "manual",
    }
}

impl RemediationKind {
    /// Who may start it. Nothing else decides that, so no rule and no model can make a repair run by itself that must
    /// not.
    #[must_use]
    pub const fn tier(self) -> Tier {
        match self {
            Self::RecycleInstance
            | Self::RetryForgeAttach
            | Self::PruneToolchainCache
            | Self::PruneTartCache
            | Self::StartContainerSystem
            | Self::ReclaimIdleInstances => Tier::Automatic,
            Self::PruneImages | Self::RepairRuntime | Self::RepairTart | Self::UpdateImage => Tier::Approval,
            Self::ReplaceToken | Self::PrepareImage | Self::InspectInstance | Self::ReviewSetup => Tier::Manual,
        }
    }
}

/// One repair, and what it is for.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Remediation {
    /// The repair.
    pub kind: RemediationKind,
    /// The instance, account, runtime, image or setup step it acts on.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub subject: Option<String>,
}

impl Remediation {
    /// `kind`, for `subject` if it needs one.
    #[must_use]
    pub const fn new(kind: RemediationKind, subject: Option<String>) -> Self {
        Self { kind, subject }
    }

    /// One line for the log, the journal and the CLI.
    #[must_use]
    pub fn summary(&self) -> String {
        let or = |fallback: &'static str| self.subject.as_deref().unwrap_or(fallback);
        let target = self.subject.as_ref().map(|subject| format!(" {subject}"));
        let target = target.unwrap_or_default();
        match self.kind {
            RemediationKind::RecycleInstance => format!("recycle instance{target}"),
            RemediationKind::RetryForgeAttach => format!("re-attach account{target}"),
            RemediationKind::PruneToolchainCache => "prune the toolchain cache".to_owned(),
            RemediationKind::PruneTartCache => "prune Tart's OCI cache".to_owned(),
            RemediationKind::StartContainerSystem => "start the container system".to_owned(),
            RemediationKind::PruneImages => "prune unused images".to_owned(),
            RemediationKind::RepairRuntime => format!("install {}", or("the runtime")),
            RemediationKind::RepairTart => "repair tart".to_owned(),
            RemediationKind::ReplaceToken => format!("replace the token of {}", or("the account")),
            RemediationKind::PrepareImage => "prepare the runner image".to_owned(),
            RemediationKind::InspectInstance => format!("remove instance{target} by hand"),
            RemediationKind::ReviewSetup => format!("fix setup step{target}"),
            RemediationKind::UpdateImage => format!("update image{target} to the latest version"),
            RemediationKind::ReclaimIdleInstances => "reclaim idle instances (only if the fleet is idle)".to_owned(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn each_repair_says_what_it_does_and_who_may_start_it() {
        let table = [
            ("recycle instance x", "recycle instance", "automatic"),
            ("re-attach account x", "re-attach account", "automatic"),
            ("prune the toolchain cache", "prune the toolchain cache", "automatic"),
            ("prune Tart's OCI cache", "prune Tart's OCI cache", "automatic"),
            ("start the container system", "start the container system", "automatic"),
            ("prune unused images", "prune unused images", "approval"),
            ("install x", "install the runtime", "approval"),
            ("repair tart", "repair tart", "approval"),
            ("replace the token of x", "replace the token of the account", "manual"),
            ("prepare the runner image", "prepare the runner image", "manual"),
            ("remove instance x by hand", "remove instance by hand", "manual"),
            ("fix setup step x", "fix setup step", "manual"),
            (
                "update image x to the latest version",
                "update image to the latest version",
                "approval",
            ),
            (
                "reclaim idle instances (only if the fleet is idle)",
                "reclaim idle instances (only if the fleet is idle)",
                "automatic",
            ),
        ];
        assert_eq!(table.len(), RemediationKind::ALL.len());
        for (kind, (with, without, tier)) in RemediationKind::ALL.iter().zip(table) {
            assert_eq!(Remediation::new(*kind, Some("x".to_owned())).summary(), with);
            assert_eq!(Remediation::new(*kind, None).summary(), without);
            assert_eq!(kind.tier().as_str(), tier);
        }
    }
}
