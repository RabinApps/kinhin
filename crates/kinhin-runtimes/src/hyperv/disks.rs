//! Makes the base disk of the VMs from an installer of Windows, which the user has: kinhin neither downloads nor hands out
//! Windows.
//!
//! Windows is unpacked onto a new disk and starts once in a VM, where it sets itself up and gets GitHub's runner. All of it
//! happens in a folder beside the new disk, so what fails or is cancelled leaves nothing, and the disk only appears when it
//! is finished.

use std::path::{Path, PathBuf};
use std::time::Duration;

use kinhin_domain::{InstanceId, InstanceSize, InstanceState, Runtime as _, RuntimeError, Secret, Timestamp};
use serde_json::json;
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use super::{CHANGE, HyperVMachines, POLL};
use crate::{Error, HyperVSettings};

const UNPACK: &str = include_str!("scripts/unpack.ps1");
const FINISH: &str = include_str!("scripts/finish.ps1");
const CLEAR: &str = include_str!("scripts/clear.ps1");
/// What Windows gets instead of answers at its first start.
const ANSWERS: &str = include_str!("scripts/answers.xml");
/// What only the base disk needs, not every VM.
const FIRST_START: &str = include_str!("scripts/first-start.ps1");
/// The session has to end before the VM does.
const SHUT_DOWN: &str = "shutdown.exe /s /t 5";

/// How long unpacking Windows may take.
const UNPACKING: Duration = Duration::from_hours(1);
/// How long the first start may take, and each script in it.
const STARTING: Duration = Duration::from_hours(1);
/// How long Windows may take to shut down.
const ENDING: Duration = Duration::from_mins(15);

/// A base disk to make.
#[derive(Clone, Debug)]
pub struct NewDisk {
    /// The `.iso` of an installer.
    pub installer: PathBuf,
    /// The name of an edition in it, such as `Windows 11 Pro`. An installer with a single one needs none.
    pub edition: Option<String>,
    /// How large the disk can become, in GB.
    pub disk_gb: u32,
    /// A script of the user that runs in Windows last, to install what jobs need.
    pub script: Option<String>,
}

impl HyperVMachines {
    /// Makes the disk that the settings call the base disk, as `disk` says. Its account is the one of the settings.
    ///
    /// # Errors
    /// When there is one already, a step fails, or it is cancelled. Then there is no new disk.
    pub async fn make_disk(
        &self,
        disk: &NewDisk,
        now: Timestamp,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let target = &self.settings.image;
        if self.host.files.metadata(target).is_ok() {
            return Err(Error::DiskExists(target.clone()).into());
        }
        let mut folder = target.clone().into_os_string();
        folder.push(".kinhin-building");
        let folder = PathBuf::from(folder);
        let builder = Self {
            settings: HyperVSettings {
                image: folder.join("windows.vhdx"),
                machines: folder.join("machines"),
                ..self.settings.clone()
            },
            naming: self.naming.clone(),
            host: self.host.clone(),
            services: self.services.clone(),
        };
        let id = self.naming.mint(now, 0);
        // Of one that was cut off.
        builder.clear().await?;
        let made = builder.build(&id, disk, target, cancel).await;
        let cleared = builder.clear().await;
        made.and(cleared)
    }

    async fn build(
        &self,
        id: &InstanceId,
        disk: &NewDisk,
        target: &Path,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.unpack(disk, cancel).await?;
        self.say(id, "Windows starts for the first time, which takes some minutes");
        let size = InstanceSize {
            cpus: self.settings.cpus,
            memory_gb: self.settings.memory_gb,
        };
        self.start(id, size, None, cancel).await?;
        self.await_ready(id, STARTING, cancel).await?;
        let agent = kinhin_bootstrap::windows_image::github_agent_script();
        self.step(id, "setting up Windows", FIRST_START, cancel).await?;
        self.step(id, "installing GitHub's runner", &agent, cancel).await?;
        if let Some(script) = &disk.script {
            self.step(id, "running your script", script, cancel).await?;
        }
        self.step(id, "shutting Windows down", SHUT_DOWN, cancel).await?;
        self.await_end(id, cancel).await?;
        let request = [
            ("name", json!(id.as_str())),
            ("target", json!(target.to_string_lossy())),
        ];
        let what = "hyper-v: finishing the disk";
        self.request(FINISH, request, UNPACKING, what, cancel).await.map(drop)
    }

    async fn unpack(&self, disk: &NewDisk, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        let installer = disk.installer.display();
        let text = format!("unpacking Windows from {installer}, which takes some minutes");
        self.services.log.info("image", &text);
        let request = [
            ("iso", json!(disk.installer.to_string_lossy())),
            ("edition", json!(disk.edition)),
            ("disk_gb", json!(disk.disk_gb)),
            ("user", json!(self.settings.guest.user)),
            ("password", json!(self.password()?.expose())),
            ("answers", json!(ANSWERS)),
        ];
        let what = "hyper-v: unpacking Windows";
        self.request(UNPACK, request, UNPACKING, what, cancel).await.map(drop)
    }

    /// Runs `script` in the VM. It has to succeed.
    async fn step(
        &self,
        id: &InstanceId,
        what: &str,
        script: &str,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.say(id, what);
        let script = Secret::new(script.to_owned());
        let result = self.exec_registration(id, None, script, STARTING, cancel).await?;
        if result.succeeded() {
            return Ok(());
        }
        let said = format!("{}\n{}", result.stdout, result.stderr);
        let said = self.services.redactor.tail(said.trim(), 1000);
        Err(Error::DiskStep {
            what: what.to_owned(),
            said,
        }
        .into())
    }

    async fn await_end(&self, id: &InstanceId, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        let started = Instant::now();
        while self.state(id).await? == InstanceState::Running {
            if started.elapsed() >= ENDING {
                return Err(Error::DiskStep {
                    what: "shutting Windows down".to_owned(),
                    said: "it still runs".to_owned(),
                }
                .into());
            }
            tokio::select! {
                () = cancel.cancelled() => return Err(RuntimeError::Cancelled),
                () = sleep(POLL) => {}
            }
        }
        Ok(())
    }

    /// Removes the folder that the disk is made in, with its VMs.
    async fn clear(&self) -> Result<(), RuntimeError> {
        let what = "hyper-v: removing what is left of making a disk";
        let cancel = CancellationToken::new();
        self.request(CLEAR, [], CHANGE, what, &cancel).await.map(drop)
    }

    fn say(&self, id: &InstanceId, text: &str) {
        self.services.log.info(id.as_str(), text);
    }
}
