//! A daemon with a fake Docker and a fake Gitea, in a folder of its own.

use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::future::pending;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, OnceLock};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use async_trait::async_trait;
use kinhin_config::{Account, Config, Docker, HyperV, Webhook};
use kinhin_core::clock::{Clock, SystemClock};
use kinhin_core::command::CommandRunner;
use kinhin_core::credentials::{self, Environment};
use kinhin_core::host::{self, HostResources};
use kinhin_core::log::{Log, LogOptions, LogWriter};
use kinhin_core::os::Os;
use kinhin_core::paths::{Paths, Platform, Surroundings};
use kinhin_core::redact::LogRedactor;
use kinhin_daemon::{
    BoundedCache, Client, CommandLineTools, Connect, ContainerFindings, Daemon, DockerFindings, Doorway, Error,
    FindProgram, HealingTimings, ImageFound, Incoming, JobOutput, LibraryAddress, Listen, Outside, Programs,
    Repositories, RepositoryFile, Stream, TartFindings, Terminal, ThisMachine, ToolInstaller, WantedContainers,
    Workshop, instance_ledger,
};
use kinhin_domain::{
    BuildKind, Forge, ForgeId, HostArch, HostFacts, HostOs, HostSandboxMode, InstanceNaming, OsVersion, Runtime,
    RuntimeError, RuntimeHealth, RuntimeId, Secret, StepPairings, Timestamp, VmPhases,
};
use kinhin_features::alerts::{self, Delivery, Event, ReadToken};
use kinhin_features::recipes::{ImageTool, RecipeRuntime};
use kinhin_fleet::{AccountSettings, ConnectError, ForgeConnector, Settings, Timings, TokenSource};
use kinhin_images::{AppleImages, BakedImages, DockerImages, TartImages};
use kinhin_runtimes::{ContainerTool, GuestPassword, HostAgent, NewDisk};
use kinhin_schema::rpc::{DoctorReplyCheck, DoctorReplyInstall, FleetStatus, RpcMethod, RpcResponse};
use kinhin_testkit::command::FakeRunner;
use kinhin_testkit::control::FakeError;
use kinhin_testkit::forge::{FakeForge, FakeQueue};
use kinhin_testkit::os::FaultyOs;
use kinhin_testkit::runtime::FakeRuntime;
use serde::de::DeserializeOwned;
use tempfile::TempDir;
use tokio::io::duplex;
use tokio::sync::{mpsc, oneshot};
use tokio::task::JoinHandle;
use tokio::time::{sleep, timeout};
use tokio_util::sync::CancellationToken;

use crate::machine::this_machine;

/// A config this engine can serve on every system.
pub const CONFIG: &str = "accounts: [{name: gitea, forge: gitea, scope: acme/api, instance: 'https://git.example.com'}]
docker: {image: runner, max_slots: 20}
runtimes: {default: docker, tart: {enabled: false}}
isolation: shared
image_updates: {mode: off}
";
/// A reason to [`refuse`](World::refuse) that makes the forge panic instead.
pub const PANIC: &str = "panic";
/// Nothing here takes longer. It only ends a test that hangs.
const LIMIT: Duration = Duration::from_mins(1);

