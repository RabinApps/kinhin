//! Where a job runs.

use std::collections::{BTreeMap, BTreeSet};
use std::time::Duration;

use async_trait::async_trait;
use tokio_util::sync::CancellationToken;

use crate::{
    HostFacts, HostOs, InstanceId, InstanceSize, RegistrationRequest, RepoRoute, ResourceUsage, RuntimeError, Secret,
    ShellResult, Timestamp,
};

raw_enum! {
    /// Where runner workloads execute.
    pub enum RuntimeId {
        /// Tart macOS and Linux VMs.
        Tart = "tart",
        /// Apple's `container` CLI: Linux workloads in per-container microVMs on Apple silicon.
        AppleContainer = "appleContainer",
        /// Docker.
        Docker = "docker",
        /// Windows VMs of Hyper-V. The Swift product has no such runtime.
        HyperV = "hyperV",
        /// The host itself.
        Host = "host",
    }
}

impl RuntimeId {
    /// Whether a host can run this pool at all. Tart and Apple `container` need macOS, and Hyper-V needs Windows. In Swift
    /// host mode needs macOS too: there Docker takes its place on Linux.
    #[must_use]
    pub fn is_available(self, host: &HostFacts) -> bool {
        match host.os {
            HostOs::MacOs => self != Self::HyperV,
            HostOs::Linux => matches!(self, Self::Docker | Self::Host),
            HostOs::Windows => matches!(self, Self::Docker | Self::HyperV | Self::Host),
        }
    }

    /// The runtime for repos with no route when the config names none.
    #[must_use]
    pub const fn platform_default(host: &HostFacts) -> Self {
        match host.os {
            HostOs::MacOs => Self::Tart,
            HostOs::Linux | HostOs::Windows => Self::Docker,
        }
    }
}

/// Whether a provisioned instance is still alive, as its runtime sees it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum InstanceState {
    /// Up and executing.
    Running,
    /// Exists but is not executing (a halted VM or container).
    Stopped,
    /// No longer exists (deleted out of band, or a `--rm` container that exited).
    Gone,
}

/// Health of a runtime's prerequisites.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum RuntimeHealth {
    /// It can run instances.
    Ready,
    /// A tool is not installed.
    Missing {
        /// The tool.
        tool: String,
        /// The command that installs it.
        fix: String,
    },
    /// It is installed and does not work, with the reason.
    Broken(String),
    /// It did not answer in time, which says nothing about whether it works. Its text says what to do.
    TimedOut(String),
}

impl RuntimeHealth {
    /// Whether it can run instances.
    #[must_use]
    pub fn is_ready(&self) -> bool {
        *self == Self::Ready
    }
}

/// Receives a command's output as it is written.
pub trait OutputSink: Send + Sync {
    /// Takes the next piece of standard output.
    fn write(&self, chunk: &str);
}

impl<F: Fn(&str) + Send + Sync> OutputSink for F {
    fn write(&self, chunk: &str) {
        self(chunk);
    }
}

/// The execution runtime behind the fleet: how workloads are provisioned, how the runner agent is injected, how job
/// completion is watched, and how instances are torn down. [`Forge`](crate::Forge) (who hands us jobs) and `Runtime`
/// (where jobs execute) are independent.
///
/// The calls that can take long get a `cancel` token. Once it is cancelled they stop what they run, wait until that is gone
/// and return [`RuntimeError::Cancelled`]. Cancel with the token, not by dropping the call: a dropped call leaves its work
/// half done.
#[async_trait]
pub trait Runtime: Send + Sync {
    /// Which runtime this is.
    fn id(&self) -> RuntimeId;

    /// Checks the prerequisites (checklist and doctor).
    async fn health(&self) -> RuntimeHealth;

