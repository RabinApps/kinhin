//! What a command gets from the process it runs in, as values, so that tests can run commands without one.

use std::collections::BTreeMap;
use std::env;
use std::ffi::{OsStr, OsString};
use std::fs;
use std::future::Future;
use std::io::{self, BufRead, BufReader, IsTerminal, Read, Write};
use std::mem;
use std::path::{Path, PathBuf};
use std::pin::Pin;
use std::sync::{Arc, Mutex, PoisonError};

use kinhin_core::clock::{Clock, SystemClock};
use kinhin_core::command::{CommandRunner, Reach, SystemRunner};
use kinhin_core::credentials;
use kinhin_core::executable::find;
use kinhin_core::host::{self, ARCH, boot_id};
use kinhin_core::log::{Log, LogOptions, LogWriter};
use kinhin_core::os::{Os, SystemOs};
use kinhin_core::paths::{Paths, Platform, Surroundings};
use kinhin_core::redact::LogRedactor;
use kinhin_core::runtime_guard::check_start;
use kinhin_core::update::{Origin, ReleaseSource, Updater};
use kinhin_daemon::{
    ALERT_INTERVAL, Client, EndRequests, FindProgram, HealingTimings, HostAgentSource, InstalledDaemon, Launcher,
    LibraryAddress, Reset, RunnerFeeds, ServiceHost, SwapGate, SystemLauncher, ThisMachine, Timings, UsersUninstall,
    Workshop, service_binary, socket_path,
};
use kinhin_domain::{BuildKind, HostFacts, InstanceNaming, StepPairings};
#[cfg(unix)]
use kinhin_features::sandbox::UsersMachine;
use tokio::task::spawn_blocking;

use crate::commands::VERSION;
use crate::failure::{Failure, NEEDS_ATTENTION, RUNTIME, USAGE};
use crate::output::Output;
use crate::terminal::{Hidden, hide_input};

/// The key that vouches for a release: the base64 of an Ed25519 public key, `UpdateKey.swift` in the Swift sources. Who
/// builds a release sets it. A build without one takes no update.
const UPDATE_KEY: Option<&str> = option_env!("KINHIN_SPARKLE_PUBLIC_KEY");

/// Where the sandbox users of a Mac have their homes. `SandboxUser` in Swift.
const SANDBOX_HOMES: &str = "/private/var/kinhin-sandbox";

/// Why the commands about them do nothing elsewhere.
pub(crate) const NO_SANDBOX_USERS: &str = "the sandbox users exist on macOS only";

/// Is done when the process is asked to end. Whoever goes on can wait for it again, for the next request.
pub type EndRequest = Pin<Box<dyn Future<Output = ()> + Send>>;

/// Finds the path of this program.
pub type Executable = Arc<dyn Fn() -> io::Result<PathBuf> + Send + Sync>;

/// Runs a command line. An error says how it failed.
pub type RunInTerminal = Arc<dyn Fn(&[String]) -> Result<(), String> + Send + Sync>;

/// What `kinhin setup repair` finds out about this machine and does in the terminal.
#[derive(Clone)]
pub struct ToolHost {
    /// This machine.
    pub facts: HostFacts,
    /// Its disk, where the programs of the runtimes are.
    pub os: Arc<dyn Os>,
    /// Finds a program by its name.
    pub find: FindProgram,
    /// The root of the disk, below which Linux says what it is.
    pub root: PathBuf,
    /// Whether root runs this.
    pub is_root: bool,
    /// Runs a command line in the terminal of the user, where `sudo` can ask for a password.
    pub in_terminal: RunInTerminal,
}

impl ToolHost {
    fn current() -> Self {
        Self {
            facts: host::facts(),
            os: Arc::new(SystemOs),
            find: Arc::new(|name| find(&SystemOs, name, None, env::var_os("PATH").as_deref(), &[])),
            root: PathBuf::from("/"),
            is_root: SystemOs.effective_user() == 0,
            in_terminal: Arc::new(in_terminal),
        }
    }
}

