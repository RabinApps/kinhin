//! How many runners an instance gets. `StrictSharing.swift`, and `runnersPerInstance` and `jobSlots` of
//! `FleetEngine+Isolation.swift`.

use std::collections::BTreeMap;

use kinhin_config::Config;
use kinhin_domain::{HostOs, IsolationMode, RuntimeId};
use kinhin_plan::scale::Bounds;

use super::AccountSettings;

/// `runners_per_vm`, and where `strict` holds it at one: everywhere but in a macOS VM, the only place where runners can be
/// kept apart.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Density {
    most: i64,
    /// Whether some runner must be strict. The plan counts with one figure for each runtime, so then it holds for the
    /// others too.
    is_strict: bool,
    /// The image of the VMs that several strict runners share if it is one of macOS.
    vm_image: Option<String>,
}

impl Density {
    pub(super) fn new(config: &Config, accounts: &[AccountSettings], has_vms: bool) -> Self {
        let is_strict = accounts
            .iter()
            .any(|account| account.isolation == IsolationMode::Strict);
        // Any runner could get a VM that is shared.
        let is_held = is_strict && accounts.iter().any(|account| !account.account.can_share_strict_vm());
        let most = if is_held { 1 } else { config.fleet.runners_per_vm.max(1) };
        let is_asked = has_vms && config.shares_strict_vms();
        Self {
            most,
            is_strict,
            vm_image: is_asked.then(|| config.image.name.clone()),
        }
    }

    /// The most runners any instance gets.
    pub(crate) const fn most(&self) -> i64 {
        self.most
    }

    /// The image whose system decides how many runners a strict VM gets, if it does.
    pub(crate) fn vm_image(&self) -> Option<&str> {
        self.vm_image.as_deref()
    }

    /// How many runners a new instance on `runtime` gets, where the VMs run `guest`. One that is not known gets one.
    pub(crate) fn on(&self, runtime: RuntimeId, guest: Option<HostOs>) -> i64 {
        let is_shared = self.vm_image.is_some() && runtime == RuntimeId::Tart && guest == Some(HostOs::MacOs);
        if self.is_strict && !is_shared { 1 } else { self.most }
    }

    /// Whether a strict VM with `runners` may get jobs, where the VMs run `guest`. It may be from a time when more were
    /// allowed.
    pub(crate) fn allows(&self, runners: i64, guest: Option<HostOs>) -> bool {
        runners <= self.most && (runners <= 1 || guest != Some(HostOs::Linux))
    }

    /// How many jobs run at once when there are as many instances as `bounds` and the `caps` of each runtime allow, with
    /// as many VMs as possible.
    pub(crate) fn job_capacity(&self, bounds: Bounds, caps: &BTreeMap<RuntimeId, i64>, guest: Option<HostOs>) -> i64 {
        if !self.is_strict {
            return bounds.job_capacity(self.most);
        }
        let instances = bounds.job_capacity(1);
        let vms = caps.get(&RuntimeId::Tart).map_or(instances, |cap| instances.min(*cap));
        instances + vms * (self.on(RuntimeId::Tart, guest) - 1)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::settings::Settings;
    use crate::settings::tests::config;
    use kinhin_core::host::HostResources;
    use kinhin_domain::HostArch;

    const TART: &str = "runtimes: {default: tart}\nimage: base\nmax_runners: 4\nrunners_per_vm: 3\nvm: {cpu: 2}\n";
    const MAC: Option<HostOs> = Some(HostOs::MacOs);
    const LINUX: Option<HostOs> = Some(HostOs::Linux);

    fn density(accounts: &str, more: &str) -> (Density, impl Fn(Option<HostOs>) -> i64 + use<>) {
        let config = config(&format!("accounts: [{accounts}]\n{more}"), HostOs::MacOs);
        let host = HostResources {
            logical_cores: 32,
            memory_gb: 128,
            free_disk_gb: 1_000,
            arch: HostArch::Arm64,
        };
        let settings = Settings::on(HostOs::MacOs, &config, &host).unwrap();
        let density = settings.density.clone();
        let capacity = move |guest| settings.job_capacity(guest);
        (density, capacity)
    }

    fn account(name: &str, forge: &str) -> String {
        format!("{{name: {name}, forge: {forge}, scope: acme/{name}, instance: 'https://{name}.example.com'}}")
    }

    /// `testOnlyAMacOSTartVMIsShared`, `testAnImageNobodyAskedAboutGetsOneRunner`
    #[test]
    fn several_strict_runners_share_a_macos_vm_and_nothing_else() {
        let (density, capacity) = density(&account("a", "gitea"), TART);
        assert_eq!((density.most(), density.vm_image()), (3, Some("base")));
        for (runtime, guest, runners) in [
            (RuntimeId::Tart, MAC, 3),
            (RuntimeId::Tart, LINUX, 1),
            (RuntimeId::Tart, None, 1),
            (RuntimeId::AppleContainer, MAC, 1),
            (RuntimeId::Docker, MAC, 1),
            (RuntimeId::Host, MAC, 1),
        ] {
            assert_eq!(density.on(runtime, guest), runners, "{runtime:?} {guest:?}");
        }
        // Two VMs of macOS at most.
        assert_eq!([capacity(MAC), capacity(LINUX), capacity(None)], [6, 2, 2]);
    }

    /// `testRunnersPerVMDecidesInEveryMode`, `testAnAccountThatCannotShareAStrictGuestHoldsTheWholeFleetAtOne`
    #[test]
    fn a_fleet_shares_no_strict_vm_where_an_account_cannot() {
        let shared = format!("{TART}isolation: shared");
        let linux = format!("{TART}base_image: 'ghcr.io/cirruslabs/ubuntu:latest'");
        let mixed = format!("{}, {}", account("a", "gitea"), account("b", "gitlab"));
        for (accounts, more, runners, image, jobs) in [
            (account("a", "gitea"), &*shared, 3, None, 6),
            (account("a", "gitea"), &linux, 1, None, 4),
            (account("a", "forgejo"), TART, 3, Some("base"), 6),
            (account("a", "gitlab"), TART, 1, None, 2),
            (mixed, TART, 1, None, 2),
        ] {
            let (density, capacity) = density(&accounts, more);
            assert_eq!(density.on(RuntimeId::Tart, MAC), runners, "{accounts} {more}");
            assert_eq!(density.vm_image(), image, "{accounts} {more}");
            assert_eq!(capacity(MAC), jobs, "{accounts} {more}");
        }
    }

    /// `testASharedLinuxVMIsRetiredUnderStrict`, `testAnInstanceBuiltWithMoreRunnersThanTheKeyNowAllowsIsRetired`
    #[test]
    fn a_vm_with_too_many_runners_gets_no_more_jobs() {
        let (density, _) = density(&account("a", "gitea"), TART);
        for (runners, guest, is_allowed) in [
            (3, MAC, true),
            (4, MAC, false),
            (2, LINUX, false),
            (1, LINUX, true),
            // Nobody could tell for a moment, which is no reason to remove what works.
            (3, None, true),
        ] {
            assert_eq!(density.allows(runners, guest), is_allowed, "{runners} {guest:?}");
        }
    }
}
