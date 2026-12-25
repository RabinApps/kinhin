//! Runner agents on the machine itself, for repositories whose owner trusts them. Ported from `HostRuntime.swift`.
//!
//! Nothing holds a job in: it has the rights of the user kinhin runs as. An instance is a folder with a runner agent
//! for each of its slots. A [supervisor](supervise_host_runner) looks after each agent, so jobs go on while kinhin
//! restarts, and everything a job started ends with its instance.

mod archive;
mod folder;
mod installer;
mod output;
mod processes;
mod removal;
mod supervisor;

pub use archive::ArchiveError;
pub use installer::{HostAgentInstaller, HostAgentSource, InstallError, Installed};
pub use kinhin_bootstrap::HostAgent;
pub(crate) use output::step_log;
pub use output::{HOST_GUEST_JOBS, HOST_OUTPUT, HOST_OUTPUT_AGAIN};
/// Makes this process the one that everything it starts from now on ends with, however it ends.
///
/// # Errors
/// When Windows refuses.
#[cfg(windows)]
pub fn end_all_with_this_process() -> io::Result<()> {
    processes::enter()
}

pub(crate) use supervisor::own_variables;
pub use supervisor::{HOST_SUPERVISOR_ARGUMENT, supervise_host_runner};

use std::collections::BTreeMap;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_bootstrap::{HostCommand, HostFile, HostRefusal, HostRegistration, HostRunner};
use kinhin_core::command::Command;
use kinhin_core::host::OS;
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
    /// Where that command is after an update that removed the one which runs now, if that is another place.
    pub updated_supervisor: Option<PathBuf>,
    /// What to do about routes that ask for isolation.
    pub sandbox: HostSandboxMode,
    /// How long a runner has to cancel its job and end, before everything left is killed.
    pub grace: Duration,
    /// How long a runner may take to start.
    pub start_limit: Duration,
    /// How long a runner that nothing vouches for has to run before it counts as started.
    pub settle: Duration,
}

