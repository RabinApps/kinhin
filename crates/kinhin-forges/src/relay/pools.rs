//! What the fleet offers Relay. `RelayPoolMap.swift`.
//!
//! Each pool of the fleet is a pool there, with the runtime's name as its id. For now Relay sends jobs only to the first
//! two pools, so the one that kinhin wants jobs in most comes first, and the machine itself last.

use std::collections::BTreeMap;
use std::thread::available_parallelism;

use kinhin_bootstrap::RunnerVersion;
use kinhin_domain::{HostArch, HostFacts, HostOs, RuntimeId};
use serde::Serialize;

use super::frames::{CAPABILITIES, CLIENT, OTHER_FORGES, PROTOCOL};

/// The pools in the order Relay gets them.
const ORDER: [RuntimeId; 5] = [
    RuntimeId::Tart,
    RuntimeId::AppleContainer,
    RuntimeId::HyperV,
    RuntimeId::Docker,
    RuntimeId::Host,
];

/// One pool of the fleet.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct PoolFacts {
    /// How many jobs it can have at once.
    pub slots: usize,
    /// How many it can have now, those that run included. A job that comes beyond that goes back.
    pub room: usize,
    /// The cores of an instance.
    pub cpus: u32,
    /// The memory of an instance.
    pub memory_mb: u32,
}

/// The disk that instances are on.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Disk {
    /// The free space.
    pub free_mb: u64,
    /// The size.
    pub total_mb: u64,
}

/// What Relay gets to know of the fleet, read again for each message about it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct FleetFacts {
    /// The machine.
    pub host: HostFacts,
    /// Its pools.
    pub pools: BTreeMap<RuntimeId, PoolFacts>,
    /// The version of GitHub's runner that jobs get.
    pub runner_version: String,
    /// Whether its jobs may also come from a Gitea or GitLab server.
    pub takes_other_forges: bool,
    /// The disk, when it can be read.
    pub disk: Option<Disk>,
}

/// The version of GitHub's runner that new images get.
#[must_use]
pub fn runner_version() -> String {
    RunnerVersion::PINNED_GITHUB.as_str().to_owned()
}

/// The first request of a connection.
#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Connect {
    protocol: u32,
    machine_id: String,
    client: Client,
    runner_version: String,
    device: Device,
    pools: Vec<Pool>,
    capabilities: Vec<&'static str>,
}

#[derive(Debug, Serialize)]
struct Client {
    name: &'static str,
    version: String,
}

/// The machine. Its model is left out: on a Mac only an unsafe call or another process tells it.
#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
struct Device {
    kind: &'static str,
    #[serde(skip_serializing_if = "Option::is_none")]
    cpu_cores: Option<usize>,
    memory_mb: u32,
    os_version: String,
}

#[derive(Debug, Serialize)]
struct Pool {
    id: &'static str,
    os: &'static str,
    arch: &'static str,
    labels: [String; 4],
    slots: usize,
    vm: Vm,
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
struct Vm {
    cpus: u32,
    memory_gb: u32,
}

/// The heartbeat.
#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct Status {
    pub(super) pools: Vec<Running>,
    /// Only when it has changed since the server last heard it.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(super) runner_version: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub(super) disk: Option<Disk>,
}

#[derive(Debug, Serialize)]
pub(super) struct Running {
    pub(super) id: &'static str,
    pub(super) running: usize,
}

impl FleetFacts {
    /// The runtimes of the fleet in Relay's order.
    pub(super) fn runtimes(&self) -> impl Iterator<Item = RuntimeId> {
        ORDER.into_iter().filter(|runtime| self.pools.contains_key(runtime))
    }

    /// The runtime of the pool that Relay calls `id`, and how many jobs it can have now.
    pub(super) fn pool(&self, id: &str) -> Option<(RuntimeId, usize)> {
        let (runtime, pool) = self.pools.iter().find(|(runtime, _)| runtime.as_str() == id)?;
        Some((*runtime, pool.room))
    }

    /// `None` when there is no pool. A full one still has one slot, as Relay knows no pool without any, and turns down what
    /// comes.
    pub(super) fn connect(&self, machine_id: &str, version: &str) -> Option<Connect> {
        let arch = arch(self.host.arch);
        let offered = ORDER.into_iter().filter_map(|runtime| {
            let facts = self.pools.get(&runtime)?;
            let (id, os) = (runtime.as_str(), os_of(runtime, self.host.os));
            Some(Pool {
                id,
                os,
                arch,
                labels: ["self-hosted", os, arch, &format!("kinhin-{id}")].map(ToOwned::to_owned),
                slots: facts.slots.max(1),
                vm: Vm {
                    cpus: facts.cpus,
                    memory_gb: (facts.memory_mb / 1024).max(1),
                },
            })
        });
        let pools: Vec<_> = offered.collect();
        let others = if self.takes_other_forges {
            &OTHER_FORGES[..]
        } else {
            &[]
        };
        (!pools.is_empty()).then(|| Connect {
            protocol: PROTOCOL,
            machine_id: machine_id.to_owned(),
            client: Client {
                name: CLIENT,
                version: version.to_owned(),
            },
            runner_version: self.runner_version.clone(),
            device: Device {
                kind: "unknown",
                cpu_cores: available_parallelism().ok().map(Into::into),
                memory_mb: self.host.memory_gb.saturating_mul(1024),
                os_version: self.host.os_version.to_string(),
            },
            pools,
            capabilities: CAPABILITIES.into_iter().chain(others.iter().copied()).collect(),
        })
    }
}

