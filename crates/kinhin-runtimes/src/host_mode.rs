//! Runner agents on the machine itself, for repositories whose owner trusts them. Ported from `HostRuntime.swift`.
//!
//! Nothing holds a job in: it has the rights of the user kinhin runs as. An instance is a folder with a runner agent
//! for each of its slots. A [supervisor](supervise_host_runner) looks after each agent, so jobs go on while kinhin
//! restarts, and everything a job started ends with its instance.

mod folder;
mod installer;
mod output;
mod processes;
mod supervisor;

pub use installer::{HostAgentInstaller, HostAgentSource, InstallError};
pub use output::{HOST_OUTPUT, HOST_OUTPUT_AGAIN};
pub use supervisor::{HOST_SUPERVISOR_ARGUMENT, supervise_host_runner};

use std::collections::BTreeMap;
use std::env::consts::EXE_SUFFIX;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_bootstrap::{HostFile, HostRegistration, HostRunner};
use kinhin_core::command::Command;
use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_domain::{
    HostSandboxMode, InstanceId, InstanceNaming, InstanceState, OutputSink, RegistrationRequest, RepoRoute, Runtime,
    RuntimeError, RuntimeHealth, RuntimeId, Secret, ShellResult,
};
use tokio::task::spawn_blocking;
use tokio::time::{Instant, sleep, sleep_until};
use tokio_util::sync::CancellationToken;

use crate::tool::no_result;
use crate::{Error, Services};
use folder::system_error;
use output::Tail;
use processes::Record;
use supervisor::Order;

/// How host mode is set up.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct HostSettings {
    /// Where kinhin keeps its files. The instances and the runner agents are in there.
    pub support: PathBuf,
    /// kinhin's own command, which looks after a runner when it gets [`HOST_SUPERVISOR_ARGUMENT`].
    pub supervisor: PathBuf,
    /// What to do about routes that ask for isolation.
    pub sandbox: HostSandboxMode,
    /// How long a runner has to cancel its job and end, before everything left is killed.
    pub grace: Duration,
    /// How long a runner may take to start.
    pub start_limit: Duration,
}

impl HostSettings {
    /// The usual limits.
    #[must_use]
    pub const fn new(support: PathBuf, supervisor: PathBuf, sandbox: HostSandboxMode) -> Self {
        Self {
            support,
            supervisor,
            sandbox,
            grace: Duration::from_secs(10),
            start_limit: Duration::from_secs(30),
        }
    }
}

/// The runtime for jobs on the machine itself.
pub struct HostRuntime {
    settings: HostSettings,
    naming: InstanceNaming,
    files: Arc<dyn Os>,
    services: Services,
}

impl HostRuntime {
    /// A runtime whose instances `naming` tells from other folders.
    #[must_use]
    pub fn new(settings: HostSettings, naming: InstanceNaming, files: Arc<dyn Os>, services: Services) -> Self {
        Self {
            settings,
            naming,
            files,
            services,
        }
    }

    fn instances(&self) -> PathBuf {
        self.settings.support.join("host-instances")
    }

    fn folder(&self, id: &InstanceId) -> PathBuf {
        self.instances().join(id.as_str())
    }

    fn agent(&self, name: &str) -> PathBuf {
        agent_path(&self.settings.support, name)
    }

