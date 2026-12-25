//! An in-memory [`Runtime`], and the suite every runtime has to pass.

pub mod conformance;

use std::collections::{BTreeMap, BTreeSet};
use std::sync::Mutex;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{
    InstanceId, InstanceState, OutputSink, RegistrationRequest, RepoRoute, ResourceUsage, Runtime, RuntimeError,
    RuntimeHealth, RuntimeId, Secret, ShellResult, VmPhases,
};
use tokio_util::sync::CancellationToken;

use crate::control::{Control, FakeError, lock};

/// What a [`FakeRuntime`] is asked to do.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum RuntimeOperation {
    /// [`Runtime::provision`]; the subject is the instance, as for every call about one.
    Provision,
    /// [`Runtime::await_ready`].
    AwaitReady,
    /// [`Runtime::require_verified_connections`].
    RequireVerifiedConnections,
    /// [`Runtime::exec_registration`].
    ExecRegistration,
    /// [`Runtime::stream_exec`].
    StreamExec,
    /// [`Runtime::existing_instance_ids`], and the one listing behind [`Runtime::state`] and [`Runtime::states`].
    List,
    /// [`Runtime::usage`].
    Usage,
    /// [`Runtime::registration_script`].
    RegistrationScript,
    /// [`Runtime::teardown`].
    Teardown,
    /// [`Runtime::vm_images_missing`].
    Images,
    /// [`VmPhases::clone_image`].
    CloneImage,
    /// [`VmPhases::address`].
    Address,
    /// [`VmPhases::stop`].
    Stop,
}

impl RuntimeOperation {
    /// Every operation.
    pub const ALL: [Self; 13] = [
        Self::Provision,
        Self::AwaitReady,
        Self::RequireVerifiedConnections,
        Self::ExecRegistration,
        Self::StreamExec,
        Self::List,
        Self::Usage,
        Self::RegistrationScript,
        Self::Teardown,
        Self::Images,
        Self::CloneImage,
        Self::Address,
        Self::Stop,
    ];
}

struct State {
    instances: BTreeMap<InstanceId, InstanceState>,
    health: RuntimeHealth,
    address: Option<String>,
    missing_images: BTreeSet<String>,
    /// The replies that are given once, then those that stay.
    once: Vec<(String, ShellResult)>,
    responses: Vec<(String, ShellResult)>,
    live_output: Option<Vec<String>>,
    routes: Vec<RepoRoute>,
    scripts: Vec<String>,
    usage: BTreeMap<InstanceId, ResourceUsage>,
}

/// A runtime that keeps its instances in a map. It starts out healthy and empty, every command succeeds with no output,
/// and it has no live step output. [`control`](FakeRuntime::control) makes calls fail or wait.
pub struct FakeRuntime {
    id: RuntimeId,
    state: Mutex<State>,
    control: Control<RuntimeOperation, RuntimeError>,
}

impl FakeRuntime {
    /// A runtime with this identity. Like the real ones, only Tart's instances have an address.
    #[must_use]
    pub fn new(id: RuntimeId) -> Self {
        let state = State {
            instances: BTreeMap::new(),
            health: RuntimeHealth::Ready,
            address: (id == RuntimeId::Tart).then(|| "192.168.64.5".to_owned()),
            missing_images: BTreeSet::new(),
            once: Vec::new(),
            responses: Vec::new(),
            live_output: None,
            routes: Vec::new(),
            scripts: Vec::new(),
            usage: BTreeMap::new(),
        };
        Self {
            id,
            state: Mutex::new(state),
            control: Control::default(),
        }
    }

    /// A runtime whose tool does not work: every call that asks it something fails.
    #[must_use]
    pub fn unreachable(id: RuntimeId) -> Self {
        let runtime = Self::new(id);
        runtime.set_health(RuntimeHealth::Broken("injected failure".to_owned()));
        for operation in RuntimeOperation::ALL {
            runtime
                .control
                .fail_always(operation, || FakeError::new("injected failure").into());
        }
        runtime
    }

    /// The recorded calls and planned failures.
    pub const fn control(&self) -> &Control<RuntimeOperation, RuntimeError> {
        &self.control
    }

