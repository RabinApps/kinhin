//! Docker, the forges and the hardware as they are.

use std::collections::{BTreeMap, BTreeSet};
use std::env;
use std::ffi::{OsStr, OsString};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_config::{Account, Config, Docker, HyperV};
use kinhin_core::clock::Clock;
use kinhin_core::command::{CommandRunner, Reach, SystemRunner};
use kinhin_core::executable::TRUSTED_DIRECTORIES;
use kinhin_core::host::{self, HostResources};
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{
    BuildKind, HostFacts, HostOs, HostSandboxMode, InstanceNaming, Runtime, RuntimeError, RuntimeId, Secret,
    StepPairings, Timestamp, VmPhases,
};
use kinhin_features::alerts::{self, Delivery, HttpDelivery, ReadToken};
use kinhin_features::recipes::{ImageTool, RecipeRuntime};
use kinhin_fleet::{ConnectError, ForgeConnector, HttpConnector, TokenSource};
use kinhin_forges::SystemPacer;
use kinhin_images::{AppleImages, BakedImages, DockerImages, RunnerFeeds, TartImages, Workbench};
use kinhin_runtimes::{
    ContainerSandbox, ContainerTool, DockerRuntime, DockerSettings, GuestPassword, Host, HostAgent, HostAgentInstaller,
    HostAgentSource, HostRuntime, HostSettings, Launcher, NewDisk, SwapGate, system_interfaces,
};
use kinhin_schema::rpc::{DoctorReplyCheck, DoctorReplyInstall};
use tokio_util::sync::CancellationToken;

use super::{ContainerFindings, DockerFindings, Outside, Repositories, TartFindings, WantedContainers, repositories};
use crate::doctor::{InstallPlace, install};
use crate::installed::{ServicePlace, TaskPlace, service_program, stable_path, task_check};
use crate::tasks::usual_docker;
use crate::{BoundedCache, CommandLineTools, JobOutput, Programs, ToolInstaller};

/// How long a message to a webhook that did not arrive waits before it is sent again.
const ALERT_RETRY: Duration = Duration::from_secs(1);

/// The machine this process runs on: its Docker, and the forges over HTTP.
#[derive(Clone)]
pub struct ThisMachine {
    /// What the machine is.
    pub facts: HostFacts,
    /// The folder whose disk counts.
    pub support: PathBuf,
    /// The user's home folder.
    pub home: PathBuf,
    /// The value of `PATH`, where `docker` is.
    pub path: Option<OsString>,
    /// The `docker` command, when it is not to be looked for.
    pub docker: Option<PathBuf>,
    /// The variables of this process. A runner that stays outside its containers gets a few of them.
    pub environment: BTreeMap<String, String>,
    /// Where `strict` keeps a runner outside its guest.
    pub pairings: StepPairings,
    /// Runs that command.
    pub runner: Arc<dyn CommandRunner>,
    /// Starts the VMs of Tart, which live on when kinhin ends.
    pub launcher: Arc<dyn Launcher>,
    /// kinhin's own command, which looks after each runner on the machine itself.
    pub supervisor: PathBuf,
    /// Where short-lived files go.
    pub temporary_directory: PathBuf,
    /// The file system.
    pub os: Arc<dyn Os>,
    /// The date.
    pub clock: Arc<dyn Clock>,
    /// The log of the process.
    pub log: Log,
    /// Masks credentials.
    pub redactor: Arc<LogRedactor>,
    /// How instances are named.
    pub naming: InstanceNaming,
    /// Where the runner agent of host mode is downloaded from.
    pub agent_source: HostAgentSource,
    /// Where the newest versions of the runner agents for images are found.
    pub runner_feeds: RunnerFeeds,
    /// Keeps the VMs of this process from being cloned while their image is replaced.
    pub swaps: SwapGate,
}