/// The process a command runs in.
pub struct Process {
    /// The command line, with the name of the program first.
    pub arguments: Vec<OsString>,
    /// The environment.
    pub environment: BTreeMap<OsString, OsString>,
    /// The user's home folder.
    pub home: PathBuf,
    /// The current folder.
    pub working_directory: PathBuf,
    /// Where short-lived files go.
    pub temporary_directory: PathBuf,
    /// Standard input.
    pub stdin: Box<dyn BufRead + Send>,
    /// Whether a person types it.
    pub is_interactive: bool,
    /// Standard output.
    pub stdout: Box<dyn Write + Send>,
    /// Whether that is a terminal, which text could drive.
    pub shows_in_terminal: bool,
    /// Standard error.
    pub stderr: Box<dyn Write + Send>,
    /// Standard error once more, for the log.
    pub log: Box<dyn Write + Send>,
    /// The date.
    pub clock: Arc<dyn Clock>,
    /// Compiles what masks credentials.
    pub redactor: fn() -> Result<LogRedactor, regex::Error>,
    /// Starts to listen for requests to end the process, which then no longer kill it.
    pub listen: fn() -> io::Result<EndRequest>,
    /// The same, also for the terminal being closed. For a command that has something to put back.
    pub listen_in_terminal: Box<dyn Fn() -> io::Result<EndRequest> + Send + Sync>,
    /// Hides what is typed into standard input, if that is possible.
    pub hide_input: Box<dyn Fn() -> Option<Hidden> + Send + Sync>,
    /// The system.
    pub platform: Platform,
    /// The tokens that are saved while the environment is the store.
    pub session: credentials::SessionTokens,
    /// How this program was built.
    pub build: BuildKind,
    /// The path of this program, without symbolic links.
    pub executable: Executable,
    /// Runs the tools of the system.
    pub runner: Arc<dyn CommandRunner>,
    /// Starts the VMs of Tart.
    pub launcher: Arc<dyn Launcher>,
    /// What the commands work with that need root.
    #[cfg(unix)]
    pub root: kinhin_features::sandbox::RootHost,
    /// Becomes the program of a command line, with these arguments. It only returns when it cannot.
    #[cfg(unix)]
    pub exec: fn(&[String]) -> io::Error,
    /// Reaches the daemon whose socket is at a path.
    pub connect: Box<dyn Fn(PathBuf) -> Client + Send + Sync>,
    /// Where the runner agent of host mode is downloaded from.
    pub agent_source: HostAgentSource,
    /// Where the newest versions of the runner agents for images are found.
    pub runner_feeds: RunnerFeeds,
    /// Where new versions of kinhin come from.
    pub releases: ReleaseSource,
    /// How tools are found and installed.
    pub tools: ToolHost,
}

impl Process {
    /// This process.
    #[must_use]
    pub fn current() -> Self {
        Self {
            arguments: env::args_os().collect(),
            environment: env::vars_os().collect(),
            home: env::home_dir().unwrap_or_default(),
            // Only a relative `KINHIN_SUPPORT_DIR` needs it.
            working_directory: env::current_dir().unwrap_or_default(),
            temporary_directory: env::temp_dir(),
            stdin: Box::new(BufReader::new(io::stdin())),
            is_interactive: io::stdin().is_terminal(),
            stdout: Box::new(io::stdout()),
            shows_in_terminal: io::stdout().is_terminal(),
            stderr: Box::new(io::stderr()),
            log: Box::new(io::stderr()),
            clock: Arc::new(SystemClock::new()),
            redactor: LogRedactor::new,
            listen,
            listen_in_terminal: Box::new(listen_in_terminal),
            hide_input: Box::new(hide_input),
            platform: Platform::CURRENT,
            session: credentials::SessionTokens::default(),
            build: BuildKind::CURRENT,
            executable: Arc::new(executable),
            runner: Arc::new(SystemRunner::new(Reach::Process)),
            launcher: Arc::new(SystemLauncher),
            #[cfg(unix)]
            root: kinhin_features::sandbox::RootHost {
                tree: Arc::new(kinhin_core::tree::SystemTree),
                effective_user: SystemOs.effective_user(),
            },
            #[cfg(unix)]
            exec,
            connect: Box::new(Client::new),
            agent_source: HostAgentSource::default(),
            runner_feeds: RunnerFeeds::default(),
            releases: ReleaseSource::github(UPDATE_KEY.unwrap_or_default()),
            tools: ToolHost::current(),
        }
    }

