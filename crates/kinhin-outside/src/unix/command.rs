//! `kinhin __outside-runner <folder>`: the helper of an instance as a process of its own. `OutsideRunnerCommand` in
//! `OutsideRunnerHelper.swift`.

use std::ffi::OsString;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::pin::pin;
use std::sync::Arc;
use std::time::Duration;

use kinhin_core::clock::Clock;
use kinhin_core::command::{Reach, SystemRunner};
use kinhin_core::log::{Log, LogOptions, RotatingLogFile};
use kinhin_core::os::SystemOs;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{HostOs, InstanceNaming, LinuxPlatform, Secret, StepEnvironmentKind, StepPairings};
use kinhin_runtimes::{ContainerSandbox, DockerRuntime, DockerSettings, Host, system_interfaces};
use rustix::process::{getegid, geteuid};
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::bytes::SystemBytes;
use super::helper::{Helper, Services, Times, read_spec};
use super::host::blocking;
use super::sockets::SystemNetwork;
use crate::Error;
use crate::docker::DockerSteps;
use crate::layout::Layout;
use crate::linux::volume::{Mounts, VolumeTools};
use crate::prerequisite::Find;
use crate::spec::Spec;

/// The most of the helper's log, and as much again in the one before it.
const HELPER_LOG: u64 = 1 << 20;
/// At most a name and a credential.
const INPUT: u64 = 16 * 1024;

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
    /// What is mounted.
    pub mounts: Arc<dyn Mounts>,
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
            cli: self.cli,
            find: self.find,
            mounts: self.mounts,
            machine: Host {
                os: HostOs::Linux,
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
            log: log.clone(),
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
    cli: PathBuf,
    find: Arc<Find>,
    mounts: Arc<dyn Mounts>,
    machine: Host,
    naming: InstanceNaming,
    pairings: StepPairings,
    redactor: Arc<LogRedactor>,
    clock: Arc<dyn Clock>,
    log: Log,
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
        let runner = Arc::new(SystemRunner::new(Reach::Process));
        let docker = kinhin_runtimes::Services {
            runner: runner.clone(),
            redactor: Arc::clone(&self.redactor),
            log: self.log.clone(),
        };
        let runtime = DockerRuntime::new(docker_settings(&spec)?, self.naming, self.machine, docker.clone());
        let steps = DockerSteps::new(
            layout.instance().clone(),
            runtime,
            docker,
            Box::new(SystemBytes),
            Duration::from_secs(spec.boot_timeout.into()),
            (geteuid().as_raw(), getegid().as_raw()),
        );
        let program = |name: &str| find_real(&*self.find, name).ok_or_else(|| lacks(&spec.id, name));
        let services = Services {
            cli: self.cli,
            bubblewrap: program("bwrap")?.to_string_lossy().into_owned(),
            socat: program("socat")?.to_string_lossy().into_owned(),
            volume: VolumeTools::of_machine(&*self.find),
            commands: runner,
            mounts: self.mounts,
            network: Arc::new(SystemNetwork),
            os: Arc::new(SystemOs),
            clock: self.clock,
            log: self.log,
            redactor: self.redactor,
            pairings: self.pairings,
            environment: Arc::new(steps),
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

/// The program `name` with every link followed: bubblewrap is told what a file is, not what leads to it.
fn find_real(find: &Find, name: &str) -> Option<PathBuf> {
    find(name).and_then(|path| std::fs::canonicalize(path).ok())
}

fn lacks(id: &str, name: &str) -> Error {
    Error::unavailable(id, format!("{name} is not installed on this host"))
}

/// What the containers of the steps are. Anything that this version cannot make as it was asked for is an error: another
/// kernel or another kind of guest would be a weaker one.
fn docker_settings(spec: &Spec) -> Result<DockerSettings, Error> {
    let refused = |what: &str| Error::unavailable(&spec.id, format!("this version of kinhin does not know {what}"));
    if spec.environment() != StepEnvironmentKind::Docker {
        return Err(refused("such a guest on a Linux host"));
    }
    let platform = spec.platform.as_deref().unwrap_or_default();
    let sandbox = match spec.container_runtime.as_deref() {
        None => None,
        Some(name) if name == ContainerSandbox::GVisor.runtime_name() => Some(ContainerSandbox::GVisor),
        Some(_) => return Err(refused("the kernel that its steps ask for")),
    };
    let platform = LinuxPlatform::from_raw(platform).ok_or_else(|| refused("the platform of its steps"))?;
    Ok(DockerSettings {
        cpus: spec.cpu,
        memory_gb: spec.memory_mb / 1024,
        sandbox,
        binary: spec.container_path.as_deref().map(|path| Path::new(path).to_owned()),
        ..DockerSettings::new(&spec.image, platform)
    })
}