    /// Sets the state of an instance, as if it was changed from outside; [`InstanceState::Gone`] removes it.
    pub fn set_state(&self, id: &InstanceId, state: InstanceState) {
        let mut fake = lock(&self.state);
        match state {
            InstanceState::Gone => drop(fake.instances.remove(id)),
            InstanceState::Running | InstanceState::Stopped => drop(fake.instances.insert(id.clone(), state)),
        }
    }

    /// Sets what [`Runtime::health`] answers.
    pub fn set_health(&self, health: RuntimeHealth) {
        lock(&self.state).health = health;
    }

    /// Answers every command whose script contains `fragment` with `result`. The first match wins.
    pub fn respond_to(&self, fragment: impl Into<String>, result: ShellResult) {
        lock(&self.state).responses.push((fragment.into(), result));
    }

    /// Answers the next command whose script contains `fragment` with `result`, before what [`FakeRuntime::respond_to`] says.
    pub fn respond_once_to(&self, fragment: impl Into<String>, result: ShellResult) {
        lock(&self.state).once.push((fragment.into(), result));
    }

    /// Takes the VM image `image` away.
    pub fn lose_image(&self, image: impl Into<String>) {
        lock(&self.state).missing_images.insert(image.into());
    }

    /// Gives the runtime live step output, in these pieces.
    pub fn set_live_output(&self, chunks: &[&str]) {
        lock(&self.state).live_output = Some(chunks.iter().map(|chunk| (*chunk).to_owned()).collect());
    }

    /// Sets what an instance uses, whether it runs or not.
    pub fn set_usage(&self, id: &InstanceId, usage: ResourceUsage) {
        lock(&self.state).usage.insert(id.clone(), usage);
    }

    /// The route of each [`Runtime::provision`] that succeeded, in order.
    pub fn routes(&self) -> Vec<RepoRoute> {
        lock(&self.state).routes.clone()
    }

    /// Every script that ran in an instance, in order.
    pub fn scripts(&self) -> Vec<String> {
        lock(&self.state).scripts.clone()
    }

    /// Enters a call that can be cancelled: also while it is parked. A planned failure comes first.
    async fn enter(
        &self,
        operation: RuntimeOperation,
        id: &InstanceId,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        tokio::select! {
            biased;
            entered = self.control.enter(operation, id) => entered?,
            () = cancel.cancelled() => {}
        }
        if cancel.is_cancelled() {
            return Err(RuntimeError::Cancelled);
        }
        Ok(())
    }

    /// Nothing runs in an instance that is not running.
    fn require_running(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        match lock(&self.state).instances.get(id) {
            Some(InstanceState::Running) => Ok(()),
            _ => Err(FakeError::new(format!("{id} is not running")).into()),
        }
    }
}

#[async_trait]
impl Runtime for FakeRuntime {
    fn id(&self) -> RuntimeId {
        self.id
    }

    async fn health(&self) -> RuntimeHealth {
        lock(&self.state).health.clone()
    }

    async fn provision(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.enter(RuntimeOperation::Provision, id, cancel).await?;
        self.set_state(id, InstanceState::Running);
        lock(&self.state).routes.push(route.clone());
        Ok(())
    }