    pub(crate) fn split(self) -> (Machine, Output) {
        let machine = Machine {
            arguments: self.arguments,
            environment: self.environment,
            home: self.home,
            working_directory: self.working_directory,
            temporary_directory: self.temporary_directory,
            stdin: self.stdin,
            is_interactive: self.is_interactive,
            shows_in_terminal: self.shows_in_terminal,
            log: self.log,
            clock: self.clock,
            redactor: self.redactor,
            listen: self.listen,
            listen_in_terminal: self.listen_in_terminal,
            hide_input: Arc::from(self.hide_input),
            platform: self.platform,
            session: self.session,
            build: self.build,
            executable: self.executable,
            runner: self.runner,
            launcher: self.launcher,
            #[cfg(unix)]
            root: self.root,
            #[cfg(unix)]
            exec: self.exec,
            connect: self.connect,
            agent_source: self.agent_source,
            runner_feeds: self.runner_feeds,
            releases: self.releases,
            tools: self.tools,
        };
        (machine, Output::new(self.stdout, self.stderr, self.shows_in_terminal))
    }
}

#[cfg(unix)]
fn exec(line: &[String]) -> io::Error {
    use std::os::unix::process::CommandExt;

    let (program, arguments) = line
        .split_first()
        .map_or(("", line), |(program, rest)| (program.as_str(), rest));
    check_start(Path::new(program), arguments);
    std::process::Command::new(program).args(arguments).exec()
}

/// The child shares our terminal and our group of processes, so what the user types reaches it, Ctrl-C too.
fn in_terminal(line: &[String]) -> Result<(), String> {
    let (program, arguments) = line.split_first().ok_or("there is no command")?;
    check_start(Path::new(program), arguments);
    let status = std::process::Command::new(program).args(arguments).status();
    match status {
        Ok(status) if status.success() => Ok(()),
        Ok(status) => Err(status.to_string()),
        Err(error) => Err(error.to_string()),
    }
}

fn listen() -> io::Result<EndRequest> {
    EndRequests::listen().map(|requests| -> EndRequest { Box::pin(requests) })
}

fn listen_in_terminal() -> io::Result<EndRequest> {
    EndRequests::listen_in_terminal().map(|requests| -> EndRequest { Box::pin(requests) })
}

fn executable() -> io::Result<PathBuf> {
    env::current_exe().and_then(fs::canonicalize)
}

/// The most bytes of a line that is read. Anything a person types, or a token, is far shorter.
const MAX_LINE: u64 = 1024 * 1024;

/// Standard input, line by line.
pub(crate) struct Input(Arc<Mutex<Box<dyn BufRead + Send>>>);

impl Input {
    pub(crate) fn new(stdin: Box<dyn BufRead + Send>) -> Self {
        Self(Arc::new(Mutex::new(stdin)))
    }

    /// The next line without the spaces around it, or `None` at the end or when it does not end.
    pub(crate) async fn line(&self) -> Option<String> {
        let input = Arc::clone(&self.0);
        let read = spawn_blocking(move || {
            let mut line = String::new();
            let mut input = input.lock().unwrap_or_else(PoisonError::into_inner);
            let read = (&mut *input).take(MAX_LINE).read_line(&mut line);
            let is_whole = |bytes: &usize| *bytes > 0 && u64::try_from(*bytes).is_ok_and(|bytes| bytes < MAX_LINE);
            read.ok().filter(is_whole).map(|_| line.trim().to_owned())
        });
        read.await.unwrap_or_default()
    }
}