/// Docker, the forges and the hardware.
pub struct TestOutside {
    pub runtime: Arc<FakeRuntime>,
    pub host: Arc<FakeRuntime>,
    pub forge: Arc<FakeForge>,
    /// What the next attempts to connect fail with, if they do.
    pub refusals: Arc<Mutex<VecDeque<Option<&'static str>>>>,
    pub has_no_connector: AtomicBool,
    pub connector_panics: AtomicBool,
    /// What the doctor finds.
    pub docker: Mutex<DockerFindings>,
    /// What it finds of Apple's `container`, on a Mac.
    pub container: Mutex<Option<ContainerFindings>>,
    /// What it finds of Tart, on a Mac.
    pub tart: Mutex<Option<TartFindings>>,
    /// What Tart pulled, with the bounds for it.
    pub pulled: Mutex<Option<Arc<dyn BoundedCache>>>,
    /// The downloads of toolchains.
    pub downloads: Mutex<Option<Arc<dyn BoundedCache>>>,
    pub panics: AtomicBool,
    /// Whether the runner agent of host mode is there, or why nobody knows.
    pub agent: Mutex<Result<bool, String>>,
    /// Why it cannot be installed.
    pub agent_problem: Mutex<Option<&'static str>>,
    /// What the webhooks were told, with the token that was there.
    pub told: Arc<Mutex<Vec<String>>>,
    pub has_no_webhooks: AtomicBool,
    pub programs: Mutex<Programs>,
    /// What each token sees on its forge, or why it sees nothing.
    pub repositories: Mutex<Result<Option<Vec<String>>, String>>,
    /// The files of repositories, for each account, or why they cannot be read.
    pub files: Mutex<BTreeMap<String, Result<FakeRepositories, String>>>,
    /// How this copy of kinhin was installed, if it knows.
    pub install: Mutex<Option<DoctorReplyInstall>>,
    /// Has the images of Docker, for a test that is about them.
    pub images: Mutex<Option<ThisMachine>>,
    /// Has those that a test is not about, for the doctor.
    pub spare: OnceLock<ThisMachine>,
    /// The password of the Windows in the VMs, as the last runtime for them could read it.
    pub guest_password: Mutex<Option<Secret<String>>>,
    /// The VMs of Hyper-V, on Windows.
    pub hyperv: Mutex<Option<Arc<FakeRuntime>>>,
    /// The VMs of Tart, on a Mac.
    pub vms: Mutex<Option<Arc<FakeRuntime>>>,
    /// The tools that have containers.
    pub container_tools: Mutex<Vec<ContainerTool>>,
    /// Runs the containers of tasks.
    pub task_runtime: Arc<FakeRuntime>,
    /// The image and the size of each, and whether it may share its kernel.
    pub task_containers: Mutex<Vec<(String, i64, bool)>>,
    /// Runs their commands, and those that install something.
    pub task_commands: Arc<FakeRunner>,
    /// The machine for whoever installs something, and what is found on it. The commands are those of `task_commands`.
    pub tools: Mutex<(HostFacts, FindProgram)>,
    /// The accounts and tokens that were asked about.
    pub asked: Mutex<Vec<(Account, String)>>,
    pub redactor: Arc<LogRedactor>,
}

/// A Mac that runs everything.
pub fn mac() -> HostFacts {
    HostFacts {
        os: HostOs::MacOs,
        arch: HostArch::Arm64,
        memory_gb: 16,
        os_version: OsVersion {
            major: 27,
            minor: 0,
            patch: 0,
        },
    }
}

/// The repositories that an account sees.
#[derive(Clone, Default)]
pub struct FakeRepositories {
    /// What it lists, if it does.
    pub names: Option<Vec<String>>,
    /// The files of each, by path. A repository that is not here cannot be read, and one without files has too many.
    pub files: BTreeMap<String, BTreeMap<String, String>>,
    /// Whether it never answers.
    pub hangs: bool,
}

#[async_trait]
impl Repositories for FakeRepositories {
    async fn names(&self) -> Result<Vec<String>, String> {
        if self.hangs {
            pending::<()>().await;
        }
        self.names.clone().ok_or_else(|| "403 for a list".to_owned())
    }

    async fn paths(&self, repository: &str, git_ref: Option<&str>) -> Result<Option<Vec<String>>, String> {
        if self.hangs {
            pending::<()>().await;
        }
        let unknown = || format!("no {repository} at {git_ref:?}, says a-stored-token");
        let files = self.files.get(repository).ok_or_else(unknown)?;
        Ok((!files.is_empty()).then(|| files.keys().cloned().collect()))
    }

    async fn file(
        &self,
        repository: &str,
        _git_ref: Option<&str>,
        path: &str,
        limit: usize,
    ) -> Result<RepositoryFile, String> {
        let unknown = || format!("no {repository}, says a-stored-token");
        let files = self.files.get(repository).ok_or_else(unknown)?;
        let Some(text) = files.get(path) else {
            return Ok(RepositoryFile::Missing);
        };
        if text == "broken" {
            return Err("500 for a file".to_owned());
        }
        Ok(if text.len() > limit {
            RepositoryFile::TooLarge
        } else {
            RepositoryFile::Contents(text.clone().into_bytes())
        })
    }
}

struct TestDelivery {
    told: Arc<Mutex<Vec<String>>>,
    read_token: Arc<ReadToken>,
}

