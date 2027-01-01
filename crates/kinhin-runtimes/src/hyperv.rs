//! Hyper-V VMs on a Windows PC, for jobs that need a full Windows. Swift has none.
//!
//! Each instance is a VM of its own, whose disk only holds what differs from a base disk, so making one takes seconds and
//! copies nothing. Everything goes through Windows PowerShell: the Hyper-V module makes and removes the VMs, and
//! PowerShell Direct runs scripts in them over the bus between the PC and its VMs, without a network and without SSH.
//!
//! The folder of the machines is kinhin's alone. A VM is ours when its files are in there, not when its name looks like it.
//!
//! `disks` makes the base disks. Rules in the virtual switch can keep a strict VM off the PC and its networks
//! (`walls`), but `strict` stays refused until they have held against an attack on a real Windows 11 Pro PC.

mod disks;
mod walls;

use std::collections::{BTreeMap, BTreeSet};
use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use base64::Engine;
use base64::prelude::BASE64_STANDARD;
use kinhin_core::command::Command;
use kinhin_core::executable::find;
use kinhin_domain::{
    CacheAccess, HostOs, InstanceId, InstanceNaming, InstanceSize, InstanceState, IsolationMode, RegistrationGuest,
    RegistrationRequest, RepoRoute, Runtime, RuntimeError, RuntimeHealth, RuntimeId, Secret, ShellResult, Timestamp,
};
use serde::Deserialize;
use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use tokio::time::{Instant, sleep};
use tokio_util::sync::CancellationToken;

use crate::outside::outside_runner;
use crate::powershell::{OPTIONS, RUN_INPUT, RUN_REQUEST, encode};
use crate::tool::Tool;
use crate::{Error, Host, Services};

pub use disks::NewDisk;

/// Why `isolation: strict` starts no Hyper-V VM.
pub const HYPERV_NOT_STRICT: &str = "nobody has shown yet that kinhin's rules keep Hyper-V VMs off the network, so a job could reach this PC and its network";

/// What every script starts with.
const COMMON: &str = include_str!("hyperv/scripts/common.ps1");
const HEALTH: &str = include_str!("hyperv/scripts/health.ps1");
const LIST: &str = include_str!("hyperv/scripts/list.ps1");
const PROVISION: &str = include_str!("hyperv/scripts/provision.ps1");
/// The rules around a strict VM. Only what makes a VM needs them.
const WALLS: &str = include_str!("hyperv/scripts/walls.ps1");
const RUN: &str = include_str!("hyperv/scripts/run.ps1");
const REMOVE: &str = include_str!("hyperv/scripts/remove.ps1");

/// How long a script may take that only asks. The first use of the Hyper-V module takes some seconds.
const SHORT: Duration = Duration::from_mins(1);
/// How long one may take that changes a VM.
const CHANGE: Duration = Duration::from_mins(5);
/// The pause between two questions whether Windows is up in a VM.
const POLL: Duration = Duration::from_secs(2);

/// Reads the password of the account in the VMs, or says why it cannot. Each script asks anew, so that a VM that runs
/// needs no new one after a change. Whoever loads it registers it with the redactor.
pub type GuestPassword = dyn Fn() -> Result<Option<Secret<String>>, String> + Send + Sync;

/// The account in the VMs that scripts run as. It is part of the base disk.
#[derive(Clone)]
pub struct GuestAccount {
    /// Its name.
    pub user: String,
    /// Its password.
    pub password: Arc<GuestPassword>,
}