    async fn await_ready(
        &self,
        id: &InstanceId,
        _timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError> {
        self.enter(RuntimeOperation::AwaitReady, id, cancel).await?;
        self.require_running(id)?;
        Ok(lock(&self.state).address.clone())
    }

    fn require_verified_connections(&self, id: &InstanceId) {
        self.control.record(RuntimeOperation::RequireVerifiedConnections, id);
    }

    async fn exec_registration(
        &self,
        id: &InstanceId,
        _ip: Option<&str>,
        script: Secret<String>,
        _timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        self.enter(RuntimeOperation::ExecRegistration, id, cancel).await?;
        self.require_running(id)?;
        let mut state = lock(&self.state);
        state.scripts.push(script.expose().clone());
        let matches = |(fragment, _): &(String, ShellResult)| script.expose().contains(fragment);
        if let Some(index) = state.once.iter().position(matches) {
            return Ok(state.once.remove(index).1);
        }
        let response = state.responses.iter().find(|response| matches(response));
        Ok(response.map(|(_, result)| result.clone()).unwrap_or_default())
    }

    async fn stream_exec(
        &self,
        id: &InstanceId,
        _ip: Option<&str>,
        script: &str,
        _timeout: Duration,
        cancel: &CancellationToken,
        out: &dyn OutputSink,
    ) -> Result<(), RuntimeError> {
        self.enter(RuntimeOperation::StreamExec, id, cancel).await?;
        self.require_running(id)?;
        let chunks = lock(&self.state)
            .live_output
            .clone()
            .ok_or(RuntimeError::StreamUnsupported)?;
        lock(&self.state).scripts.push(script.to_owned());
        for chunk in chunks {
            out.write(&chunk);
        }
        Ok(())
    }

    async fn existing_instance_ids(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        self.control.enter(RuntimeOperation::List, "").await?;
        Ok(lock(&self.state).instances.keys().cloned().collect())
    }

    async fn usage(&self, cancel: &CancellationToken) -> Result<BTreeMap<InstanceId, ResourceUsage>, RuntimeError> {
        cancel
            .run_until_cancelled(self.control.enter(RuntimeOperation::Usage, ""))
            .await
            .ok_or(RuntimeError::Cancelled)??;
        Ok(lock(&self.state).usage.clone())
    }

    async fn state(&self, id: &InstanceId) -> Result<InstanceState, RuntimeError> {
        self.control.enter(RuntimeOperation::List, id).await?;
        Ok(lock(&self.state)
            .instances
            .get(id)
            .copied()
            .unwrap_or(InstanceState::Gone))
    }

    async fn states(&self, ids: &[InstanceId]) -> Result<BTreeMap<InstanceId, InstanceState>, RuntimeError> {
        self.control.enter(RuntimeOperation::List, "").await?;
        let state = lock(&self.state);
        let of = |id: &InstanceId| state.instances.get(id).copied().unwrap_or(InstanceState::Gone);
        Ok(ids.iter().map(|id| (id.clone(), of(id))).collect())
    }

    async fn vm_images_missing(&self, images: &[String]) -> Result<BTreeSet<String>, RuntimeError> {
        self.control.enter(RuntimeOperation::Images, "").await?;
        let is_missing = |image: &&String| lock(&self.state).missing_images.contains(*image);
        Ok(images.iter().filter(is_missing).cloned().collect())
    }

    /// `register <instance> x<count> at <url> with <token>`.
    async fn registration_script(&self, request: RegistrationRequest<'_>) -> Result<Secret<String>, RuntimeError> {
        self.control
            .enter(RuntimeOperation::RegistrationScript, request.instance)
            .await?;
        let own = request.runner_tokens.values().map(|token| token.expose().as_str());
        let tokens: Vec<_> = [request.token.expose().as_str()].into_iter().chain(own).collect();
        Ok(Secret::new(format!(
            "register {} x{} at {} with {}",
            request.instance,
            request.runner_count,
            request.forge.registration_url(),
            tokens.join(" ")
        )))
    }

    async fn teardown(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        self.control.enter(RuntimeOperation::Teardown, id).await?;
        self.set_state(id, InstanceState::Gone);
        Ok(())
    }
}

#[async_trait]
impl VmPhases for FakeRuntime {
    async fn clone_image(
        &self,
        id: &InstanceId,
        _route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.enter(RuntimeOperation::CloneImage, id, cancel).await?;
        self.set_state(id, InstanceState::Stopped);
        Ok(())
    }

    async fn address(
        &self,
        id: &InstanceId,
        _timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<String, RuntimeError> {
        self.enter(RuntimeOperation::Address, id, cancel).await?;
        self.require_running(id)?;
        Ok(lock(&self.state).address.clone().unwrap_or_default())
    }

    async fn stop(&self, id: &InstanceId, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        self.enter(RuntimeOperation::Stop, id, cancel).await?;
        self.require_running(id)?;
        self.set_state(id, InstanceState::Stopped);
        Ok(())
    }
}
