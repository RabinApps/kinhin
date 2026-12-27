//! `kinhin __outside-runner <folder>`: the helper of an instance as a process of its own. `OutsideRunnerCommand` in
//! `OutsideRunnerHelper.swift`.

use std::ffi::OsString;
use std::io::{Read, Write};
use std::path::PathBuf;
use std::pin::pin;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::clock::Clock;
use kinhin_core::command::{Reach, SystemRunner};
use kinhin_core::log::{Log, LogOptions, RotatingLogFile};
use kinhin_core::os::SystemOs;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{HostOs, InstanceNaming, LinuxPlatform, Secret, StepEnvironmentKind, StepPairings};
use kinhin_runtimes::{
    AppleContainerRuntime, ApplePool, AppleSettings, ContainerSandbox, DockerRuntime, DockerSettings, Host,
    SystemLauncher, TartRuntime, TartServices, TartSettings, system_interfaces,
};
use rustix::process::{getegid, geteuid};
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::bytes::SystemBytes;
use super::cage::Keeping;
use super::helper::{Helper, Services, Times, read_spec};
use super::here::Programs;
use super::host::blocking;
use super::sockets::SystemNetwork;
use crate::Error;
use crate::apple::AppleSteps;
use crate::docker::DockerSteps;
use crate::layout::Layout;
use crate::prerequisite::Find;
use crate::spec::Spec;
use crate::step::StepEnvironment;
use crate::tart::TartSteps;

/// The most of the helper's log, and as much again in the one before it.
const HELPER_LOG: u64 = 1 << 20;
/// At most a name and a credential.
const INPUT: u64 = 16 * 1024;

/// Gives a helper what it needs of its system for the instance with that id.
pub type Keep = dyn FnOnce(&Programs, &str) -> Result<Keeping, Error> + Send;

/// What the helper gets from the process it is.
pub struct HelperProcess {
    /// The arguments after [`HELPER_ARGUMENT`](crate::systemd::HELPER_ARGUMENT).
    pub arguments: Vec<String>,
    /// Standard input.
    pub input: Box<dyn Read + Send>,
    /// Standard error.
    pub errors: Box<dyn Write + Send>,
    /// This program, a copy of which runs in the runner's sandbox.
    pub cli: PathBuf,
    /// Finds the programs of this machine.
    pub find: Arc<Find>,
    /// What the runner of an instance is held in with: [`Programs::keeping`].
    pub keeping: Box<Keep>,
    /// The system of this machine.
    pub os: HostOs,
    /// The name of this user.
    pub user: String,
    /// The value of `PATH`.
    pub path: Option<OsString>,
    /// The user's home folder.
    pub home: PathBuf,
    /// Where short-lived files go.
    pub temporary_directory: PathBuf,
    /// Where the links to the folders of the instances are. The process that started this one has to use the same.
    pub link_directory: Result<String, Error>,
    /// How instances are named.
    pub naming: InstanceNaming,
    /// What `strict` serves.
    pub pairings: StepPairings,
    /// Masks the credential.
    pub redactor: Arc<LogRedactor>,
    /// The time.
    pub clock: Arc<dyn Clock>,
}

impl HelperProcess {
    /// Runs the helper until its runner ends or `asked` is done, and returns the exit status. What it has to say goes to
    /// the instance's `helper.log`, or to standard error when there is no such folder.
    pub async fn run(self, asked: impl Future<Output = ()> + Send) -> u8 {
        let layout = self.layout();
        let file = layout.and_then(|layout| {
            let path = PathBuf::from(layout.helper_log());
            // Standard error is that file too, and nothing would keep it small: the runner can have a line logged with
            // every call that it makes.
            let file = RotatingLogFile::open(Arc::new(SystemOs), path, HELPER_LOG, 1);
            file.map(|file| (layout, file)).map_err(Error::from)
        });
        let options = LogOptions {
            naming: self.naming.clone(),
            echo: file.is_err(),
            ..LogOptions::default()
        };
        let Self { errors, redactor, .. } = self;
        let (log, mut writer) = Log::new(options, Arc::clone(&redactor), Arc::clone(&self.clock), errors);
        let place = file.map(|(layout, file)| {
            writer.log_to(file);
            layout
        });
        let writing = spawn_blocking(|| writer.run());
        let process = Process {
            input: self.input,
            programs: Programs {
                find: self.find,
                commands: Arc::new(SystemRunner::new(Reach::Process)),
                kinhin: self.cli,
                user: self.user,
                os: Arc::new(SystemOs),
                log: log.clone(),
            },
            keeping: self.keeping,
            machine: Host {
                os: self.os,
                home: self.home,
                path: self.path,
                temporary_directory: self.temporary_directory,
                files: Arc::new(SystemOs),
                interfaces: system_interfaces,
            },
            naming: self.naming,
            pairings: self.pairings,
            redactor,
            clock: self.clock,
        };
        let ended = match place {
            Ok(layout) => process.serve(layout, asked).await,
            Err(error) => Err(error),
        };
        if let Err(error) = &ended {
            log.error("outside-runner", &error.to_string());
        }
        log.close();
        // Nothing is left to say when that breaks down.
        drop(writing.await);
        u8::from(ended.is_err())
    }

    fn layout(&self) -> Result<Layout, Error> {
        let [folder] = self.arguments.as_slice() else {
            return Err(Error::refused("a start by hand"));
        };
        let links = self
            .link_directory
            .as_ref()
            .map_err(|error| Error::Step(error.to_string()))?;
        let root = std::fs::canonicalize(folder)?;
        let name = root.file_name().and_then(|name| name.to_str()).unwrap_or_default();
        let id = self.naming.existing_instance_id(name);
        let id = id.map_err(|error| Error::refused(format!("a folder that is no instance's: {error}")))?;
        Layout::new(id, &root.to_string_lossy(), links)
    }
}