#[async_trait]
impl Delivery for TestDelivery {
    async fn deliver(&self, webhook: &Webhook, event: &Event) -> Result<(), alerts::Error> {
        let token = webhook.headers_keychain.as_ref().map(|name| (self.read_token)(name));
        let token = token.map(|found| found.map(|token| token.map(|token| token.expose().clone())));
        let line = format!("{} {} {:?} {token:?}", webhook.name, event.source, event.state);
        self.told.lock().unwrap().push(line);
        Ok(())
    }
}

#[async_trait]
impl Outside for TestOutside {
    fn resources(&self) -> HostResources {
        assert!(!self.panics.load(Ordering::SeqCst), "the probe panics");
        HostResources {
            logical_cores: 64,
            memory_gb: 128,
            free_disk_gb: 1_000,
            arch: HostArch::X86_64,
        }
    }

    fn free_disk_gb(&self) -> u32 {
        1_000
    }

    fn runtime(&self, _docker: &Docker, _reserve_disk_gb: u32) -> Arc<dyn Runtime> {
        self.runtime.clone()
    }

    fn apple_runtime(&self, _config: &Config) -> Option<Arc<dyn Runtime>> {
        None
    }

    fn image_tool(&self, runtime: RecipeRuntime, config: &Config) -> Result<ImageTool, RuntimeError> {
        let images = self.images.lock().unwrap();
        let machine = images.as_ref().ok_or(RuntimeError::Cancelled)?;
        machine.image_tool(runtime, config)
    }

    async fn examine_container(
        &self,
        _config: Option<&Config>,
        _wanted: WantedContainers,
    ) -> Option<ContainerFindings> {
        self.container.lock().unwrap().clone()
    }

    fn tart_runtime(&self, _config: &Config) -> Option<Arc<dyn VmPhases>> {
        let vms = self.vms.lock().unwrap().clone();
        vms.map(|vms| -> Arc<dyn VmPhases> { vms })
    }

    fn hyperv_runtime(&self, _config: Option<&Config>, password: Arc<GuestPassword>) -> Option<Arc<dyn Runtime>> {
        // A store that cannot be opened is for other tests.
        *self.guest_password.lock().unwrap() = password().ok().flatten();
        let machines = self.hyperv.lock().unwrap().clone();
        machines.map(|machines| -> Arc<dyn Runtime> { machines })
    }

    async fn make_hyperv_disk(
        &self,
        section: &HyperV,
        password: Arc<GuestPassword>,
        _disk: &NewDisk,
        _now: Timestamp,
        _cancel: &CancellationToken,
    ) -> Result<(), RuntimeError> {
        *self.guest_password.lock().unwrap() = password().unwrap();
        if section.image.is_empty() {
            Err(RuntimeError::Cancelled)
        } else {
            Ok(())
        }
    }

    fn pulled_images(&self, _config: &Config) -> Option<Arc<dyn BoundedCache>> {
        self.pulled.lock().unwrap().clone()
    }

    fn toolchain_downloads(&self, _config: &Config) -> Option<Arc<dyn BoundedCache>> {
        self.downloads.lock().unwrap().clone()
    }

    async fn examine_tart(&self, _config: Option<&Config>) -> Option<TartFindings> {
        self.tart.lock().unwrap().clone()
    }

    async fn outside_lacks(&self, runtimes: &BTreeSet<RuntimeId>, _tart: Option<&Path>) -> BTreeSet<String> {
        let lacks = |_| "socat is not installed".to_owned();
        runtimes.iter().map(lacks).collect()
    }

    fn task_runtime(&self, docker: &Docker, accepts_shared_kernel: bool) -> Arc<dyn Runtime> {
        let asked = (docker.image.clone(), docker.cpus, accepts_shared_kernel);
        self.task_containers.lock().unwrap().push(asked);
        self.task_runtime.clone()
    }

    fn task_commands(&self) -> Arc<dyn CommandRunner> {
        self.task_commands.clone()
    }

    fn task_supervisor(&self) -> PathBuf {
        PathBuf::from("kinhin")
    }

    fn images(&self, docker: &Docker, baked: BakedImages) -> DockerImages {
        let images = self.images.lock().unwrap();
        images.as_ref().or(self.spare.get()).unwrap().images(docker, baked)
    }

    fn tart_images(&self, config: Option<&Config>, baked: BakedImages) -> Option<TartImages> {
        let images = self.images.lock().unwrap();
        images.as_ref().and_then(|machine| machine.tart_images(config, baked))
    }

