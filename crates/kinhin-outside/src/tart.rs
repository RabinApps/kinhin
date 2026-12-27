//! A step in a VM of Tart, with macOS or Linux as its image is. `TartStepEnvironment.swift`.
//!
//! The VM is on the network of a strict one. It is reached over SSH, with the host key that the guest agent told, and
//! deleted afterwards.

use std::net::Ipv4Addr;
use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use async_trait::async_trait;
use kinhin_domain::{InstanceId, ShellResult, StepEnvironmentKind, StepSystem};
use kinhin_runtimes::TartRuntime;
use tokio_util::sync::CancellationToken;

use crate::Error;
use crate::docker::ByteRunner;
use crate::guest::guest_path;
use crate::step::{Admit, StepEnvironment, StepGuest, StepMount, StepOutput, Window};
use crate::text::shown;

/// An address is known well before the server for SSH answers.
const SSH_TIME: Duration = Duration::from_mins(2);
const FIRST_COMMAND: Duration = Duration::from_secs(20);

/// macOS mounts all shares of a VM by itself, each below this one folder. A Linux guest has to be told.
const MOUNT_ON_LINUX: &str = r#"sudo -n mkdir -p "$shares" </dev/null \
  && sudo -n mount -t virtiofs com.apple.virtio-fs.automount "$shares" </dev/null \
  || failed "mounting the step's folders in the VM failed"
"#;

/// The VMs of the steps of one instance, one at a time.
pub struct TartSteps {
    id: InstanceId,
    runtime: TartRuntime,
    image: String,
    bytes: Box<dyn ByteRunner>,
    boot_time: Duration,
    /// Where the running VM is. Held only to read or replace it.
    address: Mutex<Option<Ipv4Addr>>,
}

impl TartSteps {
    /// Those of `id` in the VMs of `runtime`, each a clone of `image`.
    #[must_use]
    pub fn new(
        id: InstanceId,
        runtime: TartRuntime,
        image: String,
        bytes: Box<dyn ByteRunner>,
        boot_time: Duration,
    ) -> Self {
        Self {
            id,
            runtime,
            image,
            bytes,
            boot_time,
            address: Mutex::default(),
        }
    }

    fn address(&self) -> MutexGuard<'_, Option<Ipv4Addr>> {
        self.address.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn unavailable(&self, reason: impl Into<String>) -> Error {
        Error::unavailable(self.id.as_str(), reason)
    }

    async fn shell(
        &self,
        address: Ipv4Addr,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, Error> {
        let (tool, command) = self.runtime.step_command(&self.id, address, script, timeout)?;
        Ok(tool.run(&command, cancel).await?)
    }

    /// What the new VM runs, once it answers over SSH. One that calls itself something else is held to be a Mac, which asks
    /// the most of the front end.
    async fn system(&self, address: Ipv4Addr, cancel: &CancellationToken) -> Result<StepSystem, Error> {
        let window = Window::new(SSH_TIME);
        loop {
            let said = self.shell(address, "uname -s\n", FIRST_COMMAND, cancel).await?;
            if said.succeeded() {
                return Ok(StepSystem::from_uname(&said.stdout).unwrap_or(StepSystem::MacOs));
            }
            if !window.goes_on(cancel).await? {
                let why = shown(said.stderr.trim(), 500);
                return Err(self.unavailable(format!("the step's VM does not answer over SSH: {why}")));
            }
        }
    }
}

/// The name and the folder of a share. Tart puts each directly below one folder of the guest.
fn share(mount: &StepMount) -> Result<(String, String), Error> {
    if mount.guest_path == guest_path(&mount.name) {
        Ok((mount.name.clone(), mount.host_path.clone()))
    } else {
        Err(Error::refused(format!(
            "a Tart share at '{}'",
            shown(&mount.guest_path, 200)
        )))
    }
}

#[async_trait]
impl StepEnvironment for TartSteps {
    fn kind(&self) -> StepEnvironmentKind {
        StepEnvironmentKind::TartVm
    }

    async fn prepare(&self, cancel: &CancellationToken) -> Result<(), Error> {
        let (image, window) = (self.image.as_str(), Window::of_image());
        // The clone gets one from a registry.
        while !image.contains('/') && !self.runtime.missing_images(&[image]).await?.is_empty() {
            if !window.goes_on(cancel).await? {
                return Err(self.unavailable(format!("there is no image '{image}': kinhin image prepare")));
            }
        }
        Ok(self.runtime.prepare_step(&self.id, image, cancel).await?)
    }

    async fn start(
        &self,
        mounts: &[StepMount],
        admit: &Admit<'_>,
        cancel: &CancellationToken,
    ) -> Result<StepGuest, Error> {
        let shares = mounts.iter().map(share).collect::<Result<Vec<_>, _>>()?;
        let started = self.runtime.start_step(&self.id, &shares, self.boot_time, cancel);
        let address = started.await?;
        let system = self.system(address, cancel).await?;
        admit(system)?;
        *self.address() = Some(address);
        Ok(StepGuest { address, system })
    }

    fn mount_commands(&self, system: StepSystem) -> &'static str {
        match system {
            StepSystem::MacOs => "",
            StepSystem::Linux => MOUNT_ON_LINUX,
        }
    }

    async fn exec(
        &self,
        script: &str,
        output: Option<&dyn StepOutput>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, Error> {
        let address = *self.address();
        let address = address.ok_or_else(|| self.unavailable("the step's VM does not run"))?;
        let Some(output) = output else {
            return self.shell(address, script, timeout, cancel).await;
        };
        let (_, command) = self.runtime.step_command(&self.id, address, script, timeout)?;
        Ok(ShellResult {
            exit_code: self.bytes.stream(&command, output, cancel).await?,
            ..ShellResult::default()
        })
    }

    async fn destroy(&self) -> Result<(), Error> {
        *self.address() = None;
        Ok(self.runtime.remove_step(&self.id).await?)
    }
}
