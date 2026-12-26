//! The rules: which repairs answer a problem, in the order to try them, and which ones a model may choose from.
//! `HealingPlaybook.swift`.

use std::collections::BTreeSet;

use kinhin_domain::RuntimeId;

use super::remediation::{Remediation, RemediationKind as Kind, Tier};
use super::signal::{Evidence, Signal, SignalKind};

/// What the rules have to know about the machine, the config and this version of kinhin.
#[derive(Clone, Debug)]
pub struct Abilities {
    /// The repairs the config or the machine rules out, such as the reclaim with `healing.idle_reclaim: off`. They are
    /// never proposed.
    pub ruled_out: BTreeSet<Kind>,
    /// Whether kinhin can install Docker. On Linux that needs `sudo`, so the user has to do it.
    pub installs_docker: bool,
    /// Whether this version of kinhin can carry a repair out. When it cannot, the user is told so.
    pub can: fn(&Remediation) -> bool,
}

impl Abilities {
    pub(super) fn can(&self, fix: &Remediation) -> bool {
        fix.kind.tier() == Tier::Manual || (self.can)(fix)
    }

    fn allowed(&self, mut fixes: Vec<Remediation>) -> Vec<Remediation> {
        fixes.retain(|fix| !self.ruled_out.contains(&fix.kind));
        fixes
    }

    fn docker_install(&self) -> Remediation {
        if self.installs_docker {
            install(RuntimeId::Docker)
        } else {
            Remediation::new(Kind::ReviewSetup, Some("install_docker".to_owned()))
        }
    }
}

/// The repairs for `signal`, the first one to try first. None when no rule answers it.
#[must_use]
pub fn remediations(signal: &Signal, abilities: &Abilities) -> Vec<Remediation> {
    let same = |kind| vec![Remediation::new(kind, signal.subject.clone())];
    let fixes = match signal.kind {
        SignalKind::InstanceGone => same(Kind::RecycleInstance),
        SignalKind::TeardownStuck => same(Kind::InspectInstance),
        SignalKind::DiskPressure => disk_pressure(),
        SignalKind::SpawnFailures => spawn_failures(signal, abilities),
        SignalKind::AccountDetached if signal.evidence == Some(Evidence::AuthRejected) => same(Kind::ReplaceToken),
        SignalKind::AccountDetached => same(Kind::RetryForgeAttach),
        SignalKind::Credentials => same(Kind::ReplaceToken),
        SignalKind::QueueUnreadable | SignalKind::ReconcileFailing => Vec::new(),
        SignalKind::SetupCheck => setup(signal, abilities).into_iter().collect(),
        SignalKind::ImageStale => same(Kind::UpdateImage),
        // The reclaim records what triggered it.
        SignalKind::HostPressure => same(Kind::ReclaimIdleInstances),
        SignalKind::FleetIdle => vec![plain(Kind::ReclaimIdleInstances)],
    };
    abilities.allowed(fixes)
}

/// The repairs a model may choose from for `signal`. It may also choose none.
#[must_use]
pub fn candidates(signal: &Signal, abilities: &Abilities) -> Vec<Remediation> {
    let same = |kind| vec![Remediation::new(kind, signal.subject.clone())];
    let fixes = match signal.kind {
        SignalKind::InstanceGone => same(Kind::RecycleInstance),
        SignalKind::SpawnFailures => {
            let runtime = signal.subject.as_deref().and_then(RuntimeId::from_raw);
            runtime.map_or_else(Vec::new, |runtime| spawn_candidates(runtime, abilities))
        }
        SignalKind::AccountDetached | SignalKind::QueueUnreadable => same(Kind::RetryForgeAttach),
        SignalKind::DiskPressure | SignalKind::ReconcileFailing => disk_pressure(),
        // Each of these has one answer, so there is nothing to choose.
        SignalKind::Credentials
        | SignalKind::SetupCheck
        | SignalKind::TeardownStuck
        | SignalKind::ImageStale
        | SignalKind::HostPressure
        | SignalKind::FleetIdle => Vec::new(),
    };
    abilities.allowed(fixes)
}

/// The seconds a problem has to last before anything is done about it. A forge that fails once usually answers the next
/// time.
#[must_use]
pub const fn minimum_age(kind: SignalKind) -> u32 {
    match kind {
        SignalKind::AccountDetached => 60,
        SignalKind::QueueUnreadable | SignalKind::ReconcileFailing => 120,
        SignalKind::TeardownStuck => 600,
        // Pressure and idleness are only reported once they have lasted.
        SignalKind::InstanceGone
        | SignalKind::DiskPressure
        | SignalKind::SpawnFailures
        | SignalKind::Credentials
        | SignalKind::SetupCheck
        | SignalKind::ImageStale
        | SignalKind::HostPressure
        | SignalKind::FleetIdle => 0,
    }
}