    /// Does `work`, which waits for the disk or for processes, where it holds up nothing else.
    async fn blocking<T: Send + 'static>(
        &self,
        what: &'static str,
        work: impl FnOnce(&dyn Os) -> io::Result<T> + Send + 'static,
    ) -> Result<T, RuntimeError> {
        let files = self.files.clone();
        let done = spawn_blocking(move || work(&*files)).await;
        let done = done.map_err(io::Error::from).and_then(|result| result);
        done.map_err(|source| Error::HostFailed { what, source }.into())
    }

    async fn require_agent(&self) -> Result<PathBuf, RuntimeError> {
        let agent = self.agent(AGENT);
        let path = agent.clone();
        let found = self.blocking("looking for the runner agent", move |os| {
            match os.check_executable(&path) {
                Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(None),
                result => result.map(|()| Some(path)),
            }
        });
        found.await?.ok_or(Error::HostAgentMissing(agent).into())
    }

    async fn state_of(&self, id: &InstanceId) -> Result<InstanceState, RuntimeError> {
        let folder = self.folder(id);
        let state = move |os: &dyn Os| {
            let records = folder::read_records(os, &folder)?;
            let Some(records) = records else {
                return Ok(InstanceState::Gone);
            };
            // No runner started here yet, so there is nothing that could have ended.
            let is_new = records.is_empty();
            let mut answers = records.iter().map(Record::is_alive);
            let decisive = answers.find(|is_alive| !matches!(is_alive, Ok(false)));
            decisive.unwrap_or(Ok(is_new)).map(|is_running| {
                if is_running {
                    InstanceState::Running
                } else {
                    InstanceState::Stopped
                }
            })
        };
        self.blocking("looking for the runners", state).await
    }

    /// Ends what runs in the folder of the instance.
    async fn end(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        let (folder, grace) = (self.folder(id), self.settings.grace);
        let end = move |os: &dyn Os| {
            let records = folder::read_records(os, &folder);
            records.and_then(|records| processes::end(&records.unwrap_or_default(), grace))
        };
        self.blocking("ending the runners", end).await
    }

    /// Registers one runner, whose folder may not exist yet. The token is on the disk only meanwhile.
    async fn register(
        &self,
        agent: &Path,
        folder: PathBuf,
        runner: HostRunner,
        deadline: Instant,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let command = Command {
            directory: Some(folder.clone()),
            timeout: deadline.saturating_duration_since(Instant::now()),
            ..Command::new(agent, runner.register.clone())
        };
        let token = folder.join(&runner.token.name);
        let prepare = move |os: &dyn Os| {
            // What an attempt before this one left would be taken for the registration.
            let removed = folder::remove(os, &folder);
            removed.and_then(|()| create_private_directory(os, &folder).map_err(system_error))?;
            for name in &runner.folders {
                create_private_directory(os, &folder.join(name)).map_err(system_error)?;
            }
            [&runner.config, &runner.token]
                .into_iter()
                .try_for_each(|file: &HostFile| {
                    let written = write_private_file(os, file.content.as_bytes(), &folder.join(&file.name));
                    written.map_err(system_error)
                })
        };
        self.blocking("preparing a runner", prepare).await?;
        let result = self.services.runner.run(&command, cancel).await;
        let remove = move |os: &dyn Os| os.remove_file(&token);
        self.blocking("removing the registration token", remove).await?;
        result.map_err(no_result)
    }
}

/// Where the agent `name` is, for the kinhin that keeps its files in `support`.
fn agent_path(support: &Path, name: &str) -> PathBuf {
    support.join("host-runner").join(format!("{name}{EXE_SUFFIX}"))
}

/// The runner agent of Gitea and Forgejo, the only one so far.
const AGENT: &str = "gitea-runner";
/// Between two looks at the logs of the jobs.
const OUTPUT_PAUSE: Duration = Duration::from_secs(1);

#[async_trait]
impl Runtime for HostRuntime {
    fn id(&self) -> RuntimeId {
        RuntimeId::Host
    }

    async fn health(&self) -> RuntimeHealth {
        match self.require_agent().await {
            Ok(_) => RuntimeHealth::Ready,
            Err(RuntimeError::Provider(error)) if matches!(error.downcast_ref(), Some(Error::HostAgentMissing(_))) => {
                RuntimeHealth::Missing {
                    tool: "host runner agent".to_owned(),
                    fix: "kinhin setup repair host-agent (installs the Gitea runner agent on this machine)".to_owned(),
                }
            }
            Err(error) => RuntimeHealth::Broken(error.to_string()),
        }
    }

    /// Makes the folder of the instance.
    async fn provision(
        &self,
        id: &InstanceId,
        _route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        if let HostSandboxMode::Refuse(scope) = &self.settings.sandbox {
            return Err(Error::HostIsolation(scope.clone()).into());
        }
        if let Some(warning) = self.settings.sandbox.warning() {
            self.services.log.warn(id.as_str(), &warning);
        }
        self.require_agent().await?;
        if cancel.is_cancelled() {
            return Err(RuntimeError::Cancelled);
        }
        let folder = self.folder(id);
        let make = move |os: &dyn Os| create_private_directory(os, &folder).map_err(system_error);
        self.blocking("making the folder of the instance", make).await
    }