impl Input {
    /// Lets `read` have the rest of it on this thread, which has to be one that may wait.
    pub(crate) fn with_rest(&self, read: impl FnOnce(&mut dyn BufRead)) {
        let mut input = self.0.lock().unwrap_or_else(PoisonError::into_inner);
        read(&mut **input);
    }

    /// All there is, or its first bytes when there are more than `most`: one more than that, so that the caller can tell.
    pub(crate) async fn all(&self, most: u64) -> io::Result<Vec<u8>> {
        let input = Arc::clone(&self.0);
        let read = spawn_blocking(move || {
            let mut bytes = Vec::new();
            let mut input = input.lock().unwrap_or_else(PoisonError::into_inner);
            let limited = (&mut *input).take(most.saturating_add(1)).read_to_end(&mut bytes);
            limited.map(|_| bytes)
        });
        read.await.map_err(io::Error::other).flatten()
    }
}

/// Who a command of root is for.
#[cfg(unix)]
pub(crate) struct Caller {
    pub(crate) name: Option<String>,
    pub(crate) id: Option<String>,
}

/// The daemon as a service.
pub(crate) struct Service {
    pub(crate) daemon: InstalledDaemon,
    /// What it would run, or why it must not.
    pub(crate) binary: Result<String, Failure>,
    pub(crate) workshop: Workshop,
    pub(crate) writer: LogWriter,
}

/// A [`Process`] without its output.
pub(crate) struct Machine {
    pub(crate) arguments: Vec<OsString>,
    environment: BTreeMap<OsString, OsString>,
    home: PathBuf,
    pub(crate) working_directory: PathBuf,
    pub(crate) temporary_directory: PathBuf,
    stdin: Box<dyn BufRead + Send>,
    pub(crate) is_interactive: bool,
    pub(crate) shows_in_terminal: bool,
    log: Box<dyn Write + Send>,
    pub(crate) clock: Arc<dyn Clock>,
    redactor: fn() -> Result<LogRedactor, regex::Error>,
    listen: fn() -> io::Result<EndRequest>,
    listen_in_terminal: Box<dyn Fn() -> io::Result<EndRequest> + Send + Sync>,
    pub(crate) hide_input: Arc<dyn Fn() -> Option<Hidden> + Send + Sync>,
    pub(crate) platform: Platform,
    session: credentials::SessionTokens,
    pub(crate) build: BuildKind,
    pub(crate) executable: Executable,
    pub(crate) runner: Arc<dyn CommandRunner>,
    launcher: Arc<dyn Launcher>,
    #[cfg(unix)]
    pub(crate) root: kinhin_features::sandbox::RootHost,
    #[cfg(unix)]
    pub(crate) exec: fn(&[String]) -> io::Error,
    connect: Box<dyn Fn(PathBuf) -> Client + Send + Sync>,
    pub(crate) agent_source: HostAgentSource,
    runner_feeds: RunnerFeeds,
    releases: ReleaseSource,
    pub(crate) tools: ToolHost,
}

impl Machine {
    pub(crate) fn variable(&self, name: &str) -> Option<OsString> {
        self.environment.get(&OsString::from(name)).cloned()
    }

    pub(crate) fn paths(&self) -> Paths {
        let surroundings = Surroundings {
            home: self.home.clone(),
            working_directory: self.working_directory.clone(),
            support_directory: self.variable("KINHIN_SUPPORT_DIR"),
            xdg_data_home: self.variable("XDG_DATA_HOME"),
            local_app_data: self.variable("LOCALAPPDATA"),
        };
        Paths::new(self.platform, &surroundings)
    }

    pub(crate) fn client(&self) -> Client {
        (self.connect)(socket_path(&self.paths()))
    }

