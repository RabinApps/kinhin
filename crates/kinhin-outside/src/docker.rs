//! A step in a Docker container of a Linux host. `DockerStepEnvironment.swift`.
//!
//! The container has exactly the limits and the firewall of a strict runner, and nothing that widens them. Its folders
//! are bind mounts. Commands go through `docker exec`, so no server, key or address is needed. The images run as root, so
//! after every command the folders are handed back to this machine's user, as whom the runner reads and deletes them; the
//! end does it once more from a throwaway container.

use std::net::Ipv4Addr;
use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::command::Command;
use kinhin_domain::{InstanceId, Runtime, RuntimeError, Secret, ShellResult, StepEnvironmentKind, StepSystem};
use kinhin_runtimes::{DockerRuntime, Services, Tool};
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use crate::Error;
use crate::step::{Admit, StepEnvironment, StepGuest, StepMount, StepOutput};
use crate::text::is_plain_path;

/// How long the image may be away: `kinhin image prepare` replaces it in another process.
const IMAGE_TIME: Duration = Duration::from_mins(2);
const IMAGE_PAUSE: Duration = Duration::from_secs(1);
const SHORT: Duration = Duration::from_mins(1);
/// A step can leave a lot of files.
const HAND_BACK_TIME: Duration = Duration::from_mins(10);
/// The least time that a container has to answer its first command.
const FIRST_COMMAND: Duration = Duration::from_secs(30);

/// Runs a command and hands over both of its outputs byte for byte while it runs.
#[async_trait]
pub trait ByteRunner: Send + Sync {
    /// Returns the exit status of `command`. A command that was cancelled or ran out of time is gone.
    async fn stream(
        &self,
        command: &Command,
        output: &dyn StepOutput,
        cancel: &CancellationToken,
    ) -> Result<i32, Error>;
}

/// The containers of the steps of one instance, one at a time.
pub struct DockerSteps {
    id: InstanceId,
    runtime: DockerRuntime,
    services: Services,
    bytes: Box<dyn ByteRunner>,
    boot_time: Duration,
    /// Whom the folders are handed back to, as `user:group`.
    owner: String,
    state: Mutex<State>,
}

#[derive(Default)]
struct State {
    /// How many were started, so that a step's address is not the one before's.
    starts: u8,
    /// What the running container has mounted. Every hand-back covers it.
    mounts: Vec<StepMount>,
}

impl DockerSteps {
    /// Those of `id` in the containers of `runtime`. `owner` is the user and group that the runner runs as.
    #[must_use]
    pub fn new(
        id: InstanceId,
        runtime: DockerRuntime,
        services: Services,
        bytes: Box<dyn ByteRunner>,
        boot_time: Duration,
        owner: (u32, u32),
    ) -> Self {
        Self {
            id,
            runtime,
            services,
            bytes,
            boot_time,
            owner: format!("{}:{}", owner.0, owner.1),
            state: Mutex::default(),
        }
    }

    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn unavailable(&self, reason: impl Into<String>) -> Error {
        Error::unavailable(self.id.as_str(), reason)
    }