impl ThisMachine {
    /// A folder on the disk of the support folder, which is not there yet when nobody has set anything up.
    fn disk(&self) -> &Path {
        let mut folders = self.support.ancestors();
        let found = folders.find(|folder| self.os.metadata(folder).is_ok());
        found.unwrap_or(&self.support)
    }

    pub(super) fn docker_runtime(&self, docker: &Docker) -> DockerRuntime {
        self.containers(settings(docker, self.docker.clone()), self.naming.clone())
    }

    fn containers(&self, settings: DockerSettings, naming: InstanceNaming) -> DockerRuntime {
        DockerRuntime::new(settings, naming, self.host(), self.services())
    }

    pub(super) fn host(&self) -> Host {
        Host {
            os: self.facts.os,
            home: self.home.clone(),
            path: self.path.clone(),
            temporary_directory: self.temporary_directory.clone(),
            files: Arc::clone(&self.os),
            interfaces: system_interfaces,
        }
    }

    /// Apple's Command Line Tools on a machine that `facts` describes. `None` when that is no Mac.
    pub async fn command_line_tools(&self, facts: &HostFacts) -> Option<CommandLineTools> {
        CommandLineTools::find(facts, &*self.runner).await
    }

    fn installer(&self, agents: &[HostAgent]) -> HostAgentInstaller {
        let (source, files) = (self.agent_source.clone(), Arc::clone(&self.os));
        HostAgentInstaller::new(&self.support, agents.to_vec(), source, files, self.log.clone())
    }

    fn forge_services(&self) -> kinhin_forges::Services {
        kinhin_forges::Services {
            redactor: Arc::clone(&self.redactor),
            clock: Arc::clone(&self.clock),
            pacer: Arc::new(SystemPacer),
            log: self.log.clone(),
        }
    }

    pub(super) fn workbench(&self, baked: BakedImages) -> Workbench {
        Workbench {
            files: Arc::clone(&self.os),
            home: self.home.clone(),
            clock: Arc::clone(&self.clock),
            feeds: self.runner_feeds.clone(),
            baked,
        }
    }

    pub(super) fn services(&self) -> kinhin_runtimes::Services {
        kinhin_runtimes::Services {
            runner: Arc::clone(&self.runner),
            redactor: Arc::clone(&self.redactor),
            log: self.log.clone(),
        }
    }
}

#[async_trait]
impl Outside for ThisMachine {
    fn resources(&self) -> HostResources {
        HostResources::measure(&*self.os, self.disk())
    }

    fn free_disk_gb(&self) -> u32 {
        host::free_disk_gb(&*self.os, self.disk())
    }

    fn runtime(&self, docker: &Docker, reserve_disk_gb: u32) -> Arc<dyn Runtime> {
        Arc::new(self.docker_with_outside(self.docker_runtime(docker), docker, reserve_disk_gb))
    }

    fn apple_runtime(&self, config: &Config) -> Option<Arc<dyn Runtime>> {
        self.containers_on(self.facts.os, Some(config))
    }

    async fn examine_container(&self, config: Option<&Config>, wanted: WantedContainers) -> Option<ContainerFindings> {
        self.container_findings(&self.facts, config, wanted).await
    }

    fn tart_runtime(&self, config: &Config) -> Option<Arc<dyn VmPhases>> {
        self.vms_on(self.facts.os, config)
    }

    fn hyperv_runtime(&self, config: Option<&Config>, password: Arc<GuestPassword>) -> Option<Arc<dyn Runtime>> {
        self.hyperv_on(self.facts.os, config, password)
    }

    async fn make_hyperv_disk(
        &self,
        section: &HyperV,
        password: Arc<GuestPassword>,
        disk: &NewDisk,
        now: Timestamp,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        self.hyperv_machines(section.clone(), password)
            .make_disk(disk, now, cancel)
            .await
    }

    fn pulled_images(&self, config: &Config) -> Option<Arc<dyn BoundedCache>> {
        self.pulled_on(self.facts.os, config)
    }