impl HostSettings {
    /// The usual limits.
    #[must_use]
    pub const fn new(support: PathBuf, supervisor: PathBuf, sandbox: HostSandboxMode) -> Self {
        Self {
            support,
            supervisor,
            updated_supervisor: None,
            sandbox,
            grace: Duration::from_secs(10),
            start_limit: Duration::from_secs(30),
            settle: Duration::from_secs(5),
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

    /// Fails unless one of `agents` is installed.
    async fn require_agent(&self, agents: &'static [HostAgent]) -> Result<(), RuntimeError> {
        let support = self.settings.support.clone();
        let look = move |os: &dyn Os| {
            let mut missing = None;
            for agent in agents {
                let path = agent_path(&support, *agent);
                match os.check_executable(&path) {
                    Err(error) if error.kind() == io::ErrorKind::NotFound => missing = missing.or(Some(path)),
                    result => return result.map(|()| None),
                }
            }
            Ok(missing)
        };
        let missing = self.blocking("looking for the runner agent", look).await?;
        missing.map_or(Ok(()), |path| Err(Error::HostAgentMissing(path).into()))
    }

    /// The command that looks after a runner. The one of this very version while it is there.
    async fn supervisor(&self) -> Result<PathBuf, RuntimeError> {
        let (own, updated) = (
            self.settings.supervisor.clone(),
            self.settings.updated_supervisor.clone(),
        );
        let look = move |os: &dyn Os| {
            let mut places = [Some(own), updated].into_iter().flatten();
            Ok(places.find(|place| os.check_executable(place).is_ok()))
        };
        let found = self.blocking("looking for kinhin's own program", look).await;
        found.and_then(|found| found.ok_or_else(|| Error::SupervisorMissing(self.settings.supervisor.clone()).into()))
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
        agent: HostAgent,
        folder: PathBuf,
        runner: HostRunner,
        deadline: Instant,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let command = runner.register.as_ref().map(|register| {
            let environment = register.environment.clone().into_iter();
            Command {
                directory: Some(folder.clone()),
                environment: environment.map(|(name, value)| (name, Secret::new(value))).collect(),
                ..Command::new(self.program(agent, register, &folder), register.arguments.clone())
            }
        });
        let token = runner.token.as_ref().map(|token| folder.join(&token.name));
        let template = agent.is_copied().then(|| agent_folder(&self.settings.support, agent));
        let prepare = move |os: &dyn Os| {
            // What an attempt before this one left would be taken for the registration.
            let removed = folder::remove(os, &folder);
            removed.and_then(|()| create_private_directory(os, &folder).map_err(system_error))?;
            if let Some(template) = &template {
                archive::copy(os, template, &folder)?;
            }
            for name in &runner.folders {
                create_private_directory(os, &folder.join(name)).map_err(system_error)?;
            }
            [&runner.config, &runner.token]
                .into_iter()
                .flatten()
                .try_for_each(|file: &HostFile| {
                    let written = write_private_file(os, file.content.as_bytes(), &folder.join(&file.name));
                    written.map_err(system_error)
                })
        };
        self.blocking("preparing a runner", prepare).await?;
        // The forge has made it already.
        let Some(command) = command else {
            return Ok(DONE);
        };
        let command = Command {
            timeout: deadline.saturating_duration_since(Instant::now()),
            ..command
        };
        let result = self.services.runner.run(&command, cancel).await;
        let remove = move |os: &dyn Os| token.map_or(Ok(()), |token| os.remove_file(&token));
        self.blocking("removing the registration token", remove).await?;
        result
            .map(|result| refused(result, runner.refusal.as_ref()))
            .map_err(no_result)
    }

    /// Where the program of `command` is, for the runner in `folder`.
    fn program(&self, agent: HostAgent, command: &HostCommand, folder: &Path) -> PathBuf {
        let programs = if agent.is_copied() {
            folder.to_path_buf()
        } else {
            agent_folder(&self.settings.support, agent)
        };
        within(programs, &command.program)
    }
}

/// `result`, or a failure when the agent said what must keep the runner from starting.
fn refused(result: ShellResult, refusal: Option<&HostRefusal>) -> ShellResult {
    let has_said = |refusal: &&HostRefusal| {
        [&result.stdout, &result.stderr]
            .iter()
            .any(|text| text.contains(&refusal.said))
    };
    match refusal.filter(has_said) {
        Some(refusal) if result.succeeded() => ShellResult {
            exit_code: 1,
            stdout: String::new(),
            stderr: refusal.why.clone(),
        },
        _ => result,
    }
}

/// The folder with all agents.
fn agents_folder(support: &Path) -> PathBuf {
    support.join("host-runner")
}

/// The folder with the programs of `agent`, for the kinhin that keeps its files in `support`.
#[must_use]
pub fn agent_folder(support: &Path, agent: HostAgent) -> PathBuf {
    let folder = agents_folder(support);
    agent.folder().map_or(folder.clone(), |name| folder.join(name))
}

/// The program that is there when `agent` is installed.
fn agent_path(support: &Path, agent: HostAgent) -> PathBuf {
    within(agent_folder(support, agent), agent.program(OS))
}

/// `name`, which has slashes on every system, in `folder`.
fn within(mut folder: PathBuf, name: &str) -> PathBuf {
    folder.extend(name.split('/'));
    folder
}

/// Every agent this runtime can use.
const AGENTS: &[HostAgent] = &[
    HostAgent::Gitea,
    HostAgent::GitHub,
    HostAgent::GitLab,
    HostAgent::Bitbucket,
];
/// The result of a registration that had nothing to do.
const DONE: ShellResult = ShellResult {
    exit_code: 0,
    stdout: String::new(),
    stderr: String::new(),
};
/// Between two looks at the logs of the jobs.
const OUTPUT_PAUSE: Duration = Duration::from_secs(1);

#[async_trait]
impl Runtime for HostRuntime {
    fn id(&self) -> RuntimeId {
        RuntimeId::Host
    }

    /// Ready with one agent, whose forge may not be the one of an account: the checklist of the setup tells.
    async fn health(&self) -> RuntimeHealth {
        match self.require_agent(AGENTS).await {
            Ok(()) => RuntimeHealth::Ready,
            Err(RuntimeError::Provider(error)) if matches!(error.downcast_ref(), Some(Error::HostAgentMissing(_))) => {
                RuntimeHealth::Missing {
                    tool: "host runner agent".to_owned(),
                    fix: "kinhin setup repair host-agent (installs the runner agent on this machine)".to_owned(),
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
        if let Some(warning) = self.settings.sandbox.warning(OS) {
            self.services.log.warn(id.as_str(), &warning);
        }
        self.require_agent(AGENTS).await?;
        // Before the forge makes a runner that could not start.
        self.supervisor().await?;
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

    /// `script` is what [`registration_script`](Runtime::registration_script) gave: no script, but what to run. Or it is
    /// [`HOST_GUEST_JOBS`].
    async fn exec_registration(
        &self,
        id: &InstanceId,
        _ip: Option<&str>,
        script: Secret<String>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        if script.expose() == HOST_GUEST_JOBS {
            let instance = self.folder(id);
            let read = move |os: &dyn Os| output::guest_jobs(os, &instance);
            let stdout = self.blocking("reading the logs of the runners", read).await?;
            return Ok(ShellResult { stdout, ..DONE });
        }
        let registration = HostRegistration::from_text(&script).map_err(|source| Error::UnexpectedOutput {
            what: "host: reading the registration".to_owned(),
            source,
        })?;
        let deadline = Instant::now() + timeout;
        let agent = registration.agent;
        let supervisor = self.supervisor().await?;
        self.end(id).await?;
        // All register before the first one starts: from then on a job could read the token of the next one.
        for runner in &registration.runners {
            let folder = self.folder(id).join(&runner.folder);
            let result = self.register(agent, folder, runner.clone(), deadline, cancel).await?;
            if !result.succeeded() {
                return Ok(result);
            }
        }
        for runner in &registration.runners {
            if cancel.is_cancelled() {
                return Err(RuntimeError::Cancelled);
            }
            let folder = self.folder(id).join(&runner.folder);
            let order = Order {
                program: self.program(agent, &runner.run, &folder),
                arguments: runner.run.arguments.clone(),
                environment: runner.run.environment.clone(),
                removal: runner.removal.clone(),
                input: runner.input.clone(),
                settle: runner.settles.then_some(self.settings.settle),
                folder,
            };
            let started = supervisor::request(&supervisor, &order, self.settings.start_limit).await;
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
        let (folder, agents) = (self.folder(request.instance), agents_folder(&self.settings.support));
        let registration = kinhin_bootstrap::host_registration(&request, &folder, &agents, OS)?;
        // Another forge's may be there alone.
        let agent = match registration.agent {
            HostAgent::Gitea => &[HostAgent::Gitea],
            HostAgent::GitHub => &[HostAgent::GitHub],
            HostAgent::GitLab => &[HostAgent::GitLab],
            HostAgent::Bitbucket => &[HostAgent::Bitbucket],
        };
        self.require_agent(agent).await?;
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
