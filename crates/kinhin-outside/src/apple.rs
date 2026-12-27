//! A step in an Apple container, which is a small VM with a Linux kernel of its own. `AppleContainerStepEnvironment.swift`.
//!
//! The container has exactly the limits, the firewall and the network of its own that a strict runner has, and neither a
//! Docker nor the flags of its pool. Its folders are mounts, whose files are this Mac's user's. Commands go through
//! `container exec`, so no server, key or address is needed.

use std::sync::{Mutex, PoisonError};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_core::command::Command;
use kinhin_domain::{InstanceId, Runtime, Secret, ShellResult, StepEnvironmentKind, StepSystem};
use kinhin_runtimes::{AppleContainerRuntime, Tool};
use tokio_util::sync::CancellationToken;

use crate::Error;
use crate::docker::ByteRunner;
use crate::step::{Admit, StepEnvironment, StepGuest, StepMount, StepOutput, Tokens, Window};
use crate::text::{is_plain_path, shown};

/// The least time that a container has to answer its first command.
const FIRST_COMMAND: Duration = Duration::from_secs(30);

/// The containers of the steps of one instance, one at a time.
pub struct AppleSteps {
    id: InstanceId,
    runtime: AppleContainerRuntime,
    bytes: Box<dyn ByteRunner>,
    boot_time: Duration,
    /// Held only to take one.
    addresses: Mutex<Tokens>,
}

impl AppleSteps {
    /// Those of `id` in the containers of `runtime`.
    #[must_use]
    pub fn new(
        id: InstanceId,
        runtime: AppleContainerRuntime,
        bytes: Box<dyn ByteRunner>,
        boot_time: Duration,
    ) -> Self {
        Self {
            id,
            runtime,
            bytes,
            boot_time,
            addresses: Mutex::default(),
        }
    }

    fn unavailable(&self, reason: impl Into<String>) -> Error {
        Error::unavailable(self.id.as_str(), reason)
    }

    fn exec_command(&self, script: &str, timeout: Duration) -> Result<(Tool, Command), Error> {
        let tool = self.runtime.tool()?;
        let command = Command {
            // Not in an argument, which every user of this Mac can read.
            input: Some(Secret::new(script.as_bytes().to_vec())),
            ..tool.command(["exec", "-i", self.id.as_str(), "/bin/sh", "-s"], timeout)
        };
        Ok((tool, command))
    }

    async fn shell(&self, script: &str, timeout: Duration, cancel: &CancellationToken) -> Result<ShellResult, Error> {
        let (tool, command) = self.exec_command(script, timeout)?;
        Ok(tool.run(&command, cancel).await?)
    }
}

/// What follows `--volume`.
fn volume(mount: &StepMount) -> Result<String, Error> {
    let StepMount {
        host_path, guest_path, ..
    } = mount;
    let is_fit = |path: &str| is_plain_path(path) && !path.contains(':');
    if is_fit(host_path) && is_fit(guest_path) {
        Ok(format!("{host_path}:{guest_path}"))
    } else {
        Err(Error::refused(format!(
            "a container mount at '{}'",
            shown(guest_path, 200)
        )))
    }
}

#[async_trait]
impl StepEnvironment for AppleSteps {
    fn kind(&self) -> StepEnvironmentKind {
        StepEnvironmentKind::AppleContainer
    }

    async fn prepare(&self, cancel: &CancellationToken) -> Result<(), Error> {
        let (image, window) = (self.runtime.image(), Window::of_image());
        while !self.runtime.missing_images(&[image]).await?.is_empty() {
            if !window.goes_on(cancel).await? {
                let text = format!("there is no container image '{image}': kinhin image prepare");
                return Err(self.unavailable(text));
            }
        }
        Ok(())
    }

    async fn start(
        &self,
        mounts: &[StepMount],
        admit: &Admit<'_>,
        cancel: &CancellationToken,
    ) -> Result<StepGuest, Error> {
        let volumes = mounts.iter().map(volume).collect::<Result<Vec<_>, _>>()?;
        self.runtime.provision_step(&self.id, &volumes, cancel).await?;
        let patience = self.boot_time.max(FIRST_COMMAND);
        let said = self.shell("uname -s\n", patience, cancel).await?;
        let system = StepSystem::from_uname(&said.stdout);
        let system = system.filter(|system| said.succeeded() && *system == StepSystem::Linux);
        let system = system.ok_or_else(|| self.unavailable("the step's container is not Linux, or runs no command"))?;
        admit(system)?;
        let address = self.addresses.lock().unwrap_or_else(PoisonError::into_inner).next();
        Ok(StepGuest { address, system })
    }

    async fn exec(
        &self,
        script: &str,
        output: Option<&dyn StepOutput>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, Error> {
        let Some(output) = output else {
            return self.shell(script, timeout, cancel).await;
        };
        let (_, command) = self.exec_command(script, timeout)?;
        Ok(ShellResult {
            exit_code: self.bytes.stream(&command, output, cancel).await?,
            ..ShellResult::default()
        })
    }

    async fn destroy(&self) -> Result<(), Error> {
        Ok(self.runtime.teardown(&self.id).await?)
    }
}
