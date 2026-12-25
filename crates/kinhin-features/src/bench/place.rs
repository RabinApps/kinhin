//! Where scripts run: in an instance of a runtime, or in a folder of this machine.

use std::sync::{Arc, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use kinhin_config::ToolchainPlatform;
use kinhin_core::log::Log;
use kinhin_domain::{InstanceId, RepoRoute, Runtime, RuntimeId, Secret, ShellResult, VmPhases};
use tokio_util::sync::CancellationToken;

use super::host::HostPlace;
use super::{BenchError, scripts};

/// Makes instances and runs scripts in them.
#[derive(Clone)]
pub(super) enum Place {
    Vm(Arc<dyn VmPhases>),
    Container(Arc<dyn Runtime>),
    Host(HostPlace),
}

/// Who does the work of a place.
enum Worker<'a> {
    Runtime(&'a dyn Runtime),
    Host(&'a HostPlace),
}

impl Place {
    fn worker(&self) -> Worker<'_> {
        match self {
            Self::Vm(vms) => Worker::Runtime(&**vms),
            Self::Container(runtime) => Worker::Runtime(&**runtime),
            Self::Host(host) => Worker::Host(host),
        }
    }

    /// The runtime, unless it is this machine itself.
    pub(super) fn runtime(&self) -> Option<&dyn Runtime> {
        match self.worker() {
            Worker::Runtime(runtime) => Some(runtime),
            Worker::Host(_) => None,
        }
    }

    pub(super) async fn start(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), BenchError> {
        match self.worker() {
            Worker::Runtime(runtime) => Ok(runtime.provision(id, route, cancel).await?),
            Worker::Host(host) => host.start(id),
        }
    }

    /// Waits until scripts can run in `id`, and says where it is reached.
    pub(super) async fn ready(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, BenchError> {
        match self.worker() {
            Worker::Runtime(runtime) => Ok(runtime.await_ready(id, timeout, cancel).await?),
            Worker::Host(_) => Ok(None),
        }
    }

    pub(super) async fn exec(
        &self,
        id: &InstanceId,
        address: Option<&str>,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, BenchError> {
        match self.worker() {
            Worker::Runtime(runtime) => {
                let script = Secret::new(script.to_owned());
                Ok(runtime.exec_registration(id, address, script, timeout, cancel).await?)
            }
            Worker::Host(host) => host.exec(id, script, timeout, cancel).await,
        }
    }

    async fn remove(&self, id: &InstanceId) -> Result<(), BenchError> {
        match self.worker() {
            Worker::Runtime(runtime) => Ok(runtime.teardown(id).await?),
            Worker::Host(host) => host.remove(id).await,
        }
    }
}

pub(super) const fn platform_name(platform: ToolchainPlatform) -> &'static str {
    match platform {
        ToolchainPlatform::MacOs => "macOS",
        ToolchainPlatform::Linux => "linux",
    }
}

/// An instance that answers.
#[derive(Clone)]
pub(super) struct Guest {
    pub(super) runtime: RuntimeId,
    pub(super) place: Place,
    pub(super) id: InstanceId,
    pub(super) address: Option<String>,
    pub(super) platform: ToolchainPlatform,
}

impl Guest {
    /// What reports call its system.
    pub(super) const fn platform_name(&self) -> &'static str {
        platform_name(self.platform)
    }

    /// Runs `script` without what every other one begins with.
    pub(super) async fn exec(
        &self,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, BenchError> {
        let script = scripts::apart_from_input(script);
        let address = self.address.as_deref();
        self.place.exec(&self.id, address, &script, timeout, cancel).await
    }

    /// Runs `script` in the folder for the benchmark, with the tools on the path.
    pub(super) async fn run(
        &self,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, BenchError> {
        let script = format!("{}\n{script}", scripts::prelude(self.platform));
        self.exec(&script, timeout, cancel).await
    }
}

/// Every instance of a run, noted before it is made, so that a run that fails or is cancelled removes it too.
/// `InstanceTracker`.
#[derive(Default)]
pub(super) struct Instances {
    /// A leaf lock, held only to add or take one.
    kept: Mutex<Kept>,
}

#[derive(Default)]
struct Kept {
    made: usize,
    there: Vec<(InstanceId, Place)>,
}

impl Instances {
    /// The number of the next one, from 1.
    pub(super) fn next_number(&self) -> usize {
        let mut kept = self.lock();
        kept.made += 1;
        kept.made
    }

    pub(super) fn note(&self, id: InstanceId, place: Place) {
        self.lock().there.push((id, place));
    }

    /// Removes `id` now.
    pub(super) async fn release(&self, id: &InstanceId, log: &Log) {
        let found = {
            let mut kept = self.lock();
            let index = kept.there.iter().position(|(other, _)| other == id);
            index.map(|index| kept.there.remove(index))
        };
        if let Some((id, place)) = found {
            remove(&id, &place, log).await;
        }
    }

    /// Removes all that are left, the newest first.
    pub(super) async fn release_all(&self, log: &Log) {
        let left = std::mem::take(&mut self.lock().there);
        for (id, place) in left.iter().rev() {
            remove(id, place, log).await;
        }
    }

    fn lock(&self) -> MutexGuard<'_, Kept> {
        self.kept.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

/// Nothing cancels this. What cannot be removed is tried a second time, and then left to the next benchmark, which looks for
/// such ones.
async fn remove(id: &InstanceId, place: &Place, log: &Log) {
    let removed = match place.remove(id).await {
        Ok(()) => Ok(()),
        Err(_) => place.remove(id).await,
    };
    if let Err(error) = removed {
        let text = format!("removing the benchmark instance failed: {error}");
        log.warn(id.as_str(), &text);
    }
}
