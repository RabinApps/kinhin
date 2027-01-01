//! The state of one instance, as `state/fleet.json` and the status RPC carry it.

use serde::{Deserialize, Serialize};

use crate::{JobResources, RedactedText, ReferenceDate, ResourceUsage, RuntimeId, Timestamp};

raw_enum! {
    /// Lifecycle phases of a single runner VM.
    pub enum VmPhase {
        /// The instance is being created.
        Cloning = "cloning",
        /// Launched, waiting for it to answer.
        Booting = "booting",
        /// The runner is being registered.
        Registering = "registering",
        /// Booted and not registered: waiting to be claimed for a job.
        Warm = "warm",
        /// Registered on the forge, waiting for a job.
        Ready = "ready",
        /// The runner picked up a job.
        Busy = "busy",
        /// Teardown in progress.
        Deleting = "deleting",
        /// Hit an error; awaiting cleanup.
        Failed = "failed",
    }
}

impl VmPhase {
    /// Whether the instance is on its way to a job, or running one.
    #[must_use]
    pub const fn is_active(self) -> bool {
        !self.is_terminal()
    }

    /// Whether the instance is only waiting to be removed.
    #[must_use]
    pub const fn is_terminal(self) -> bool {
        match self {
            Self::Deleting | Self::Failed => true,
            Self::Cloning | Self::Booting | Self::Registering | Self::Warm | Self::Ready | Self::Busy => false,
        }
    }
}

/// One job executing on one of a VM's runners. A multi-runner VM can carry several at once.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RunningJobStamp {
    /// The forge-side runner name: the VM id, or `<vmid>-r<N>` on a multi-runner VM.
    pub runner: String,
    /// The job's name.
    pub job: String,
    /// Set in org scope only (repo scope stamps the job alone).
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repo: Option<String>,
    /// When the forge queued the job, for the forges that report it.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub enqueued_at: Option<ReferenceDate>,
    /// When the forge started the job, for the forges that report it.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub started_at: Option<ReferenceDate>,
}

/// Tracked state for one VM. Persisted as JSON for crash recovery.
///
/// Texts that name something (`id`, `runtime`, `platform`, `isolation`) stay plain strings, so a record from an older or
/// newer daemon still loads: one undecodable record would set the whole file aside. Check them where they are used, the
/// id with [`InstanceNaming::existing_instance_id`](crate::InstanceNaming::existing_instance_id).
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct VmRecord {
    /// The instance name, such as `kinhin-1717000000-a1b2c3d4`.
    pub id: String,
    /// Where it is in its life.
    pub phase: VmPhase,
    /// When it was created.
    pub created_at: ReferenceDate,
    /// When a field last changed.
    pub updated_at: ReferenceDate,
    /// The name it registered under.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runner_name: Option<String>,
    /// Its address, on runtimes reached over a network.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ip: Option<String>,
    /// The account this VM serves (`github`, `gitea`, or an `accounts:` name).
    #[serde(skip_serializing_if = "Option::is_none")]
    pub platform: Option<String>,
    /// The raw value of its [`RuntimeId`]. `None` on old records, which are Tart VMs.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runtime: Option<String>,
    /// The first running job's name, kept for daemons that predate `running_jobs`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub job: Option<String>,
    /// Spawned into the warm pool: the lifecycle stops at `warm` after boot instead of registering. Cleared when a job
    /// claims the instance.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pooled: Option<bool>,
    /// A booted instance whose runner waits for a job to register for: it is `ready` and idle but not registered, so a
    /// restart registers it rather than watching for its runner.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub awaiting_job: Option<bool>,
    /// Its job is done and it stays online only until its replacement is.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub retiring: Option<bool>,
    /// The per-project image this instance was cloned from; `None` = the fleet's base image.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub image: Option<String>,
    /// The named `container.pools:` entry this Apple container instance runs in. Persisted, so a restart drives the
    /// instance as the pool it was started in.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub pool: Option<String>,
    /// The CPUs it was started with. `None` on older and adopted records, which count at the configured size.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cpus: Option<i64>,
    /// The memory it was started with, as for `cpus`.
    #[serde(rename = "memoryGB", skip_serializing_if = "Option::is_none")]
    pub memory_gb: Option<i64>,
    /// The size its job asked for in its labels, which its runner registers with; `cpus` and `memory_gb` are then that size
    /// for good. `None` on every instance of the configured size.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub requested: Option<JobResources>,
    /// The `isolation:` mode it was built with. `None` on older records.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub isolation: Option<String>,
    /// Its runner stays on the host and gets a fresh VM, under this id, for each step: between steps no such VM exists.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub outside_runner: Option<bool>,
    /// How many runners it registers. `None` on older and adopted records.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runners: Option<i64>,
    /// Booted behind Softnet. `None` counts as not.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub softnet: Option<bool>,
    /// Its runners are sandboxed. `None` counts as not.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub sandbox: Option<bool>,
    /// Its runner users were given sudo. `None` counts as given.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub runner_sudo: Option<bool>,
    /// Whether its runners take one job after another: `vm.ephemeral: false` when they were registered. Swift has no such
    /// field.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub reused: Option<bool>,
    /// The labels its runners were registered with. A forge keeps those, whatever the config says later. Swift has no such
    /// field.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub registered_labels: Option<Vec<String>>,
    /// Repositories with a job executing on it. `None` when nothing runs or the scope is a single repo.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub repos: Option<Vec<String>>,
    /// Every job executing on it, one per busy runner, ordered by runner name. `None` when nothing runs.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub running_jobs: Option<Vec<RunningJobStamp>>,
    /// Why a busy VM has no job name. `None` when it is attributed, or not busy.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub unattributed_reason: Option<String>,
    /// Live CPU and RAM, stamped onto status reads only, never persisted.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub usage: Option<ResourceUsage>,
    /// What went wrong. Forge response bodies and guest stderr end up here, so it only takes masked text.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<RedactedText>,
}