    fn apple_images(&self, config: Option<&Config>, baked: BakedImages) -> Option<AppleImages> {
        let images = self.images.lock().unwrap();
        images.as_ref().and_then(|machine| machine.apple_images(config, baked))
    }

    fn host_runtime(&self, _sandbox: HostSandboxMode) -> Arc<dyn Runtime> {
        self.host.clone()
    }

    fn container_tools(&self) -> Vec<ContainerTool> {
        assert!(!self.panics.load(Ordering::SeqCst), "the probe panics");
        self.container_tools.lock().unwrap().clone()
    }

    async fn examine_command_line_tools(&self) -> Option<CommandLineTools> {
        None
    }

    async fn examine_daemon_task(&self) -> Option<DoctorReplyCheck> {
        None
    }

    fn examine_install(&self) -> Option<DoctorReplyInstall> {
        self.install.lock().unwrap().clone()
    }

    async fn examine_docker(&self, docker: Option<&Docker>) -> DockerFindings {
        let mut findings = self.docker.lock().unwrap().clone();
        findings.health = findings.health.filter(|_| docker.is_some());
        findings
    }

    fn programs(&self) -> Programs {
        self.programs.lock().unwrap().clone()
    }

    async fn repositories(&self, account: &Account, token: Secret<String>) -> Result<Option<Vec<String>>, String> {
        let asked = (account.clone(), token.expose().clone());
        self.asked.lock().unwrap().push(asked);
        self.repositories.lock().unwrap().clone()
    }

    fn reader(&self, account: &Account, _token: Secret<String>) -> Result<Option<Arc<dyn Repositories>>, String> {
        let files = self
            .files
            .lock()
            .unwrap()
            .get(account.name.as_str())
            .cloned()
            .transpose()?;
        Ok(files.map(|files| -> Arc<dyn Repositories> { Arc::new(files) }))
    }

    fn tool_installer(&self) -> ToolInstaller {
        assert!(!self.panics.load(Ordering::SeqCst), "the probe panics");
        let (host, find) = self.tools.lock().unwrap().clone();
        ToolInstaller {
            host,
            find,
            runner: self.task_commands.clone(),
            redactor: self.redactor.clone(),
            search_path: Some("/opt".to_owned()),
        }
    }

    fn watched(&self, output: &Arc<JobOutput>) -> Arc<dyn Outside> {
        self.images.lock().unwrap().as_ref().unwrap().watched(output)
    }

    fn has_gvisor(&self) -> bool {
        true
    }

    async fn has_host_agents(&self, _agents: &[HostAgent]) -> Result<bool, String> {
        self.agent.lock().unwrap().clone()
    }

    async fn install_host_agents(&self, agents: &[HostAgent]) -> Result<String, String> {
        if let Some(problem) = self.agent_problem.lock().unwrap().take() {
            return Err(problem.to_owned());
        }
        *self.agent.lock().unwrap() = Ok(true);
        let names: Vec<_> = agents.iter().map(|agent| format!("{} 9.9.9", agent.name())).collect();
        Ok(names.join(" and "))
    }

    fn connector(&self, tokens: Arc<dyn TokenSource>) -> Result<Arc<dyn ForgeConnector>, ConnectError> {
        assert!(!self.connector_panics.load(Ordering::SeqCst), "the connector panics");
        if self.has_no_connector.load(Ordering::SeqCst) {
            return Err(ConnectError::Forge(FakeError::new("no certificates").into()));
        }
        Ok(Arc::new(TestConnector {
            tokens,
            forge: self.forge.clone(),
            refusals: self.refusals.clone(),
        }))
    }

    fn alerts(&self, read_token: Arc<ReadToken>, _item: &'static str) -> Result<Arc<dyn Delivery>, alerts::Error> {
        if self.has_no_webhooks.load(Ordering::SeqCst) {
            return Err(alerts::Error::NotHttps);
        }
        let told = self.told.clone();
        Ok(Arc::new(TestDelivery { told, read_token }))
    }
}

struct TestConnector {
    tokens: Arc<dyn TokenSource>,
    forge: Arc<FakeForge>,
    refusals: Arc<Mutex<VecDeque<Option<&'static str>>>>,
}

