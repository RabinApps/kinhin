//! Hyper-V VMs on a Windows PC, for jobs that need a full Windows. Swift has none.
//!
//! Each instance is a VM of its own, whose disk only holds what differs from a base disk, so making one takes seconds and
//! copies nothing. Everything goes through Windows PowerShell: the Hyper-V module makes and removes the VMs, and
//! PowerShell Direct runs scripts in them over the bus between the PC and its VMs, without a network and without SSH.
//!
//! The folder of the machines is kinhin's alone. A VM is ours when its files are in there, not when its name looks like it.
//!
//! Not here yet: a [`RuntimeId`](kinhin_domain::RuntimeId), so no fleet uses these VMs. The methods are those of
//! [`Runtime`](kinhin_domain::Runtime), which this becomes then. Base disks are made by hand so far, and `strict` is
//! refused, because nothing keeps a VM off the network of the PC.

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::time::Duration;

use base64::Engine;
use base64::prelude::BASE64_STANDARD;
use kinhin_core::command::Command;
use kinhin_core::executable::find;
use kinhin_domain::{
    CacheAccess, HostOs, InstanceId, InstanceNaming, InstanceState, IsolationMode, RepoRoute, RuntimeError,
    RuntimeHealth, Secret, ShellResult,
};
use serde::Deserialize;
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use crate::apple::outside_runner;
use crate::powershell::{OPTIONS, RUN_INPUT, RUN_REQUEST, encode};
use crate::tool::Tool;
use crate::{Error, Host, Services};

/// Why `isolation: strict` starts no Hyper-V VM.
pub const HYPERV_NOT_STRICT: &str =
    "kinhin cannot keep Hyper-V VMs off the network yet, so a job could reach this PC and its network";

/// What every script starts with.
const COMMON: &str = include_str!("hyperv/scripts/common.ps1");
const HEALTH: &str = include_str!("hyperv/scripts/health.ps1");
const LIST: &str = include_str!("hyperv/scripts/list.ps1");
const PROVISION: &str = include_str!("hyperv/scripts/provision.ps1");
const RUN: &str = include_str!("hyperv/scripts/run.ps1");
const REMOVE: &str = include_str!("hyperv/scripts/remove.ps1");

/// How long a script may take that only asks. The first use of the Hyper-V module takes some seconds.
const SHORT: Duration = Duration::from_mins(1);
/// How long one may take that changes a VM.
const CHANGE: Duration = Duration::from_mins(5);
/// The pause between two questions whether Windows is up in a VM.
const POLL: Duration = Duration::from_secs(2);

/// The account in the VMs that scripts run as. It is part of the base disk.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct GuestAccount {
    /// Its name.
    pub user: String,
    /// Its password. Whoever loads it registers it with the redactor.
    pub password: Secret<String>,
}

/// What the VMs are.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct HyperVSettings {
    /// The base disk, a `.vhdx` with an installed Windows. It must not change while a VM is made from it.
    pub image: PathBuf,
    /// The folder with a folder for each VM. Nothing else may be in it.
    pub machines: PathBuf,
    /// The CPUs of each VM.
    pub cpus: u32,
    /// The memory of each VM, in GB. All of it is taken while the VM runs.
    pub memory_gb: u32,
    /// The virtual switch that connects the VMs.
    pub switch: String,
    /// Who scripts run as.
    pub guest: GuestAccount,
    /// Windows PowerShell, when it is not to be looked for.
    pub powershell: Option<PathBuf>,
}

impl HyperVSettings {
    /// The defaults: 4 CPUs, 8 GB, and the switch that Windows 10 and 11 make. Windows Server has none.
    #[must_use]
    pub fn new(image: PathBuf, machines: PathBuf, guest: GuestAccount) -> Self {
        Self {
            image,
            machines,
            cpus: 4,
            memory_gb: 8,
            switch: "Default Switch".to_owned(),
            guest,
            powershell: None,
        }
    }
}

/// The Hyper-V VMs of a fleet.
pub struct HyperVMachines {
    settings: HyperVSettings,
    naming: InstanceNaming,
    host: Host,
    services: Services,
}

/// What the PC lacks.
#[derive(Deserialize)]
#[serde(rename_all = "lowercase")]
enum Problem {
    None,
    Module,
    Service,
    Rights,
    Switch,
    Image,
}

#[derive(Deserialize)]
struct Listing {
    machines: Vec<Machine>,
    folders: Vec<Folder>,
}

#[derive(Deserialize)]
struct Machine {
    name: String,
    /// `VMState` of Hyper-V.
    state: String,
}

#[derive(Deserialize)]
struct Folder {
    name: String,
    /// In seconds. Below zero after the clock was put back.
    age: i64,
}

#[derive(Deserialize)]
struct Ended {
    exit_code: i32,
    stdout: String,
    stderr: String,
}

impl HyperVMachines {
    /// The machines that `naming` tells from other VMs.
    #[must_use]
    pub const fn new(settings: HyperVSettings, naming: InstanceNaming, host: Host, services: Services) -> Self {
        Self {
            settings,
            naming,
            host,
            services,
        }
    }

