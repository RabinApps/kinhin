//! What a benchmark reaches outside itself. Everything a run does to this machine goes through here, so that a test can say
//! what comes back and how long it takes.

use std::ffi::OsString;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_config::{Config, LINUX_IMAGE};
use kinhin_core::clock::Clock;
use kinhin_core::command::{Command, CommandError};
use kinhin_core::host::HostResources;
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{
    HostFacts, HostOs, HostSandboxMode, InstanceNaming, LinuxPlatform, Runtime, RuntimeId, ShellResult, VmPhases,
};
use tokio_util::sync::CancellationToken;

use super::host::HostPlace;
use super::place::Place;
use super::{BenchError, Reports};
use crate::video::VideoRunner;

/// The runtimes of a machine, with the sizes and the images that the config gives them.
pub trait Guests: Send + Sync {
    /// Runs Docker containers, of the architecture `platform` instead of the one in the config if there is one.
    fn docker(&self, platform: Option<LinuxPlatform>) -> Arc<dyn Runtime>;

    /// Runs Apple's containers. `None` on another system than a Mac's.
    fn apple(&self) -> Option<Arc<dyn Runtime>>;

    /// Runs the VMs of Tart. `None` on another system than a Mac's.
    fn tart(&self) -> Option<Arc<dyn VmPhases>>;

    /// What the machine has now.
    fn resources(&self) -> HostResources;
}

/// What the fleet on this machine does.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct FleetLoad {
    /// How many instances it has.
    pub active: usize,
    /// How many of them have a job.
    pub busy: usize,
    /// Whether it runs.
    pub running: bool,
    /// Whether it starts no new instances.
    pub paused: bool,
}

/// The fleet that shares the machine with the benchmark. A benchmark never starts or stops it.
#[async_trait]
pub trait SharedFleet: Send + Sync {
    /// What it does now, or why nobody can tell.
    async fn load(&self) -> Result<FleetLoad, String>;

    /// Pauses it, or ends the pause.
    async fn set_paused(&self, paused: bool) -> Result<(), String>;
}

/// Runs benchmarks. It knows no forge and no token, so neither can get into a guest or a report.
#[derive(Clone)]
pub struct Bench {
    /// What the runtimes are measured with.
    pub config: Config,
    /// The runtimes.
    pub guests: Arc<dyn Guests>,
    /// The fleet, when one is there.
    pub fleet: Option<Arc<dyn SharedFleet>>,
    /// What to do on the machine itself where the config asks for isolation.
    pub host_sandbox: HostSandboxMode,
    /// Builds videos. Its commands and its search also serve what the runtimes have no call for. What a command starts has
    /// to end with it.
    pub video: VideoRunner,
    /// The image that videos are built in.
    pub video_image: String,
    /// The history.
    pub reports: Reports,
    /// Where the history is, and the files of a run while it goes on.
    pub folder: PathBuf,
    /// The file that is locked while one runs, by whichever process.
    pub lock: PathBuf,
    /// The machine.
    pub os: Arc<dyn Os>,
    /// What the machine is.
    pub facts: HostFacts,
    /// What its processor is called. It is asked off the async threads.
    pub chip: fn() -> String,
    /// The user's home folder.
    pub home: PathBuf,
    /// The value of `PATH`, for scripts on the machine itself.
    pub path: Option<OsString>,
    /// The time.
    pub clock: Arc<dyn Clock>,
    /// kinhin's log.
    pub log: Log,
    /// Masks credentials.
    pub redactor: Arc<LogRedactor>,
    /// How instances are named.
    pub naming: InstanceNaming,
    /// The version of kinhin.
    pub version: String,
}

impl Bench {
    /// What the instances of benchmarks begin with. The fleet takes only names for its own that it could have made, and
    /// these are none.
    pub(super) fn prefix(&self) -> String {
        format!("{}bench-", self.naming.prefix())
    }

    /// The platform that containers run on without emulation.
    pub(super) const fn native(&self) -> LinuxPlatform {
        LinuxPlatform::native(self.facts.arch)
    }

    /// Where a guest of `runtime` comes from, or why there cannot be one here.
    pub(super) fn place(&self, runtime: RuntimeId, scratch: &Path) -> Result<Place, String> {
        let of_a_mac = |what: &str| format!("{what} only run on a Mac");
        match runtime {
            RuntimeId::Docker => {
                let docker = self.config.docker.as_ref();
                if docker.is_some_and(|docker| docker.platform.is_windows()) {
                    return Err("benchmarks run in Linux containers, and docker.platform is windows/amd64".to_owned());
                }
                Ok(Place::Container(self.guests.docker(None)))
            }
            RuntimeId::AppleContainer => {
                let runtime = self.guests.apple().ok_or_else(|| of_a_mac("Apple containers"));
                runtime.map(Place::Container)
            }
            RuntimeId::Tart => {
                let runtime = self.guests.tart().ok_or_else(|| of_a_mac("Tart VMs"));
                runtime.map(Place::Vm)
            }
            RuntimeId::HyperV => Err("kinhin has no benchmarks for Hyper-V VMs yet".to_owned()),
            RuntimeId::Host => HostPlace::new(self, scratch).map(Place::Host),
        }
    }

    /// The image that instances of `runtime` start from. `BenchmarkEnvironment.image(for:)`
    pub(super) fn image(&self, runtime: RuntimeId) -> &str {
        let docker = self.config.docker.as_ref().map(|docker| &docker.image);
        let container = self.config.container.as_ref();
        let container = container.map(|container| &container.default_pool().image);
        match runtime {
            RuntimeId::Tart => &self.config.image.name,
            RuntimeId::AppleContainer => container.map_or(LINUX_IMAGE, String::as_str),
            RuntimeId::Docker => docker.map_or(LINUX_IMAGE, String::as_str),
            RuntimeId::HyperV => self.config.hyperv.as_ref().map_or("", |hyperv| &hyperv.image),
            RuntimeId::Host => "host",
        }
    }

    /// What a client calls this machine.
    pub(super) const fn noun(&self) -> &'static str {
        match self.facts.os {
            HostOs::MacOs => "Mac",
            HostOs::Linux | HostOs::Windows => "machine",
        }
    }

    /// Asks a command of a runtime something. `None` when it is not there, does not start or says no.
    pub(super) async fn ask(
        &self,
        program: &str,
        words: &[&str],
        cancel: &CancellationToken,
    ) -> Result<Option<ShellResult>, BenchError> {
        let Some(program) = (self.video.find)(program) else {
            return Ok(None);
        };
        let command = Command::new(program, words.iter().copied());
        match self.video.commands.run(&command, cancel).await {
            Err(CommandError::Cancelled) => Err(BenchError::Cancelled),
            result => Ok(result.ok().filter(ShellResult::succeeded)),
        }
    }
}