#[async_trait]
impl ForgeConnector for TestConnector {
    async fn connect(
        &self,
        account: &AccountSettings,
        _settings: &Settings,
        token: Option<Secret<String>>,
    ) -> Result<Arc<dyn Forge>, ConnectError> {
        let name = &account.account.name;
        let refusal = self.refusals.lock().unwrap().pop_front();
        assert_ne!(refusal, Some(Some(PANIC)));
        if let Some(Some(why)) = refusal {
            return Err(problem_of(account.account.forge, why));
        }
        let stored =
            self.tokens
                .token(account.account.forge, name)
                .map_err(|source| ConnectError::UnreadableToken {
                    account: name.clone(),
                    source,
                })?;
        token.or(stored).ok_or_else(|| ConnectError::NoToken(name.clone()))?;
        Ok(self.forge.clone())
    }
}

/// What the forge says when `why` is a status, and that it does not work because of `why` otherwise.
fn problem_of(forge: ForgeId, why: &'static str) -> ConnectError {
    let what = "/user".to_owned();
    match why {
        "401" => kinhin_forges::Error::Unauthorized { forge }.into(),
        "404" => kinhin_forges::Error::NotFound { forge, what }.into(),
        why => ConnectError::Forge(FakeError::auth(why).into()),
    }
}

/// The daemon's address in memory. Nobody is there until it is opened.
#[derive(Default)]
pub struct MemoryDoorway {
    listening: Mutex<Option<mpsc::Sender<Incoming>>>,
    pub is_blocked: AtomicBool,
}

struct MemoryListener {
    incoming: mpsc::Receiver<Incoming>,
}

#[async_trait]
impl Listen for MemoryListener {
    async fn accept(&mut self) -> io::Result<Incoming> {
        Ok(self.incoming.recv().await.unwrap())
    }

    fn close(self: Box<Self>) -> io::Result<()> {
        Ok(())
    }
}

/// The client's side of it.
struct Address(Arc<MemoryDoorway>);

#[async_trait]
impl Connect for Address {
    async fn connect(&self) -> Result<Box<dyn Stream>, Error> {
        let nobody = || Error::ConnectionFailed {
            path: PathBuf::from("memory"),
            source: None,
        };
        let listening = self.0.listening.lock().unwrap().clone().ok_or_else(nobody)?;
        let (ours, theirs) = duplex(64 * 1024);
        let sent = listening.send(Incoming::Peer(Box::new(theirs))).await;
        sent.map_err(|_| nobody())?;
        Ok(Box::new(ours))
    }
}

pub struct Door(pub Arc<MemoryDoorway>);

#[async_trait]
impl Doorway for Door {
    fn client(&self) -> Client {
        Client::over(Arc::new(Address(self.0.clone())))
    }

    async fn open(&self) -> Result<Box<dyn Listen>, Error> {
        if self.0.is_blocked.load(Ordering::SeqCst) {
            return Err(Error::SocketPathTooLong);
        }
        let (sender, incoming) = mpsc::channel(8);
        *self.0.listening.lock().unwrap() = Some(sender);
        Ok(Box::new(MemoryListener { incoming }))
    }
}

/// A clock no date can be made of.
pub struct FarFuture;

impl Clock for FarFuture {
    fn wall(&self) -> SystemTime {
        UNIX_EPOCH + Duration::from_secs(300_000_000_001)
    }

    fn awake(&self) -> Duration {
        Duration::ZERO
    }

    fn elapsed(&self) -> Duration {
        Duration::ZERO
    }
}

pub struct World {
    pub folder: TempDir,
    pub os: Arc<FaultyOs>,
    pub outside: Arc<TestOutside>,
    pub door: Arc<MemoryDoorway>,
    pub redactor: Arc<LogRedactor>,
    pub clock: Arc<dyn Clock>,
    pub environment: Vec<(&'static str, String)>,
    pub boot_id: Option<String>,
    /// Where the image library is.
    pub library: LibraryAddress,
    /// What was saved while the environment is the store. A daemon that starts again finds it.
    pub session: credentials::SessionTokens,
    /// Where `strict` keeps a runner outside its guest.
    pub pairings: StepPairings,
    /// Whose store of tokens it uses.
    pub platform: Platform,
    /// The machine that the config is for.
    pub machine: Mutex<HostFacts>,
    /// The first pause after a forge that did not answer.
    pub retry: Duration,
}

impl World {
    /// A folder with [`CONFIG`], and a token for its account.
    pub fn new() -> Self {
        let world = Self::empty();
        world.configure(CONFIG);
        world
    }