    async fn await_ready(
        &self,
        _id: &InstanceId,
        _timeout: Duration,
        _cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError> {
        Ok(None)
    }

    /// `script` is what [`registration_script`](Runtime::registration_script) gave: no script, but what to run.
    async fn exec_registration(
        &self,
        id: &InstanceId,
        _ip: Option<&str>,
        script: Secret<String>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let registration = HostRegistration::from_text(&script).map_err(|source| Error::UnexpectedOutput {
            what: "host: reading the registration".to_owned(),
            source,
        })?;
        let deadline = Instant::now() + timeout;
        let agent = self.agent(&registration.agent);
        self.end(id).await?;
        // All register before the first one starts: from then on a job could read the token of the next one.
        for runner in &registration.runners {
            let folder = self.folder(id).join(&runner.folder);
            let result = self.register(&agent, folder, runner.clone(), deadline, cancel).await?;
            if !result.succeeded() {
                return Ok(result);
            }
        }
        for runner in &registration.runners {
            if cancel.is_cancelled() {
                return Err(RuntimeError::Cancelled);
            }
            let order = Order {
                folder: self.folder(id).join(&runner.folder),
                program: agent.clone(),
                arguments: runner.run.clone(),
            };
            let started = supervisor::request(&self.settings.supervisor, &order, self.settings.start_limit).await;
            started.map_err(|source| Error::HostFailed {
                what: "starting a runner",
                source,
            })?;
        }
        let count = registration.runners.len();
        Ok(ShellResult {
            exit_code: 0,
            stdout: format!("{count} runner(s) started on the host\n"),
            stderr: String::new(),
        })
    }

    /// The logs of the jobs, as they grow: for [`HOST_OUTPUT`] from their start, for [`HOST_OUTPUT_AGAIN`] from now on.
    /// Nothing else can run here. In Swift this runtime has no live output.
    async fn stream_exec(
        &self,
        id: &InstanceId,
        _ip: Option<&str>,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
        out: &dyn OutputSink,
    ) -> Result<(), RuntimeError> {
        let mut tail = match script {
            HOST_OUTPUT => Tail::new(self.folder(id), false),
            HOST_OUTPUT_AGAIN => Tail::new(self.folder(id), true),
            _ => return Err(RuntimeError::StreamUnsupported),
        };
        let deadline = Instant::now() + timeout;
        loop {
            let read = move |os: &dyn Os| {
                let text = tail.read(os);
                Ok((tail, text))
            };
            let text;
            (tail, text) = self.blocking("reading the output of the jobs", read).await?;
            if !text.is_empty() {
                out.write(&text);
            }
            tokio::select! {
                () = cancel.cancelled() => return Err(RuntimeError::Cancelled),
                () = sleep_until(deadline) => return Ok(()),
                () = sleep(OUTPUT_PAUSE) => {}
            }
        }
    }

    async fn existing_instance_ids(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        let instances = self.instances();
        let list = move |os: &dyn Os| match os.read_dir(&instances) {
            Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(Vec::new()),
            names => names,
        };
        let names = self.blocking("listing the instances", list).await?;
        let ours = names
            .iter()
            .filter_map(|name| self.naming.existing_instance_id(&name.to_string_lossy()).ok());
        Ok(ours.collect())
    }

    /// Stopped when none of its runners is left, as after a restart of the machine.
    async fn state(&self, id: &InstanceId) -> Result<InstanceState, RuntimeError> {
        self.state_of(id).await
    }

    async fn states(&self, ids: &[InstanceId]) -> Result<BTreeMap<InstanceId, InstanceState>, RuntimeError> {
        let mut states = BTreeMap::new();
        for id in ids {
            states.insert(id.clone(), self.state_of(id).await?);
        }
        Ok(states)
    }

    async fn registration_script(&self, request: RegistrationRequest<'_>) -> Result<Secret<String>, RuntimeError> {
        let registration = kinhin_bootstrap::host_registration(&request, &self.folder(request.instance))?;
        Ok(registration.to_text())
    }

    /// The folder goes last: as long as something of the instance may run, it is what tells of it.
    async fn teardown(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        self.end(id).await?;
        let folder = self.folder(id);
        let remove = move |os: &dyn Os| folder::remove(os, &folder);
        self.blocking("removing the folder of the instance", remove).await
    }
}