    /// What masks credentials. The patterns are part of the program, so this only fails when one was written wrong.
    pub(crate) fn redactor(&self) -> Result<LogRedactor, Failure> {
        (self.redactor)().map_err(|error| Failure::new(format!("cannot mask credentials: {error}"), NEEDS_ATTENTION))
    }

    /// Listens for requests to end the process.
    pub(crate) fn listen(&self) -> Result<EndRequest, Failure> {
        (self.listen)().map_err(cannot_listen)
    }

    /// Listens for requests to end the process and for the terminal being closed.
    pub(crate) fn listen_in_terminal(&self) -> Result<EndRequest, Failure> {
        (self.listen_in_terminal)().map_err(cannot_listen)
    }

    /// The daemon as a service of this user's, and what an engine is made of, for the config and the log.
    pub(crate) fn service(self) -> Result<Service, Failure> {
        let binary = self.service_binary();
        let (daemon, workshop, writer) = self.installed()?;
        Ok(Service {
            daemon,
            binary,
            workshop,
            writer,
        })
    }

    /// This copy of kinhin and where its newer versions come from.
    pub(crate) fn updater(&self) -> Result<Updater, Failure> {
        let program = self.program()?;
        // What a developer built is never replaced by a release.
        let origin = match self.build {
            BuildKind::Debug => Origin::Unmanaged,
            BuildKind::Release => Origin::detect(&SystemOs, &program),
        };
        // Not `KINHIN_SUPPORT_DIR`, which can be a folder that others can write to: a program waits there until it runs.
        let own = Surroundings {
            home: self.home.clone(),
            local_app_data: self.variable("LOCALAPPDATA"),
            ..Surroundings::default()
        };
        Ok(Updater {
            source: self.releases.clone(),
            current: VERSION.to_owned(),
            program,
            origin,
            arch: ARCH,
            state: self.paths().state(),
            downloads: Paths::new(self.platform, &own).support().join("downloads"),
            system_root: self.variable("SystemRoot"),
            os: Arc::new(SystemOs),
            runner: Arc::clone(&self.runner),
        })
    }

    /// What a reset works with, and the writer of its log.
    pub(crate) fn reset(self) -> Result<(Reset, LogWriter), Failure> {
        let (daemon, platform, path) = (self.client(), self.platform, self.variable("PATH"));
        let sandbox = UsersUninstall {
            homes: PathBuf::from(SANDBOX_HOMES),
            commands: Arc::clone(&self.runner),
            kinhin: (self.executable)().ok(),
            effective_user: SystemOs.effective_user(),
            is_interactive: self.is_interactive,
        };
        let (service, workshop, writer) = self.installed()?;
        let reset = Reset {
            workshop,
            daemon,
            service: Some(service),
            platform,
            path,
            sandbox,
        };
        Ok((reset, writer))
    }

    /// The daemon as a service, and what else a [`Service`] is made of.
    pub(crate) fn installed(self) -> Result<(InstalledDaemon, Workshop, LogWriter), Failure> {
        let (platform, runner, daemon) = (self.platform, Arc::clone(&self.runner), self.client());
        let [xdg_config_home, launch_agents, path, system_root] =
            ["XDG_CONFIG_HOME", "KINHIN_LAUNCH_AGENTS_DIR", "PATH", "SystemRoot"].map(|name| self.variable(name));
        let environment = self.text_environment();
        let (workshop, writer) = self.workshop()?;
        let daemon = InstalledDaemon::new(ServiceHost {
            platform,
            paths: workshop.paths.clone(),
            home: workshop.home.clone(),
            xdg_config_home,
            launch_agents,
            path,
            system_root,
            environment,
            task: None,
            daemon,
            os: Arc::clone(&workshop.os),
            clock: Arc::clone(&workshop.clock),
            runner,
            log: workshop.log.clone(),
            redactor: Arc::clone(&workshop.redactor),
        });
        Ok((daemon, workshop, writer))
    }