    /// A folder without a config.
    pub fn empty() -> Self {
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let world = Self {
            folder: tempfile::tempdir().unwrap(),
            os: Arc::new(FaultyOs::new()),
            outside: Arc::new(TestOutside {
                runtime: Arc::new(FakeRuntime::new(RuntimeId::Docker)),
                host: Arc::new(FakeRuntime::new(RuntimeId::Host)),
                forge: Arc::new(FakeForge::gitea()),
                refusals: Arc::default(),
                has_no_connector: AtomicBool::new(false),
                connector_panics: AtomicBool::new(false),
                docker: Mutex::new(DockerFindings {
                    is_installed: true,
                    health: Some(RuntimeHealth::Ready),
                    image: Some(ImageFound::Yes(String::new())),
                    versions: None,
                    has_sandbox: None,
                }),
                container: Mutex::default(),
                tart: Mutex::default(),
                pulled: Mutex::default(),
                downloads: Mutex::default(),
                guest_password: Mutex::default(),
                hyperv: Mutex::default(),
                vms: Mutex::default(),
                container_tools: Mutex::default(),
                install: Mutex::default(),
                panics: AtomicBool::new(false),
                agent: Mutex::new(Ok(false)),
                agent_problem: Mutex::default(),
                told: Arc::default(),
                has_no_webhooks: AtomicBool::new(false),
                programs: Mutex::default(),
                repositories: Mutex::new(Ok(Some(vec!["acme/api".to_owned()]))),
                files: Mutex::default(),
                images: Mutex::default(),
                spare: OnceLock::new(),
                asked: Mutex::default(),
                tools: Mutex::new((mac(), Arc::new(|_| None))),
                redactor: redactor.clone(),
                task_runtime: Arc::new(FakeRuntime::new(RuntimeId::Docker)),
                task_containers: Mutex::default(),
                task_commands: Arc::new(FakeRunner::new()),
            }),
            door: Arc::default(),
            redactor,
            clock: Arc::new(SystemClock::new()),
            environment: vec![
                ("KINHIN_TOKEN_STORE", "env".to_owned()),
                ("KINHIN_TOKEN_GITEA", "a-stored-token".to_owned()),
            ],
            boot_id: Some("this boot".to_owned()),
            library: LibraryAddress::default(),
            session: credentials::SessionTokens::default(),
            pairings: StepPairings::served(BuildKind::Release, |_| None),
            platform: Platform::CURRENT,
            machine: Mutex::new(host::facts()),
            retry: Timings::default().retry,
        };
        let machine = this_machine(&world, &world.workshop().0, Arc::new(FakeRunner::new()));
        assert!(world.outside.spare.set(machine).is_ok());
        world
    }

    pub fn paths(&self) -> Paths {
        let surroundings = Surroundings {
            home: self.folder.path().join("home"),
            support_directory: Some(self.folder.path().join("support").into()),
            ..Surroundings::default()
        };
        Paths::new(Platform::CURRENT, &surroundings)
    }

    /// A file in the support folder.
    pub fn file(&self, name: &str) -> PathBuf {
        self.paths().support().join(name)
    }

    pub fn write(&self, name: &str, text: impl AsRef<[u8]>) {
        std::fs::create_dir_all(self.paths().support()).unwrap();
        std::fs::write(self.file(name), text).unwrap();
    }

    pub fn configure(&self, text: &str) {
        self.write("config.yaml", text);
    }

    pub fn wait_for_jobs(&self, depth: usize) {
        self.outside.forge.set_queue(FakeQueue {
            depth,
            ..FakeQueue::default()
        });
    }

    pub fn refuse(&self, why: &'static str) {
        self.outside.refusals.lock().unwrap().push_back(Some(why));
    }

    /// The next attempt to connect works. The one after it is what comes next.
    pub fn accept_once(&self) {
        self.outside.refusals.lock().unwrap().push_back(None);
    }