    fn toolchain_downloads(&self, config: &Config) -> Option<Arc<dyn BoundedCache>> {
        self.downloads_on(self.facts.os, config)
    }

    async fn examine_tart(&self, config: Option<&Config>) -> Option<TartFindings> {
        self.tart_findings(&self.facts, config).await
    }

    async fn outside_lacks(&self, runtimes: &BTreeSet<RuntimeId>, tart: Option<&Path>) -> BTreeSet<String> {
        self.outside_prerequisites(runtimes, tart).await
    }

    fn task_runtime(&self, docker: &Docker, accepts_shared_kernel: bool) -> Arc<dyn Runtime> {
        let settings = DockerSettings {
            accepts_shared_kernel,
            ..settings(docker, self.docker.clone())
        };
        Arc::new(self.containers(settings, InstanceNaming::tasks()))
    }

    fn task_commands(&self) -> Arc<dyn CommandRunner> {
        Arc::new(SystemRunner::new(Reach::Group))
    }

    fn task_supervisor(&self) -> PathBuf {
        self.supervisor.clone()
    }

    fn images(&self, docker: &Docker, baked: BakedImages) -> DockerImages {
        DockerImages::new(Arc::new(self.docker_runtime(docker)), self.workbench(baked))
    }

    fn tart_images(&self, config: Option<&Config>, baked: BakedImages) -> Option<TartImages> {
        self.vm_images(config, baked)
    }

    fn apple_images(&self, config: Option<&Config>, baked: BakedImages) -> Option<AppleImages> {
        self.container_images(config, baked)
    }

    fn image_tool(&self, runtime: RecipeRuntime, config: &Config) -> Result<ImageTool, RuntimeError> {
        if runtime == RecipeRuntime::Docker {
            let docker = config.docker.clone().unwrap_or_else(usual_docker);
            self.docker_runtime(&docker).tool().map(ImageTool::docker)
        } else {
            self.apple(Some(config)).tool().map(ImageTool::container)
        }
    }

    fn host_runtime(&self, sandbox: HostSandboxMode) -> Arc<dyn Runtime> {
        let updated = stable_path(&self.supervisor.to_string_lossy());
        let settings = HostSettings {
            updated_supervisor: Some(updated.into()),
            ..HostSettings::new(self.support.clone(), self.supervisor.clone(), sandbox)
        };
        let files = Arc::clone(&self.os);
        Arc::new(HostRuntime::new(settings, self.naming.clone(), files, self.services()))
    }

    fn container_tools(&self) -> Vec<ContainerTool> {
        self.container_tools_on(self.facts.os)
    }

    async fn examine_command_line_tools(&self) -> Option<CommandLineTools> {
        self.command_line_tools(&self.facts).await
    }

    async fn examine_daemon_task(&self) -> Option<DoctorReplyCheck> {
        if self.facts.os != HostOs::Windows {
            return None;
        }
        let place = TaskPlace {
            support: &self.support,
            system_root: self.environment.get("SystemRoot").map(String::as_str),
            os: &*self.os,
            runner: &*self.runner,
        };
        Some(task_check(place).await)
    }

    fn examine_install(&self) -> Option<DoctorReplyInstall> {
        let service = ServicePlace {
            home: &self.home,
            launch_agents: self.environment.get("KINHIN_LAUNCH_AGENTS_DIR").map(OsStr::new),
            xdg_config_home: self.environment.get("XDG_CONFIG_HOME").map(OsStr::new),
        };
        install(InstallPlace {
            os: &*self.os,
            build: BuildKind::CURRENT,
            program: &self.supervisor,
            path: self.path.as_deref(),
            service: service_program(&*self.os, self.facts.os, service),
        })
    }

    async fn examine_docker(&self, docker: Option<&Docker>) -> DockerFindings {
        self.docker_findings(docker).await
    }

    fn programs(&self) -> Programs {
        let app = PathBuf::from("/Applications/Docker.app");
        Programs {
            docker: self.tool("docker", self.docker.as_deref()),
            docker_app: Some(app).filter(|app| self.os.metadata(app).is_ok()),
            homebrew: self.tool("brew", None),
        }
    }