    /// Makes a runner instance with this id: clone and boot for VM runtimes, container start, nothing for the host. An
    /// instance that already exists is used as it is, and started when it is stopped (the recovery path).
    async fn provision(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError>;

    /// Waits until an instance can run its registration. Runtimes reached over a network return the address to dial;
    /// the others return `None`.
    async fn await_ready(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError>;

    /// Never connect to `id` without verifying it (`isolation: strict`). Said again for an instance an earlier process
    /// provisioned, before anything runs in it. Does nothing by default: only Tart guests are reached over a network.
    fn require_verified_connections(&self, _id: &InstanceId) {}

    /// Runs the registration script inside the instance, over `ip` when
    /// [`await_ready`](Runtime::await_ready) returned one. A script that exits with another status than 0 is a result,
    /// not an error. The script goes over stdin: it holds a credential, and `argv` is readable by others.
    async fn exec_registration(
        &self,
        id: &InstanceId,
        ip: Option<&str>,
        script: Secret<String>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError>;

    /// Runs `script` inside the instance over the same transport, handing its standard output to `out` as it is written,
    /// until the script ends. By default [`RuntimeError::StreamUnsupported`]: such a runtime has no live step output,
    /// and the forge's log is used instead.
    async fn stream_exec(
        &self,
        _id: &InstanceId,
        _ip: Option<&str>,
        _script: &str,
        _timeout: Duration,
        _cancel: &CancellationToken,
        _out: &dyn OutputSink,
    ) -> Result<(), RuntimeError> {
        Err(RuntimeError::StreamUnsupported)
    }

    /// Removes runner `number` of `id`, counted from 1, whose job is over: its user with all it left. The others in the
    /// instance go on. The result says whether all of it is gone; one that was gone already is success. By default
    /// [`RuntimeError::RemovalUnsupported`]: only in VMs do several strict runners share an instance.
    async fn remove_runner(
        &self,
        _id: &InstanceId,
        _ip: Option<&str>,
        _number: usize,
        _timeout: Duration,
        _cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        Err(RuntimeError::RemovalUnsupported)
    }

    /// Whether the runner of `id` is on this machine and only its steps are inside: one short look at the disk, so that is
    /// also known when the record is lost.
    fn keeps_runner_outside(&self, _id: &InstanceId) -> bool {
        false
    }

    /// This fleet's instances that exist in the runtime, whatever their state. Fails when the runtime cannot be asked: a
    /// failed listing must never read as "no instances".
    async fn existing_instance_ids(&self) -> Result<Vec<InstanceId>, RuntimeError>;

    /// Whether the instance is running, stopped or gone. Fails when the runtime cannot be asked: a failed query must
    /// never read as "gone". By default a listed instance is running.
    async fn state(&self, id: &InstanceId) -> Result<InstanceState, RuntimeError> {
        Ok(state_from_listing(id, &self.existing_instance_ids().await?))
    }

    /// The states of several instances from one listing: a sweep over many records must not list once per record. The
    /// answer has every id asked for. Fails like [`state`](Runtime::state).
    async fn states(&self, ids: &[InstanceId]) -> Result<BTreeMap<InstanceId, InstanceState>, RuntimeError> {
        let present = self.existing_instance_ids().await?;
        Ok(ids
            .iter()
            .map(|id| (id.clone(), state_from_listing(id, &present)))
            .collect())
    }

    /// Says which instances have another size than the configured one, for a runtime that measures
    /// [`usage`](Runtime::usage) against it. `sizes` are all of them, also those that an earlier kinhin started.
    fn know_sizes(&self, _sizes: BTreeMap<InstanceId, InstanceSize>) {}

    /// The CPU and memory in use by this fleet's running instances, in one answer. One that is missing could not be
    /// measured. Nothing by default, as on the host itself, whose jobs count as the machine's own use.
    async fn usage(&self, _cancel: &CancellationToken) -> Result<BTreeMap<InstanceId, ResourceUsage>, RuntimeError> {
        Ok(BTreeMap::new())
    }

    /// The script that turns the provisioned instance into registered runners. The engine runs it with
    /// [`exec_registration`](Runtime::exec_registration).
    async fn registration_script(&self, request: RegistrationRequest<'_>) -> Result<Secret<String>, RuntimeError>;

    /// The pools of this runtime whose image is not there, so that none of their runners could start. None by default:
    /// only Apple `container` has pools with images of their own. Fails when the runtime cannot be asked.
    async fn pools_without_image(&self) -> Result<BTreeSet<String>, RuntimeError> {
        Ok(BTreeSet::new())
    }

    /// Those of `images` from which no VM can be made, because they are not there. None by default: only Tart makes VMs.
    /// Fails when the runtime cannot be asked.
    async fn vm_images_missing(&self, _images: &[String]) -> Result<BTreeSet<String>, RuntimeError> {
        Ok(BTreeSet::new())
    }

    /// Something that changes when another image takes the name `image`, to compare with an earlier answer. `None` where
    /// nobody can tell, and by default.
    async fn vm_image_version(&self, _image: &str) -> Option<String> {
        None
    }

    /// The system in the VMs that are made from `image`. `None` where nobody can tell, and by default: only Tart has VMs of
    /// more than one system.
    async fn guest_os(&self, _image: &str) -> Option<HostOs> {
        None
    }

    /// Removes what instances left behind that are gone, once it is older than `grace`: something younger may belong to
    /// one that is just being made. Nothing by default.
    async fn sweep_leftovers(&self, _grace: Duration, _now: Timestamp) -> Result<(), RuntimeError> {
        Ok(())
    }

    /// Stops and removes the instance. One that is already gone is success. Fails when it could not be removed, so the
    /// engine keeps the record and tries again instead of leaking the instance.
    async fn teardown(&self, id: &InstanceId) -> Result<(), RuntimeError>;
}

/// The best a runtime without a finer signal can say.
fn state_from_listing(id: &InstanceId, present: &[InstanceId]) -> InstanceState {
    if present.contains(id) {
        InstanceState::Running
    } else {
        InstanceState::Gone
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{HostArch, OsVersion};

    fn host(os: HostOs) -> HostFacts {
        let os_version = OsVersion {
            major: 26,
            minor: 0,
            patch: 0,
        };
        HostFacts {
            os,
            arch: HostArch::Arm64,
            memory_gb: 16,
            os_version,
        }
    }

    // LinuxHostDefaultsTests.testOnlyDockerRunsHere, for every host, and with host mode.
    #[test]
    fn each_host_runs_what_it_can() {
        let available = |host: &HostFacts| {
            RuntimeId::ALL
                .iter()
                .copied()
                .filter(|runtime| runtime.is_available(host))
                .collect::<Vec<_>>()
        };
        assert_eq!(available(&host(HostOs::Linux)), [RuntimeId::Docker, RuntimeId::Host]);
        assert_eq!(
            available(&host(HostOs::MacOs)),
            [
                RuntimeId::Tart,
                RuntimeId::AppleContainer,
                RuntimeId::Docker,
                RuntimeId::Host
            ]
        );
        assert_eq!(
            available(&host(HostOs::Windows)),
            [RuntimeId::Docker, RuntimeId::HyperV, RuntimeId::Host]
        );
        assert_eq!(RuntimeId::platform_default(&host(HostOs::Windows)), RuntimeId::Docker);
        assert_eq!(RuntimeId::platform_default(&host(HostOs::Linux)), RuntimeId::Docker);
        assert_eq!(RuntimeId::platform_default(&host(HostOs::MacOs)), RuntimeId::Tart);
    }

    #[test]
    fn only_ready_is_ready() {
        assert!(RuntimeHealth::Ready.is_ready());
        assert!(
            !RuntimeHealth::Missing {
                tool: "tart".to_owned(),
                fix: "brew install tart".to_owned()
            }
            .is_ready()
        );
        assert!(!RuntimeHealth::Broken("no socket".to_owned()).is_ready());
    }
}