/// What the user should do about `signal` when only they can do `fix`.
#[must_use]
pub fn instructions(fix: &Remediation, signal: &Signal) -> String {
    let detail = &signal.detail;
    let subject = fix.subject.as_deref();
    match fix.kind {
        Kind::ReplaceToken => {
            let account = subject.map(|account| format!(" --account {account}"));
            let account = account.unwrap_or_default();
            format!("{detail} — store a new token with `kinhin auth set{account}`")
        }
        Kind::PrepareImage => {
            // The subject is the check that failed.
            match subject {
                Some("docker-image") => format!("{detail} — prepare it with `kinhin image prepare --docker`"),
                Some("container-image") => format!("{detail} — prepare it with `kinhin image prepare --container`"),
                _ => format!("{detail} — prepare it with `kinhin image prepare`"),
            }
        }
        Kind::InspectInstance => {
            let instance = subject.unwrap_or("the instance");
            format!(
                "{detail} — kinhin cannot remove {instance}; delete it with its runtime (`tart delete`, `docker rm -f` \
                 or `container delete`), then `kinhin cleanup --vms`"
            )
        }
        Kind::ReviewSetup if subject == Some("install_docker") => {
            format!("{detail} — run `kinhin setup repair docker` in a terminal (it needs sudo)")
        }
        Kind::ReviewSetup => format!("{detail} — run `kinhin setup status` and use the fix it lists"),
        _ => format!("{detail} — {}", fix.summary()),
    }
}

const fn plain(kind: Kind) -> Remediation {
    Remediation::new(kind, None)
}

fn install(runtime: RuntimeId) -> Remediation {
    Remediation::new(Kind::RepairRuntime, Some(runtime.as_str().to_owned()))
}

/// The caches first: what they lose is downloaded again.
fn disk_pressure() -> Vec<Remediation> {
    vec![
        plain(Kind::PruneToolchainCache),
        plain(Kind::PruneTartCache),
        plain(Kind::PruneImages),
    ]
}

fn spawn_failures(signal: &Signal, abilities: &Abilities) -> Vec<Remediation> {
    let is_docker = signal.subject.as_deref() == Some(RuntimeId::Docker.as_str());
    match signal.evidence {
        Some(Evidence::RuntimeMissing) if is_docker => vec![abilities.docker_install()],
        Some(Evidence::RuntimeMissing) if signal.subject.as_deref() == Some(RuntimeId::HyperV.as_str()) => Vec::new(),
        Some(Evidence::RuntimeMissing) => vec![Remediation::new(Kind::RepairRuntime, signal.subject.clone())],
        Some(Evidence::ContainerSystemStopped) => vec![plain(Kind::StartContainerSystem)],
        Some(Evidence::TartKilledOnLaunch | Evidence::TartBroken) => vec![plain(Kind::RepairTart)],
        _ => Vec::new(),
    }
}

fn spawn_candidates(runtime: RuntimeId, abilities: &Abilities) -> Vec<Remediation> {
    let special = match runtime {
        RuntimeId::Docker if !abilities.installs_docker => Vec::new(),
        // It is a part of Windows, which only the user turns on.
        RuntimeId::HyperV => Vec::new(),
        RuntimeId::Docker | RuntimeId::Host => vec![install(runtime)],
        RuntimeId::AppleContainer => vec![install(runtime), plain(Kind::StartContainerSystem)],
        RuntimeId::Tart => vec![install(runtime), plain(Kind::RepairTart)],
    };
    special.into_iter().chain([plain(Kind::PruneImages)]).collect()
}

/// The checks of the setup, by the stable name of the fix they suggest.
fn setup(signal: &Signal, abilities: &Abilities) -> Option<Remediation> {
    let action = signal.setup_action.as_deref()?;
    Some(match action {
        "start_container_system" => plain(Kind::StartContainerSystem),
        "install_tart" => install(RuntimeId::Tart),
        "reinstall_tart" | "rollback_tart" => plain(Kind::RepairTart),
        "install_docker" => abilities.docker_install(),
        "install_container_cli" => install(RuntimeId::AppleContainer),
        "install_host_agent" => install(RuntimeId::Host),
        "enter_account_token" | "replace_account_token" => {
            let account = signal.subject.as_deref();
            let account = account.map(|check| check.strip_prefix("account-token-").unwrap_or(check));
            Remediation::new(Kind::ReplaceToken, account.map(str::to_owned))
        }
        "prepare_image" | "prepare_container_image" | "prepare_docker_image" => {
            Remediation::new(Kind::PrepareImage, signal.subject.clone())
        }
        other => Remediation::new(Kind::ReviewSetup, Some(other.to_owned())),
    })
}

#[cfg(test)]
mod tests;