    fn tool_installer(&self) -> ToolInstaller {
        let machine = self.clone();
        ToolInstaller {
            host: self.facts,
            find: Arc::new(move |name| machine.tool(name, machine.docker.as_deref().filter(|_| name == "docker"))),
            runner: self.task_commands(),
            redactor: Arc::clone(&self.redactor),
            search_path: Some(search_path(self.path.as_deref())),
        }
    }

    fn watched(&self, output: &Arc<JobOutput>) -> Arc<dyn Outside> {
        let logged = Arc::clone(output);
        Arc::new(Self {
            runner: output.of_scripts(Arc::clone(&self.runner)),
            log: self.log.with_listener(Arc::new(move |message| logged.say(message))),
            ..self.clone()
        })
    }

    fn has_gvisor(&self) -> bool {
        self.tool(ContainerSandbox::GVisor.runtime_name(), None).is_some()
    }

    async fn has_host_agents(&self, agents: &[HostAgent]) -> Result<bool, String> {
        let installed = self.installer(agents).is_installed().await;
        installed.map_err(|error| error.to_string())
    }

    async fn install_host_agents(&self, agents: &[HostAgent]) -> Result<String, String> {
        let installed = self.installer(agents).install().await;
        installed
            .map(|installed| installed.to_string())
            .map_err(|error| error.to_string())
    }

    fn connector(&self, tokens: Arc<dyn TokenSource>) -> Result<Arc<dyn ForgeConnector>, ConnectError> {
        // The folder of `Paths::state`.
        let state = self.support.join("state");
        let connector = HttpConnector::new(self.forge_services(), tokens, Arc::clone(&self.os), state);
        connector.map(|connector| -> Arc<dyn ForgeConnector> { Arc::new(connector) })
    }

    async fn repositories(&self, account: &Account, token: Secret<String>) -> Result<Option<Vec<String>>, String> {
        let found = repositories::visible(self.forge_services(), account, token, None).await;
        found.map_err(|error| error.to_string())
    }

    fn reader(&self, account: &Account, token: Secret<String>) -> Result<Option<Arc<dyn Repositories>>, String> {
        repositories::reader(self.forge_services(), account, token)
    }

    fn alerts(&self, read_token: Arc<ReadToken>, item: &'static str) -> Result<Arc<dyn Delivery>, alerts::Error> {
        let delivery = HttpDelivery::new(read_token, item, ALERT_RETRY);
        delivery.map(|delivery| -> Arc<dyn Delivery> { Arc::new(delivery) })
    }
}

/// `path` with the folders of Homebrew in front, which launchd leaves out.
fn search_path(path: Option<&OsStr>) -> String {
    let trusted = TRUSTED_DIRECTORIES.iter().map(PathBuf::from);
    let folders = trusted.chain(path.into_iter().flat_map(env::split_paths));
    // One with a separator in its name cannot be searched at all.
    let joined = env::join_paths(folders).unwrap_or_default();
    joined.to_string_lossy().into_owned()
}

/// `docker:` for the runtime. The loader has checked the sizes; one that no machine has stays one.
fn settings(docker: &Docker, binary: Option<PathBuf>) -> DockerSettings {
    DockerSettings {
        cpus: size(docker.cpus),
        memory_gb: size(docker.memory_gb),
        sandbox: docker.runtime_sandbox.map(sandbox),
        binary,
        ..DockerSettings::new(&docker.image, docker.platform)
    }
}

pub(super) fn size(size: i64) -> u32 {
    u32::try_from(size).unwrap_or(u32::MAX)
}

pub(super) const fn sandbox(kernel: kinhin_config::ContainerSandbox) -> ContainerSandbox {
    match kernel {
        kinhin_config::ContainerSandbox::Gvisor => ContainerSandbox::GVisor,
    }
}