/// What the VMs are.
#[derive(Clone)]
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
    /// Starts a VM for `isolation: strict` too, behind rules that nobody has shown to hold. For the tests that attack
    /// them, and for nothing else.
    pub tries_strict: bool,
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
            tries_strict: false,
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
    /// Whether it was made for a strict route.
    strict: bool,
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

    fn password(&self) -> Result<Secret<String>, Error> {
        let password = (self.settings.guest.password)().map_err(Error::GuestPassword)?;
        password.ok_or(Error::NoGuestPassword)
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
        let password = self.password()?;
        let request = [
            ("name", json!(id.as_str())),
            ("user", json!(self.settings.guest.user)),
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

    /// Looks from inside a strict VM whether its rules hold. When this fails, nothing may run in it and the caller has to
    /// remove it.
    async fn check_walls(&self, id: &InstanceId, cancel: &CancellationToken) -> Result<(), RuntimeError> {
        if !self.settings.tries_strict {
            return Ok(());
        }
        let machines = self.list().await?.machines;
        if !machines
            .iter()
            .any(|machine| machine.name == id.as_str() && machine.strict)
        {
            return Ok(());
        }
        let result = self.run(id, &walls::probe(&self.host)?, SHORT, cancel).await?;
        walls::check(id, &result, |said| self.services.redactor.tail(said, 300))
    }

    /// Makes the VM `id` unless there is one, and starts it. `closed` are the networks that a strict one must not reach.
    async fn start(
        &self,
        id: &InstanceId,
        size: InstanceSize,
        closed: Option<BTreeSet<String>>,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let InstanceSize { cpus, memory_gb } = size;
        let image = self.settings.image.display();
        let text = format!("starting Hyper-V VM from {image} ({cpus} vCPU, {memory_gb} GB)");
        self.services.log.info(id.as_str(), &text);
        let request = [
            ("name", json!(id.as_str())),
            ("cpus", json!(cpus)),
            ("memory_gb", json!(memory_gb)),
            ("strict", json!(closed.is_some())),
            ("blocks", json!(closed.unwrap_or_default())),
        ];
        let script = format!("{WALLS}{PROVISION}");
        self.request(&script, request, CHANGE, "hyper-v: starting the VM", cancel)
            .await
            .map(drop)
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
            encode(format!("{COMMON}{script}")),
            encode(request.to_string())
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

#[async_trait]
impl Runtime for HyperVMachines {
    fn id(&self) -> RuntimeId {
        RuntimeId::HyperV
    }

    async fn health(&self) -> RuntimeHealth {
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

    async fn provision(
        &self,
        id: &InstanceId,
        route: &RepoRoute,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        let is_strict = route.isolation.mode == IsolationMode::Strict;
        if is_strict && !self.settings.tries_strict {
            return Err(Error::StrictRefused(HYPERV_NOT_STRICT.to_owned()).into());
        }
        if route.outside_runner {
            return Err(outside_runner(id, "a Hyper-V VM cannot have one"));
        }
        if route.cache_access() != CacheAccess::Off {
            return Err(Error::CacheUnsupported(id.clone()).into());
        }
        let closed = if is_strict {
            Some(walls::closed(&self.host)?)
        } else {
            None
        };
        let size = route.size_or(self.settings.cpus, self.settings.memory_gb);
        self.start(id, size, closed, cancel).await
    }

    async fn await_ready(
        &self,
        id: &InstanceId,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<Option<String>, RuntimeError> {
        let started = Instant::now();
        let mut last = None;
        while started.elapsed() < timeout {
            match self.run(id, "exit 0", SHORT, cancel).await {
                Ok(result) if result.succeeded() => return self.check_walls(id, cancel).await.map(|()| None),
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

    async fn exec_registration(
        &self,
        id: &InstanceId,
        _ip: Option<&str>,
        script: Secret<String>,
        timeout: Duration,
        cancel: &CancellationToken,
    ) -> Result<ShellResult, RuntimeError> {
        self.run(id, script.expose(), timeout, cancel).await
    }

    async fn existing_instance_ids(&self) -> Result<Vec<InstanceId>, RuntimeError> {
        let machines = self.list().await?.machines;
        let ours = machines
            .iter()
            .filter_map(|machine| self.naming.existing_instance_id(&machine.name).ok());
        Ok(ours.collect())
    }

    async fn state(&self, id: &InstanceId) -> Result<InstanceState, RuntimeError> {
        Ok(state_of(&self.list().await?.machines, id))
    }

    async fn states(&self, ids: &[InstanceId]) -> Result<BTreeMap<InstanceId, InstanceState>, RuntimeError> {
        let machines = self.list().await?.machines;
        Ok(ids.iter().map(|id| (id.clone(), state_of(&machines, id))).collect())
    }

    async fn teardown(&self, id: &InstanceId) -> Result<(), RuntimeError> {
        let request = [("name", json!(id.as_str()))];
        let what = "hyper-v: removing the VM";
        self.request(REMOVE, request, CHANGE, what, &CancellationToken::new())
            .await
            .map(drop)
    }

    async fn sweep_leftovers(&self, grace: Duration, _now: Timestamp) -> Result<(), RuntimeError> {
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

    async fn registration_script(&self, request: RegistrationRequest<'_>) -> Result<Secret<String>, RuntimeError> {
        let guest = RegistrationGuest::HyperVVm;
        Ok(kinhin_bootstrap::registration_script(&request, guest)?)
    }
}

fn state_of(machines: &[Machine], id: &InstanceId) -> InstanceState {
    match machines.iter().find(|machine| machine.name == id.as_str()) {
        None => InstanceState::Gone,
        Some(machine) if matches!(&*machine.state, "Running" | "Starting") => InstanceState::Running,
        Some(_) => InstanceState::Stopped,
    }
}