/// The rest of [`HelperProcess`], once it has a log.
struct Process {
    input: Box<dyn Read + Send>,
    programs: Programs,
    keeping: Box<Keep>,
    machine: Host,
    naming: InstanceNaming,
    pairings: StepPairings,
    redactor: Arc<LogRedactor>,
    clock: Arc<dyn Clock>,
}

impl Process {
    async fn serve(self, layout: Layout, asked: impl Future<Output = ()> + Send) -> Result<(), Error> {
        let input = self.input;
        let input = blocking(move || {
            let mut text = String::new();
            let read = input.take(INPUT).read_to_string(&mut text);
            read.map(|_| Secret::new(text)).map_err(Error::from)
        });
        let input = input.await?;
        let spec = read_spec(&layout)?;
        let common = kinhin_runtimes::Services {
            runner: Arc::clone(&self.programs.commands),
            redactor: Arc::clone(&self.redactor),
            log: self.programs.log.clone(),
        };
        let environment = steps(&layout, &spec, self.naming, self.machine, common)?;
        let keeping = (self.keeping)(&self.programs, &spec.id)?;
        let Programs { kinhin, os, log, .. } = self.programs;
        let services = Services {
            cli: kinhin,
            keeping,
            network: Arc::new(SystemNetwork),
            os,
            clock: self.clock,
            log,
            redactor: self.redactor,
            pairings: self.pairings,
            environment,
            times: Times::default(),
        };
        let helper = Helper::new(layout, spec, &input, services)?;
        let stop = CancellationToken::new();
        let mut running = pin!(helper.run(&stop));
        tokio::select! {
            ended = &mut running => ended,
            () = asked => {
                stop.cancel();
                running.await
            }
        }
    }
}

/// What the steps of `spec` run in on `machine`. Anything that this version cannot make as it was asked for is an error:
/// another kernel or another kind of guest would be a weaker one.
fn steps(
    layout: &Layout,
    spec: &Spec,
    naming: InstanceNaming,
    machine: Host,
    common: kinhin_runtimes::Services,
) -> Result<Arc<dyn StepEnvironment>, Error> {
    let (id, bytes) = (layout.instance().clone(), Box::new(SystemBytes));
    let boot_time = Duration::from_secs(spec.boot_timeout.into());
    match (spec.environment(), machine.os) {
        (StepEnvironmentKind::Docker, HostOs::Linux) => {
            let runtime = DockerRuntime::new(docker_settings(spec)?, naming, machine, common.clone());
            let user = (geteuid().as_raw(), getegid().as_raw());
            Ok(Arc::new(DockerSteps::new(id, runtime, common, bytes, boot_time, user)))
        }
        (StepEnvironmentKind::TartVm, HostOs::MacOs) => {
            let services = TartServices {
                common,
                launcher: Arc::new(SystemLauncher),
            };
            let runtime = TartRuntime::new(tart_settings(layout, spec, boot_time), naming, machine, services);
            Ok(Arc::new(TartSteps::new(
                id,
                runtime,
                spec.image.clone(),
                bytes,
                boot_time,
            )))
        }
        (StepEnvironmentKind::AppleContainer, HostOs::MacOs) => {
            let runtime = AppleContainerRuntime::new(apple_settings(spec)?, naming, machine, common);
            Ok(Arc::new(AppleSteps::new(id, runtime, bytes, boot_time)))
        }
        (_, HostOs::MacOs) => Err(unknown(spec, "such a guest on a Mac")),
        _ => Err(unknown(spec, "such a guest on a Linux host")),
    }
}

fn unknown(spec: &Spec, what: &str) -> Error {
    Error::unavailable(&spec.id, format!("this version of kinhin does not know {what}"))
}

fn tart_settings(layout: &Layout, spec: &Spec, boot_timeout: Duration) -> TartSettings {
    TartSettings {
        binary: spec.tart_path.as_ref().map(PathBuf::from),
        softnet: true,
        cpus: spec.cpu,
        memory_gb: spec.memory_mb / 1024,
        disk_gb: spec.disk_gb,
        boot_timeout,
        tart_home: spec.tart_home.as_ref().map(PathBuf::from),
        // Not that of the daemon, which reads it while this one writes.
        ..TartSettings::new(format!("{}/tart", layout.root()).into())
    }
}

/// The platform of the containers.
fn platform(spec: &Spec) -> Result<LinuxPlatform, Error> {
    let platform = spec.platform.as_deref().and_then(LinuxPlatform::from_raw);
    platform.ok_or_else(|| unknown(spec, "the platform of its steps"))
}

fn apple_settings(spec: &Spec) -> Result<AppleSettings, Error> {
    let pool = ApplePool {
        cpus: spec.cpu,
        memory_gb: spec.memory_mb / 1024,
        ..ApplePool::new(&spec.image, platform(spec)?)
    };
    Ok(AppleSettings {
        binary: spec.container_path.as_ref().map(PathBuf::from),
        ..AppleSettings::new(pool)
    })
}

fn docker_settings(spec: &Spec) -> Result<DockerSettings, Error> {
    let sandbox = match spec.container_runtime.as_deref() {
        None => None,
        Some(name) if name == ContainerSandbox::GVisor.runtime_name() => Some(ContainerSandbox::GVisor),
        Some(_) => return Err(unknown(spec, "the kernel that its steps ask for")),
    };
    Ok(DockerSettings {
        cpus: spec.cpu,
        memory_gb: spec.memory_mb / 1024,
        sandbox,
        binary: spec.container_path.as_ref().map(PathBuf::from),
        ..DockerSettings::new(&spec.image, platform(spec)?)
    })
}