    /// Whether VMs can be made, and what to do when they cannot.
    pub async fn health(&self) -> RuntimeHealth {
        let (settings, cancel) = (&self.settings, CancellationToken::new());
        let asked = self.ask(HEALTH, [], SHORT, "hyper-v: checking this PC", &cancel);
        RuntimeHealth::Broken(match asked.await {
            Ok(Problem::None) => return RuntimeHealth::Ready,
            Ok(Problem::Module) => {
                return RuntimeHealth::Missing {
                    tool: "Hyper-V".to_owned(),
                    fix: "turn on Hyper-V, with its management tools, in \"Turn Windows features on or off\" and restart \
                          (Windows Home does not have it)"
                        .to_owned(),
                };
            }
            Ok(Problem::Service) => {
                "the Hyper-V service (vmms) does not run: restart the PC, and check that virtualization is on in its \
                 firmware"
                    .to_owned()
            }
            Ok(Problem::Rights) => {
                "this user may not manage Hyper-V: add it to the group Hyper-V Administrators, then \
                                    sign out and in again"
                    .to_owned()
            }
            Ok(Problem::Switch) => format!("Hyper-V has no virtual switch named '{}'", settings.switch),
            Ok(Problem::Image) => format!("the base disk {} is not there", settings.image.display()),
            Err(error) => error.to_string(),
        })
    }

    /// Makes and starts the VM of `id`. One that exists and is stopped gets its settings again and starts (recovery).
    ///
    /// # Errors
    /// When the route asks for what these VMs cannot do, or Hyper-V does not make or start the VM. Then
    /// [`teardown`](Self::teardown) removes what there is of it.
    pub async fn provision(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        if route.isolation.mode == IsolationMode::Strict {
            return Err(Error::StrictRefused(HYPERV_NOT_STRICT.to_owned()).into());
        }
        if route.outside_runner {
            return Err(outside_runner(id, "a Hyper-V VM cannot have one"));
        }
        if route.cache_access() != CacheAccess::Off {
            return Err(Error::CacheUnsupported(id.clone()).into());
        }
        let HyperVSettings {
            image, cpus, memory_gb, ..
        } = &self.settings;
        let image = image.display();
        let text = format!("starting Hyper-V VM from {image} ({cpus} vCPU, {memory_gb} GB)");
        self.services.log.info(id.as_str(), &text);
        let request = [
            ("name", json!(id.as_str())),
            ("cpus", json!(cpus)),
            ("memory_gb", json!(memory_gb)),
        ];
        self.request(PROVISION, request, CHANGE, "hyper-v: starting the VM", cancel)
            .await
            .map(drop)
    }