    pub fn workshop(&self) -> (Workshop, LogWriter) {
        let options = LogOptions {
            echo: false,
            ..LogOptions::default()
        };
        let clock = self.clock.clone();
        let (log, writer) = Log::new(options, self.redactor.clone(), clock.clone(), Box::new(io::sink()));
        let os: Arc<dyn Os> = self.os.clone();
        let workshop = Workshop {
            ledger: Arc::new(instance_ledger(&self.paths(), &os, &log)),
            paths: self.paths(),
            home: self.folder.path().join("home"),
            os: self.os.clone(),
            host: *self.machine.lock().unwrap(),
            clock,
            log: log.clone(),
            redactor: self.redactor.clone(),
            naming: InstanceNaming::default(),
            pairings: self.pairings.clone(),
            credentials: credentials::Settings {
                session: self.session.clone(),
                os: self.os.clone(),
                log,
                redactor: self.redactor.clone(),
                platform: self.platform,
                support: self.paths().support().to_owned(),
                environment: self.environment.iter().cloned().collect::<Environment>(),
            },
            library: self.library.clone(),
            outside: self.outside.clone(),
            boot_id: self.boot_id.clone(),
            timings: Timings {
                spawn: Duration::ZERO,
                retry: self.retry,
                healing: HealingTimings {
                    interval: Duration::from_millis(20),
                    cooldown: Duration::from_millis(50),
                    age_percent: 0,
                    advisor_recheck: Duration::from_millis(20),
                    probe: Duration::from_millis(20),
                },
                ..Timings::default()
            },
            alert_interval: Duration::from_millis(5),
        };
        (workshop, writer)
    }

    /// Runs a daemon.
    pub fn launch(&self) -> Running {
        let (workshop, writer) = self.workshop();
        let log = workshop.log.clone();
        let door = Door(self.door.clone());
        let client = door.client();
        let daemon = Daemon {
            workshop,
            writer,
            doorway: Arc::new(door),
            version: "1.2.3".to_owned(),
        };
        let (end, ended) = oneshot::channel::<()>();
        let task = tokio::spawn(daemon.run(async { drop(ended.await) }));
        Running { client, log, end, task }
    }

    /// Runs a daemon and waits until it answers.
    pub async fn start(&self) -> Running {
        let running = self.launch();
        until("the daemon answers", async || running.client.is_alive().await).await;
        running
    }

    pub fn terminal(&self) -> Terminal {
        let (workshop, writer) = self.workshop();
        Terminal {
            workshop,
            writer,
            daemon: Door(self.door.clone()).client(),
            version: "1.2.3".to_owned(),
        }
    }

    /// What the log file has.
    pub fn log_file(&self) -> String {
        std::fs::read_to_string(self.paths().logs().join("kinhin.log")).unwrap()
    }
}

/// A daemon that runs.
pub struct Running {
    pub client: Client,
    pub log: Log,
    end: oneshot::Sender<()>,
    task: JoinHandle<Result<(), Error>>,
}

impl Running {
    /// Asks it to end, and waits until it has.
    pub async fn end(self) -> Result<(), Error> {
        self.end.send(()).ok();
        timeout(LIMIT, self.task).await.unwrap().unwrap()
    }

    /// Only asks it to end.
    pub fn ask_to_end(self) -> JoinHandle<Result<(), Error>> {
        self.end.send(()).ok();
        self.task
    }

    /// Waits until it has ended by itself.
    pub async fn ended(self) -> Result<(), Error> {
        timeout(LIMIT, self.task).await.unwrap().unwrap()
    }

    pub async fn status(&self) -> FleetStatus {
        self.client.status(false).await.unwrap()
    }

    pub async fn until_status(&self, what: &str, is_so: impl Fn(&FleetStatus) -> bool) -> FleetStatus {
        until(what, async || is_so(&self.status().await)).await;
        self.status().await
    }

    pub fn logged(&self, text: &str) -> bool {
        self.log.recent(5_000).iter().any(|entry| entry.message.contains(text))
    }
}

/// Asks again and again. There is no event for what a client sees.
pub async fn until(what: &str, is_so: impl AsyncFn() -> bool) {
    let wait = async {
        while !is_so().await {
            sleep(Duration::from_millis(5)).await;
        }
    };
    assert!(timeout(LIMIT, wait).await.is_ok(), "never: {what}");
}

/// The answer's payload.
pub fn read<T: DeserializeOwned>(answer: RpcResponse) -> T {
    serde_json::from_slice(answer.payload.unwrap().document()).unwrap()
}

/// Asks for something that needs no parameters.
pub async fn ask<T: DeserializeOwned>(client: &Client, method: RpcMethod) -> T {
    let answer = client.command(method, None).await.unwrap();
    read(answer)
}