    /// Runs `docker` with `arguments`.
    async fn run(
        &self,
        arguments: Vec<String>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<(Tool, ShellResult), Error> {
        let tool = self.runtime.tool()?;
        let result = tool.run(&tool.command(arguments, timeout), cancel).await?;
        Ok((tool, result))
    }

    /// Gives `paths` and everything below them to the owner. A link is changed itself, never what it points to.
    fn chown(&self, paths: impl Iterator<Item = String>) -> Vec<String> {
        let mut words = ["chown", "-R", "-h", &self.owner, "--"].map(str::to_owned).to_vec();
        words.extend(paths);
        words
    }

    /// As root in the step's container. One that fails is only noted, as the command's result still stands and the end
    /// tries again, unless the container is gone.
    async fn hand_back(&self) -> Result<(), Error> {
        let mounts = self.state().mounts.clone();
        if mounts.is_empty() {
            return Ok(());
        }
        let mut words = ["exec", "--user", "0", self.id.as_str()].map(str::to_owned).to_vec();
        words.extend(self.chown(mounts.into_iter().map(|mount| mount.guest_path)));
        // Also after a command that was cancelled: its files are there.
        let (tool, result) = self.run(words, HAND_BACK_TIME, &CancellationToken::new()).await?;
        if result.succeeded() {
            return Ok(());
        }
        let why = tool.excerpt(&result);
        if is_gone(&result) {
            return Err(self.unavailable(format!("the step's container is gone, its files still root's: {why}")));
        }
        let text = format!("handing the step's files to this host's user failed: {why}");
        self.services.log.warn(self.id.as_str(), &text);
        Ok(())
    }

    /// Hands back what the container left as root's, or started after the last command, from a throwaway container with
    /// no network and only the rights that this needs.
    async fn hand_back_at_the_end(&self, mounts: &[StepMount]) -> Result<(), Error> {
        // Else a process that the step left could write another file of root's afterwards.
        let kill = ["kill", self.id.as_str()].map(str::to_owned).to_vec();
        let forever = CancellationToken::new();
        let (tool, killed) = self.run(kill, SHORT, &forever).await?;
        if !killed.succeeded() && !is_gone(&killed) {
            let text = format!("stopping the step's container failed: {}", tool.excerpt(&killed));
            self.services.log.warn(self.id.as_str(), &text);
        }
        let mut words = [
            "run",
            "--rm",
            "--pull",
            "never",
            "--network",
            "none",
            "--cap-drop",
            "ALL",
            "--cap-add",
            "CHOWN",
            "--cap-add",
            "DAC_OVERRIDE",
            "--cap-add",
            "FOWNER",
            "--security-opt",
            "no-new-privileges",
            "--user",
            "0:0",
        ]
        .map(str::to_owned)
        .to_vec();
        for mount in mounts {
            words.extend(["--mount".to_owned(), bind(mount)]);
        }
        words.push(self.runtime.image().to_owned());
        words.extend(self.chown(mounts.iter().map(|mount| mount.guest_path.clone())));
        let (tool, result) = self.run(words, HAND_BACK_TIME, &forever).await?;
        let what = format!("docker: handing {}'s step files to this host's user", self.id);
        tool.require(result, what)?;
        Ok(())
    }

    fn exec_command(&self, script: &str, timeout: Duration) -> Result<(Tool, Command), RuntimeError> {
        let tool = self.runtime.tool()?;
        let command = Command {
            // Not in an argument, which every user of this machine can read.
            input: Some(Secret::new(script.as_bytes().to_vec())),
            ..tool.command(["exec", "-i", self.id.as_str(), "/bin/sh", "-s"], timeout)
        };
        Ok((tool, command))
    }

    async fn shell(&self, script: &str, timeout: Duration, cancel: &CancellationToken) -> Result<ShellResult, Error> {
        let (tool, command) = self.exec_command(script, timeout)?;
        Ok(tool.run(&command, cancel).await?)
    }

    /// The system of the new container, once a command runs in it.
    async fn system(&self, cancel: &CancellationToken) -> Result<StepSystem, Error> {
        let said = self
            .shell("uname -s\n", self.boot_time.max(FIRST_COMMAND), cancel)
            .await?;
        let system = StepSystem::from_uname(&said.stdout);
        let system = system.filter(|system| said.succeeded() && *system == StepSystem::Linux);
        system.ok_or_else(|| self.unavailable("the step's container is not Linux, or runs no command"))
    }
}

/// What follows `--mount`. A source that is not there is an error, and is not made as root.
fn bind(mount: &StepMount) -> String {
    format!("type=bind,source={},target={}", mount.host_path, mount.guest_path)
}

/// Whether the fields of `--mount`, which commas separate and quotes may hold, can carry `path`.
fn is_mountable(path: &str) -> bool {
    is_plain_path(path) && !path.contains([',', '"', '\''])
}

/// Whether a command failed because the container is not there or does not run.
fn is_gone(result: &ShellResult) -> bool {
    let said = result.stderr.to_lowercase();
    said.contains("no such container") || said.contains("is not running")
}

#[async_trait]
impl StepEnvironment for DockerSteps {
    fn kind(&self) -> StepEnvironmentKind {
        StepEnvironmentKind::Docker
    }

    async fn prepare(&self, cancel: &CancellationToken) -> Result<(), Error> {
        let started = Instant::now();
        let image = self.runtime.image();
        loop {
            let ask = ["image", "inspect", "--format", "{{.Id}}", image]
                .map(str::to_owned)
                .to_vec();
            if self.run(ask, SHORT, cancel).await?.1.succeeded() {
                return Ok(());
            }
            if started.elapsed() >= IMAGE_TIME {
                let text = format!("there is no Docker image '{image}': kinhin image prepare --docker");
                return Err(self.unavailable(text));
            }
            let _: Option<()> = cancel.run_until_cancelled(sleep(IMAGE_PAUSE)).await;
        }
    }

    async fn start(
        &self,
        mounts: &[StepMount],
        admit: &Admit<'_>,
        cancel: &CancellationToken,
    ) -> Result<StepGuest, Error> {
        let unsafe_mount = mounts
            .iter()
            .find(|mount| !is_mountable(&mount.host_path) || !is_mountable(&mount.guest_path));
        if let Some(mount) = unsafe_mount {
            return Err(Error::refused(format!("a container mount for '{}'", mount.name)));
        }
        let flags: Vec<_> = mounts.iter().map(bind).collect();
        // Before it starts: whatever becomes of the start, the end hands them back.
        mounts.clone_into(&mut self.state().mounts);
        self.runtime.provision_step(&self.id, &flags, cancel).await?;
        let system = self.system(cancel).await?;
        admit(system)?;
        let mut state = self.state();
        // Never 0, and one byte is enough: a runner knows only the address of its last step.
        state.starts = state.starts % 254 + 1;
        let address = Ipv4Addr::new(192, 0, 2, state.starts);
        drop(state);
        Ok(StepGuest { address, system })
    }

    async fn exec(
        &self,
        script: &str,
        output: Option<&dyn StepOutput>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, Error> {
        let result = match output {
            None => self.shell(script, timeout, cancel).await?,
            Some(output) => {
                let (_, command) = self.exec_command(script, timeout)?;
                ShellResult {
                    exit_code: self.bytes.stream(&command, output, cancel).await?,
                    ..ShellResult::default()
                }
            }
        };
        self.hand_back().await?;
        Ok(result)
    }

    /// The files first, once nothing of the step runs any more, then the container. A hand-back that failed is an error
    /// once the container is gone, and is tried again next time.
    async fn destroy(&self) -> Result<(), Error> {
        let mounts = self.state().mounts.clone();
        let handed = if mounts.is_empty() {
            Ok(())
        } else {
            self.hand_back_at_the_end(&mounts).await
        };
        if handed.is_ok() {
            self.state().mounts.clear();
        }
        self.runtime.teardown(&self.id).await?;
        handed
    }
}