    /// The variables that are text. No other is one that anything of ours reads.
    fn text_environment(&self) -> BTreeMap<String, String> {
        let texts = self.environment.iter();
        let texts = texts.filter_map(|(name, value)| name.to_str().zip(value.to_str()));
        texts.map(|(name, value)| (name.to_owned(), value.to_owned())).collect()
    }

    /// What the user types. Only the first one who asks gets it.
    pub(crate) fn input(&mut self) -> Input {
        let stdin = mem::replace(&mut self.stdin, Box::new(io::empty()));
        Input::new(stdin)
    }

    /// What the commands about the sandbox users of a Mac work with, and who called `sudo`.
    #[cfg(unix)]
    pub(crate) fn sandbox_users(&self) -> Result<(UsersMachine, Caller), Failure> {
        if self.platform != Platform::MacOs {
            return Err(Failure::new(NO_SANDBOX_USERS, NEEDS_ATTENTION));
        }
        let kinhin = (self.executable)().map_err(|error| Failure::new(error.to_string(), RUNTIME))?;
        let text = |name: &str| Some(self.variable(name)?.to_string_lossy().into_owned());
        let caller = if self.root.effective_user == 0 {
            Caller {
                name: text("SUDO_USER"),
                id: text("SUDO_UID"),
            }
        } else {
            Caller {
                name: text("USER"),
                id: Some(self.root.effective_user.to_string()),
            }
        };
        let machine = UsersMachine {
            root: self.root.clone(),
            commands: Arc::clone(&self.runner),
            redactor: Arc::new(self.redactor()?),
            kinhin,
        };
        Ok((machine, caller))
    }

    /// The path of this program, without symbolic links.
    fn program(&self) -> Result<PathBuf, Failure> {
        (self.executable)().map_err(|_| {
            let text = "could not determine the kinhin executable path; reinstall using an absolute binary path";
            Failure::new(text, RUNTIME)
        })
    }

    /// The path by which a service runs this program.
    pub(crate) fn service_binary(&self) -> Result<String, Failure> {
        let executable = self.program()?;
        service_binary(&SystemOs, self.platform, self.build, &executable)
            .map_err(|refused| Failure::new(refused.to_string(), USAGE))
    }

    /// How the instances of this process are named.
    fn naming(&self) -> Result<InstanceNaming, Failure> {
        let prefix = self.variable("KINHIN_INSTANCE_PREFIX");
        let prefix = prefix.map(|prefix| prefix.to_string_lossy().into_owned());
        InstanceNaming::resolve(prefix.as_deref(), self.build)
            .map_err(|error| Failure::new(error.to_string(), NEEDS_ATTENTION))
    }

    /// Where `strict` keeps a runner outside its guest.
    fn pairings(&self) -> StepPairings {
        StepPairings::served(self.build, |name| {
            self.variable(name).map(|value| value.to_string_lossy().into_owned())
        })
    }

    /// What looks after a runner outside its guests, and what asks it to end.
    #[cfg(unix)]
    pub(crate) fn outside_helper(
        self,
        arguments: Vec<String>,
    ) -> Result<(kinhin_daemon::outside::unix::command::HelperProcess, EndRequest), Failure> {
        use kinhin_daemon::outside::unix::{command::HelperProcess, here::Programs, links::own_link_directory};

        let asked = self.listen_in_terminal()?;
        let path = self.variable("PATH");
        let runtime_directory = self.variable("XDG_RUNTIME_DIR");
        let runtime_directory = runtime_directory.as_deref().and_then(OsStr::to_str);
        let helper = HelperProcess {
            arguments,
            cli: (self.executable)().map_err(|error| Failure::new(error.to_string(), RUNTIME))?,
            find: searching(path.clone()),
            keeping: Box::new(Programs::keeping),
            os: host::OS,
            user: self.variable("USER").unwrap_or_default().to_string_lossy().into_owned(),
            path,
            link_directory: own_link_directory(runtime_directory),
            naming: self.naming()?,
            pairings: self.pairings(),
            redactor: Arc::new(self.redactor()?),
            clock: self.clock,
            home: self.home,
            temporary_directory: self.temporary_directory,
            input: Box::new(self.stdin),
            errors: self.log,
        };
        Ok((helper, asked))
    }