/// The system that jobs of `runtime` see. Windows containers are not told apart: Docker counts as Linux.
const fn os_of(runtime: RuntimeId, host: HostOs) -> &'static str {
    match runtime {
        RuntimeId::Tart => "macos",
        RuntimeId::AppleContainer | RuntimeId::Docker => "linux",
        RuntimeId::HyperV => "windows",
        RuntimeId::Host => os(host),
    }
}

/// The system as Relay spells it.
pub(super) const fn os(host: HostOs) -> &'static str {
    match host {
        HostOs::MacOs => "macos",
        HostOs::Linux => "linux",
        HostOs::Windows => "windows",
    }
}

/// The architecture as Relay spells it.
pub(super) const fn arch(host: HostArch) -> &'static str {
    match host {
        HostArch::Arm64 => "arm64",
        HostArch::X86_64 => "x64",
    }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::OsVersion;
    use serde_json::{Value, json};

    use super::*;

    fn facts(os: HostOs, arch: HostArch, runtimes: &[RuntimeId]) -> FleetFacts {
        let pool = PoolFacts {
            slots: 0,
            room: 0,
            cpus: 4,
            memory_mb: 512,
        };
        let os_version = OsVersion {
            major: 26,
            minor: 1,
            patch: 0,
        };
        FleetFacts {
            host: HostFacts {
                os,
                arch,
                memory_gb: 16,
                os_version,
            },
            pools: runtimes.iter().map(|runtime| (*runtime, pool)).collect(),
            runner_version: "2.330.0".to_owned(),
            takes_other_forges: true,
            disk: None,
        }
    }

    fn connect(facts: &FleetFacts) -> Value {
        serde_json::to_value(facts.connect("m-1", "0.2.0")).unwrap()
    }

    // RelayPoolMapTests
    #[test]
    fn the_pools_go_most_wanted_first() {
        for (os, arch, runtimes, expected) in [
            (
                HostOs::MacOs,
                HostArch::Arm64,
                &[
                    RuntimeId::Host,
                    RuntimeId::Docker,
                    RuntimeId::AppleContainer,
                    RuntimeId::Tart,
                ][..],
                &["tart macos", "appleContainer linux", "docker linux", "host macos"][..],
            ),
            (
                HostOs::Windows,
                HostArch::X86_64,
                &[RuntimeId::Host, RuntimeId::Docker, RuntimeId::HyperV],
                &["hyperV windows", "docker linux", "host windows"],
            ),
            (HostOs::Linux, HostArch::X86_64, &[RuntimeId::Host], &["host linux"]),
        ] {
            let sent = connect(&facts(os, arch, runtimes));
            let pools = sent["pools"].as_array().unwrap().iter();
            let pools: Vec<_> = pools
                .map(|pool| format!("{} {}", pool["id"].as_str().unwrap(), pool["os"].as_str().unwrap()))
                .collect();
            assert_eq!(pools, expected);
        }
    }

    #[test]
    fn a_full_pool_of_small_instances_still_offers_a_slot() {
        let facts = facts(HostOs::Linux, HostArch::X86_64, &[RuntimeId::Docker]);
        let sent = connect(&facts);
        let expected = json!({"id": "docker", "os": "linux", "arch": "x64", "slots": 1, "vm": {"cpus": 4, "memoryGb": 1},
            "labels": ["self-hosted", "linux", "x64", "kinhin-docker"]});
        assert_eq!(sent["pools"], json!([expected]));
        assert_eq!(sent["device"]["memoryMb"], 16384);
        assert_eq!(sent["device"]["osVersion"], "26.1");
        let capabilities = json!([
            "rotatesToken",
            "hearsWaiting",
            "jobFinished",
            "forge:gitea",
            "forge:gitlab"
        ]);
        assert_eq!(sent["capabilities"], capabilities);
        assert_eq!(facts.pool("docker"), Some((RuntimeId::Docker, 0)));
        assert_eq!(facts.pool("tart"), None);
    }

    #[test]
    fn a_fleet_without_pools_offers_nothing() {
        assert!(
            facts(HostOs::Linux, HostArch::X86_64, &[])
                .connect("m-1", "0.2.0")
                .is_none()
        );
    }
}