    /// Waits until Windows is up in the VM and runs scripts. There is no address to dial.
    ///
    /// # Errors
    /// When that takes longer than `timeout`, or the VM ends.
    pub async fn await_ready(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError> {
        let started = Instant::now();
        let mut last = None;
        while started.elapsed() < timeout {
            match self.run(id, "exit 0", SHORT, cancel).await {
                Ok(result) if result.succeeded() => return Ok(None),
                Ok(result) => last = Some(format!("exit status {}: {}", result.exit_code, result.stderr)),
                Err(RuntimeError::Cancelled) => return Err(RuntimeError::Cancelled),
                Err(error) => last = Some(error.to_string()),
            }
            if self.state(id).await? != InstanceState::Running {
                return Err(Error::EndedAtStart(id.clone()).into());
            }
            tokio::select! {
                () = cancel.cancelled() => return Err(RuntimeError::Cancelled),
                () = sleep(POLL) => {}
            }
        }
        // A wrong password looks like a Windows that is not up yet, so this is the only hint of it.
        if let Some(last) = last {
            let text = format!("the VM did not run a script in time; the last try: {last}");
            self.services.log.warn(id.as_str(), &text);
        }
        Err(Error::NotReady(id.clone()).into())
    }

    /// Runs the PowerShell `script` in the VM. One that exits with another status than 0 is a result, not an error.
    ///
    /// # Errors
    /// When the script did not run.
    pub async fn exec_registration(
        &self,
        id: &InstanceId,
        script: Secret<String>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        self.run(id, script.expose(), timeout, cancel).await
    }

    /// The VMs of this fleet, whatever their state.
    ///
    /// # Errors
    /// When Hyper-V cannot be asked.
    pub async fn existing_instance_ids(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        let machines = self.list().await?.machines;
        let ours = machines
            .iter()
            .filter_map(|machine| self.naming.existing_instance_id(&machine.name).ok());
        Ok(ours.collect())
    }

    /// Whether the VM is running, stopped or gone.
    ///
    /// # Errors
    /// When Hyper-V cannot be asked.
    pub async fn state(&self, id: &InstanceId) -> Result<InstanceState, RuntimeError> {
        Ok(state_of(&self.list().await?.machines, id))
    }

    /// The states of several VMs, from one listing.
    ///
    /// # Errors
    /// When Hyper-V cannot be asked.
    pub async fn states(&self, ids: &[InstanceId]) -> Result<BTreeMap<InstanceId, InstanceState>, RuntimeError> {
        let machines = self.list().await?.machines;
        Ok(ids.iter().map(|id| (id.clone(), state_of(&machines, id))).collect())
    }

    /// Turns the VM off and removes it with its disk. One that is already gone is success.
    ///
    /// # Errors
    /// When something of it is left.
    pub async fn teardown(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        let request = [("name", json!(id.as_str()))];
        let what = "hyper-v: removing the VM";
        self.request(REMOVE, request, CHANGE, what, &CancellationToken::new())
            .await
            .map(drop)
    }

    /// Removes the disks of VMs that are gone or were never finished, once they are older than `grace`.
    ///
    /// # Errors
    /// When Hyper-V cannot be asked, or a disk cannot be removed.
    pub async fn sweep_leftovers(&self, grace: Duration) -> Result<(), RuntimeError> {
        let Listing { machines, folders } = self.list().await?;
        for Folder { name, age } in folders {
            let is_old = u64::try_from(age).is_ok_and(|age| Duration::from_secs(age) > grace);
            let is_used = machines.iter().any(|machine| machine.name.eq_ignore_ascii_case(&name));
            if !is_old || is_used {
                continue;
            }
            if let Ok(id) = self.naming.existing_instance_id(&name) {
                self.services
                    .log
                    .info(id.as_str(), "removing the disk of a VM that is gone");
                self.teardown(&id).await?;
            }
        }
        Ok(())
    }

    async fn list(&self) -> Result<Listing, RuntimeError> {
        self.ask(LIST, [], SHORT, "hyper-v: listing VMs", &CancellationToken::new())
            .await
    }

    async fn run(
        &self,
        id: &InstanceId,
        script: &str,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let GuestAccount { user, password } = &self.settings.guest;
        let request = [
            ("name", json!(id.as_str())),
            ("user", json!(user)),
            ("password", json!(password.expose())),
            ("script", json!(encode(script))),
            ("start", json!(RUN_INPUT)),
        ];
        let what = "hyper-v: running a script in the VM";
        let ended: Ended = self.ask(RUN, request, timeout, what, cancel).await?;
        Ok(ShellResult {
            exit_code: ended.exit_code,
            stdout: ended.stdout,
            stderr: ended.stderr,
        })
    }

    /// The answer of `script`.
    async fn ask<T: DeserializeOwned, const N: usize>(
        &self,
        script: &str,
        request: [(&str, Value); N],
        timeout: Duration,
        what: &'static str,
        cancel: &CancellationToken,
    ) -> Result<T, RuntimeError> {
        let result = self.request(script, request, timeout, what, cancel).await?;
        // What it holds stays out of the error: a script in a VM can print a secret.
        let json = BASE64_STANDARD.decode(result.stdout.trim()).ok();
        let answer = json.and_then(|json| serde_json::from_slice(&json).ok());
        Ok(answer.ok_or(Error::UnreadableAnswer { what })?)
    }

    /// Runs `script` on this PC with `request`, to which it adds what every script needs. It has to succeed.
    async fn request<const N: usize>(
        &self,
        script: &str,
        request: [(&str, Value); N],
        timeout: Duration,
        what: &'static str,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        let tool = self.tool()?;
        let HyperVSettings {
            image,
            machines,
            switch,
            ..
        } = &self.settings;
        let common = [
            ("image", json!(image.to_string_lossy())),
            ("machines", json!(machines.to_string_lossy())),
            ("switch", json!(switch)),
        ];
        let request = common.into_iter().chain(request);
        let request: Value = request.map(|(key, value)| (key.to_owned(), value)).collect();
        let input = format!(
            "{}\n{}\n",
            encode(&format!("{COMMON}{script}")),
            encode(&request.to_string())
        );
        let command = Command {
            // Over standard input: every user of the PC can read the arguments, and this can hold a credential.
            input: Some(Secret::new(input.into_bytes())),
            ..tool.command(OPTIONS.into_iter().chain([RUN_REQUEST]), timeout)
        };
        let result = tool.run(&command, cancel).await?;
        tool.require(result, what)
    }

    fn tool(&self) -> Result<Tool, RuntimeError> {
        if self.host.os != HostOs::Windows {
            return Err(Error::HyperVNeedsWindows.into());
        }
        let missing = Error::NotInstalled {
            title: "Windows PowerShell",
            binary: "powershell",
        };
        let configured = self.settings.powershell.as_deref();
        let program = find(
            &*self.host.files,
            "powershell",
            configured,
            self.host.path.as_deref(),
            &[],
        );
        Ok(Tool::new(program.ok_or(missing)?, self.services.clone()))
    }
}

fn state_of(machines: &[Machine], id: &InstanceId) -> InstanceState {
    match machines.iter().find(|machine| machine.name == id.as_str()) {
        None => InstanceState::Gone,
        Some(machine) if matches!(&*machine.state, "Running" | "Starting") => InstanceState::Running,
        Some(_) => InstanceState::Stopped,
    }
}