    /// Everything an engine is made of on this machine, and the writer of its log.
    pub(crate) fn workshop(self) -> Result<(Workshop, LogWriter), Failure> {
        let paths = self.paths();
        let (naming, pairings) = (self.naming()?, self.pairings());
        let redactor = Arc::new(self.redactor()?);
        let os: Arc<dyn Os> = Arc::new(SystemOs);
        let options = LogOptions {
            naming: naming.clone(),
            ..LogOptions::default()
        };
        // Only jobs on the machine itself need it. Without it they fail to start, and say so.
        let supervisor = (self.executable)().unwrap_or_default();
        let path = self.variable("PATH");
        let docker = own_docker(self.variable("KINHIN_DOCKER_PATH"), BuildKind::CURRENT);
        let library = library(
            self.variable("KINHIN_PRO_SERVER"),
            self.variable("KINHIN_PRO_RELAY"),
            BuildKind::CURRENT,
        );
        let timings = timings(self.variable("KINHIN_HEALING_TIMINGS").as_deref(), BuildKind::CURRENT);
        let environment = self.text_environment();
        let (log, writer) = Log::new(options, Arc::clone(&redactor), Arc::clone(&self.clock), self.log);
        let machine = ThisMachine {
            facts: self.tools.facts,
            support: paths.support().to_owned(),
            home: self.home.clone(),
            path,
            docker,
            environment,
            pairings: pairings.clone(),
            runner: self.runner,
            launcher: self.launcher,
            supervisor,
            temporary_directory: self.temporary_directory,
            os: self.tools.os,
            clock: Arc::clone(&self.clock),
            log: log.clone(),
            redactor: Arc::clone(&redactor),
            naming: naming.clone(),
            agent_source: self.agent_source,
            runner_feeds: self.runner_feeds,
            swaps: SwapGate::default(),
        };
        let credentials = credentials::Settings {
            session: self.session,
            os: Arc::clone(&os),
            log: log.clone(),
            redactor: Arc::clone(&redactor),
            platform: self.platform,
            support: paths.support().to_owned(),
            environment: self.environment.into_iter().collect(),
        };
        let workshop = Workshop {
            ledger: Arc::new(kinhin_daemon::instance_ledger(&paths, &os, &log)),
            paths,
            home: self.home,
            os,
            host: self.tools.facts,
            clock: self.clock,
            log,
            redactor,
            naming,
            pairings,
            credentials,
            library,
            outside: Arc::new(machine),
            boot_id: boot_id(),
            timings,
            alert_interval: ALERT_INTERVAL,
        };
        Ok((workshop, writer))
    }
}

#[allow(clippy::needless_pass_by_value, reason = "for `map_err`")]
fn cannot_listen(error: io::Error) -> Failure {
    Failure::new(format!("cannot listen for signals: {error}"), NEEDS_ATTENTION)
}

/// Finds programs in the folders of `path`, for a runner outside its guests. On a Mac its helper needs none.
#[cfg(unix)]
fn searching(path: Option<OsString>) -> Arc<kinhin_daemon::outside::prerequisite::Find> {
    Arc::new(move |name| find(&SystemOs, name, None, path.as_deref(), &[]))
}

/// The `docker` that a test brings along. Release builds ignore it: whoever can set a variable must not choose what the
/// daemon runs.
fn own_docker(path: Option<OsString>, build: BuildKind) -> Option<PathBuf> {
    path.filter(|_| build == BuildKind::Debug).map(PathBuf::from)
}

