//! What the fleet has for the jobs that Kinhin Relay sends. `relayFleetFacts` in `FleetEngine+Relay.swift`.

use std::collections::BTreeMap;

use kinhin_domain::RuntimeId;
use kinhin_forges::relay::PoolFacts;

use super::Settings;

impl Settings {
    /// The runtimes that can have its jobs, and how many at most. Which of a runtime's pools a job gets is the one for jobs
    /// that ask for nothing.
    pub(crate) fn relay_pools(&self) -> BTreeMap<RuntimeId, PoolFacts> {
        let size = |size: i64| u32::try_from(size).unwrap_or(0);
        let facts = |runtime: RuntimeId| {
            let cap = self.shares.caps.get(&runtime).copied().unwrap_or(i64::MAX);
            let slots = usize::try_from(self.bounds.capacity.min(cap)).unwrap_or(0);
            let pool = self.pools.taking(runtime, &[]);
            pool.map(|pool| {
                let facts = PoolFacts {
                    slots,
                    room: slots,
                    cpus: size(pool.shape.cpu),
                    memory_mb: size(pool.shape.memory_gb).saturating_mul(1024),
                };
                (runtime, facts)
            })
        };
        self.pools.runtimes().filter_map(facts).collect()
    }

    /// Whether the account `name` can have jobs of Gitea and GitLab servers, whose runners have no sandbox.
    pub(crate) fn relays_other_forges(&self, name: &str) -> bool {
        self.account(name)
            .is_some_and(|account| !self.is_sandboxed(account.isolation))
    }
}

#[cfg(test)]
mod tests {
    use kinhin_core::host::HostResources;
    use kinhin_domain::{HostArch, HostOs, IsolationMode, Timestamp, VmPhase, VmRecord};

    use super::*;
    use crate::refusals::OneJob;
    use crate::settings::Systems;
    use crate::settings::tests::{config, settings_of};

    /// An account on a server in the local network, which its runners never talk to.
    const RELAY: &str =
        "{name: relay, forge: kinhin-relay, scope: m-1, instance: 'http://10.0.0.7:8787', allow_insecure_http: true}";
    const GITHUB: &str = "{name: hub, forge: github, scope: acme/api}";

    const fn mac() -> HostResources {
        HostResources {
            logical_cores: 32,
            memory_gb: 128,
            free_disk_gb: 1_000,
            arch: HostArch::Arm64,
        }
    }

    #[test]
    fn relay_gets_the_pools_for_any_job() {
        let settings = settings_of(RELAY, "max_runners: 3");
        let expected = PoolFacts {
            slots: 3,
            room: 3,
            cpus: 2,
            memory_mb: 4 << 10,
        };
        assert_eq!(settings.relay_pools(), BTreeMap::from([(RuntimeId::Docker, expected)]));
        let capped = settings_of(RELAY, "max_runners: 9\nruntimes: {default: docker}");
        assert!(capped.relay_pools()[&RuntimeId::Docker].slots <= 9);
    }

    #[test]
    fn strict_runs_its_jobs_whatever_server_sends_them() {
        let settings = settings_of(RELAY, "");
        let account = settings.account("relay").unwrap();
        assert_eq!(
            (account.isolation, account.private_server.as_deref()),
            (IsolationMode::Strict, None)
        );
        assert!(!settings.refusals(|_| OneJob::Held).refuse("relay", RuntimeId::Docker));
    }

    #[test]
    fn a_sandbox_leaves_only_the_jobs_of_github() {
        for (more, expected) in [
            ("", true),
            ("isolation: shared", true),
            // A strict instance has no sandbox, whatever the setting says.
            ("runner_sandbox: true", true),
            ("runner_sandbox: true\nisolation: shared", false),
        ] {
            assert_eq!(
                settings_of(RELAY, more).relays_other_forges("relay"),
                expected,
                "{more}"
            );
        }
        assert!(!settings_of(RELAY, "").relays_other_forges("hub"));
    }

    #[test]
    fn a_job_of_relay_has_its_instance_alone() {
        for (accounts, runners) in [(GITHUB.to_owned(), 2), (format!("{GITHUB}, {RELAY}"), 1)] {
            let settings = settings_of(&accounts, "isolation: shared\nrunners_per_vm: 2");
            assert_eq!(settings.density.on(RuntimeId::Docker, None), runners, "{accounts}");
        }
    }

    #[test]
    fn a_vm_for_relay_never_reaches_the_local_network() {
        let text = format!(
            "accounts: [{RELAY}, {GITHUB}]\nruntimes: {{default: tart}}\nimage: base\nmax_runners: 2\nisolation: none"
        );
        let settings = Settings::on(HostOs::MacOs, &config(&text, HostOs::MacOs), &mac()).unwrap();
        for (name, is_cut_off) in [("relay", true), ("hub", false)] {
            let created = Timestamp::from_unix_seconds(1_797_000_000.0).unwrap();
            let mut record = VmRecord::new("kinhin-1", VmPhase::Cloning, created);
            let pool = settings.pools.of(RuntimeId::Tart, None);
            settings.stamp(
                &mut record,
                Some(pool),
                settings.account(name).unwrap(),
                &Systems::default(),
            );
            assert_eq!(record.softnet, Some(is_cut_off), "{name}");
        }
    }
}