impl VmRecord {
    /// A record with nothing known but its id, phase and time of creation.
    #[must_use]
    pub fn new(id: impl Into<String>, phase: VmPhase, created_at: Timestamp) -> Self {
        Self {
            id: id.into(),
            phase,
            created_at: created_at.into(),
            updated_at: created_at.into(),
            runner_name: None,
            ip: None,
            platform: None,
            runtime: None,
            job: None,
            pooled: None,
            awaiting_job: None,
            retiring: None,
            image: None,
            pool: None,
            cpus: None,
            memory_gb: None,
            requested: None,
            isolation: None,
            outside_runner: None,
            runners: None,
            softnet: None,
            sandbox: None,
            runner_sudo: None,
            reused: None,
            registered_labels: None,
            repos: None,
            running_jobs: None,
            unattributed_reason: None,
            usage: None,
            error: None,
        }
    }

    /// `runtime` as a known [`RuntimeId`]; `None` when unrecorded, or a newer daemon's runtime.
    #[must_use]
    pub fn runtime_id(&self) -> Option<RuntimeId> {
        self.runtime.as_deref().and_then(RuntimeId::from_raw)
    }

    /// Records the runtime.
    pub fn set_runtime_id(&mut self, runtime: Option<RuntimeId>) {
        self.runtime = runtime.map(|runtime| runtime.as_str().to_owned());
    }

    /// Whether several runners share this instance's guest. In a shared macOS Tart VM kinhin stops the guest agent, so
    /// `tart exec` fails and kinhin works over SSH.
    #[must_use]
    pub fn shares_guest(&self) -> bool {
        self.runners.unwrap_or(1) > 1
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn record() -> VmRecord {
        VmRecord::new(
            "kinhin-1",
            VmPhase::Ready,
            Timestamp::from_unix_seconds(1_797_000_000.0).unwrap(),
        )
    }

    #[test]
    fn only_deleting_and_failed_are_terminal() {
        let terminal: Vec<_> = VmPhase::ALL
            .iter()
            .copied()
            .filter(|phase| phase.is_terminal())
            .collect();
        assert_eq!(terminal, [VmPhase::Deleting, VmPhase::Failed]);
        assert!(
            VmPhase::ALL
                .iter()
                .all(|phase| phase.is_active() != phase.is_terminal())
        );
    }

    #[test]
    fn a_runtime_this_build_does_not_know_stays_on_the_record() {
        let mut record = record();
        assert_eq!(record.runtime_id(), None);
        record.set_runtime_id(Some(RuntimeId::AppleContainer));
        assert_eq!(record.runtime.as_deref(), Some("appleContainer"));
        assert_eq!(record.runtime_id(), Some(RuntimeId::AppleContainer));
        record.runtime = Some("firecracker".to_owned());
        assert_eq!(record.runtime_id(), None);
        assert_eq!(record.runtime.as_deref(), Some("firecracker"));
        record.set_runtime_id(None);
        assert_eq!(record.runtime, None);
    }

    #[test]
    fn a_guest_is_shared_from_two_runners_on() {
        for (runners, shared) in [(None, false), (Some(1), false), (Some(2), true)] {
            assert_eq!(VmRecord { runners, ..record() }.shares_guest(), shared, "{runners:?}");
        }
    }
}