/// The image library of the daemon. In a debug build a test can have one of its own.
fn library(server: Option<OsString>, relay: Option<OsString>, build: BuildKind) -> LibraryAddress {
    let usual = LibraryAddress::default();
    let own = |address: Option<OsString>| {
        let address = address.filter(|_| build == BuildKind::Debug);
        address.and_then(|address| address.into_string().ok())
    };
    LibraryAddress {
        server: own(server).unwrap_or(usual.server),
        relay: own(relay).unwrap_or(usual.relay),
    }
}

/// How long the engine waits for what. In a debug build a test can have healing look every few seconds.
fn timings(healing: Option<&OsStr>, build: BuildKind) -> Timings {
    let mut timings = Timings::default();
    if build == BuildKind::Debug && healing.is_some_and(|speed| speed == "fast") {
        timings.healing = HealingTimings::FAST;
    }
    timings
}

#[cfg(test)]
mod tests {
    use super::*;

    #[cfg(unix)]
    #[test]
    fn a_program_that_is_not_there_is_not_run() {
        for line in [vec!["/nothing/here".to_owned(), "word".to_owned()], Vec::new()] {
            assert_eq!(exec(&line).kind(), io::ErrorKind::NotFound);
        }
    }

    #[cfg(unix)]
    #[test]
    fn a_program_is_looked_for_on_the_path() {
        let find = searching(Some("/bin".into()));
        assert!(find("sh").is_some());
        assert_eq!(find("no-such-program-of-kinhin"), None);
    }

    #[test]
    fn only_a_debug_build_takes_a_docker_from_the_environment() {
        let path = || Some(OsString::from("/tmp/docker"));
        assert_eq!(own_docker(path(), BuildKind::Debug), Some(PathBuf::from("/tmp/docker")));
        assert_eq!(own_docker(path(), BuildKind::Release), None);
        assert_eq!(own_docker(None, BuildKind::Debug), None);
    }

    #[test]
    fn only_a_debug_build_has_another_library() {
        let here = |name: &str| Some(OsString::from(format!("http://127.0.0.1/{name}")));
        let own = library(here("pro"), here("relay"), BuildKind::Debug);
        assert_eq!(own.server, "http://127.0.0.1/pro");
        assert_eq!(own.relay, "http://127.0.0.1/relay");
        let usual = LibraryAddress::default();
        assert_eq!(library(here("pro"), here("relay"), BuildKind::Release), usual);
        assert_eq!(library(None, None, BuildKind::Debug), usual);
    }

    #[test]
    fn only_a_debug_build_heals_faster() {
        let healing = |speed: Option<&str>, build| timings(speed.map(OsStr::new), build).healing;
        assert_eq!(healing(Some("fast"), BuildKind::Debug), HealingTimings::FAST);
        for (speed, build) in [
            (Some("fast"), BuildKind::Release),
            (Some("slow"), BuildKind::Debug),
            (None, BuildKind::Debug),
        ] {
            assert_eq!(healing(speed, build), HealingTimings::default());
        }
    }

    #[test]
    fn a_command_in_the_terminal_says_how_it_failed() {
        let run = |line: &[&str]| in_terminal(&line.iter().copied().map(str::to_owned).collect::<Vec<_>>());
        #[cfg(unix)]
        let shell = ["/bin/sh", "-c"];
        #[cfg(windows)]
        let shell = ["cmd.exe", "/c"];
        assert_eq!(run(&[&shell[..], &["exit 0"]].concat()), Ok(()));
        let failed = run(&[&shell[..], &["exit 3"]].concat()).unwrap_err();
        assert!(failed.ends_with(": 3"), "{failed}");
        run(&["/nothing/here"]).unwrap_err();
        run(&[]).unwrap_err();
    }

    #[test]
    fn this_machine_has_no_program_of_that_name() {
        assert_eq!((ToolHost::current().find)("no-such-program-of-kinhin"), None);
    }
}
