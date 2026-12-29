//! From the config file to the parts of an engine. `ConfigLoader.load`, `ConfigLoader.engineToken` and
//! `FleetEngine.production`.

mod apple;
mod config_file;
mod docker;
mod downloads;
mod hyperv;
mod images;
mod machine;
#[cfg(not(unix))]
mod no_outside;
#[cfg(unix)]
mod outside;
mod recipes;
mod repositories;
mod secrets;
mod tart;

use std::collections::BTreeSet;
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::time::Duration;

use async_trait::async_trait;
use kinhin_config::{
    Account, Config, ConfigError, Docker, Facts, HyperV, LINUX_IMAGE, Loaded, Machine, check_change, load, outline,
};
use kinhin_core::clock::Clock;
use kinhin_core::command::CommandRunner;
use kinhin_core::credentials::{self, CredentialError, CredentialStore};
use kinhin_core::host::{HostResources, UsageProbe};
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::paths::Paths;
use kinhin_core::redact::LogRedactor;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{
    AccountName, CategorizedError, ErrorCategory, ForgeId, HostFacts, HostSandboxMode, InstanceNaming, LinuxPlatform,
    Redactor, Runtime, RuntimeError, RuntimeId, Secret, StepPairings, Timestamp, VmPhases,
};
use kinhin_features::alerts::{self, Delivery, ReadToken};
use kinhin_features::recipes::{ImageTool, RecipeRuntime};
use kinhin_fleet::{
    ConnectError, Engine, EngineError, ForgeConnector, Parts, RunStamp, Settings, Timings, TokenSource, Unsupported,
};
use kinhin_images::{AppleImages, BakedImages, DockerImages, TartImages};
use kinhin_runtimes::{ContainerTool, GuestPassword, HostAgent, InstanceLedger, NewDisk};
use kinhin_schema::rpc::{DoctorReplyCheck, DoctorReplyInstall, SetupProblem};
use tokio::task::{JoinError, spawn_blocking};
use tokio_util::sync::CancellationToken;

use crate::{BoundedCache, CommandLineTools, JobOutput, Programs, ToolInstaller};

pub use apple::{ContainerFindings, WantedContainers};
pub(crate) use apple::{images as container_images, of as container_of, usual as usual_container};
pub(crate) use config_file::{ChangeError, labels};
pub use docker::{DockerFindings, ImageFound};
pub use downloads::megabytes;
pub use hyperv::DiskError;
pub use images::{FollowedImage, Images, NoRollback, Rollback};
pub use machine::ThisMachine;
pub use recipes::{EntryChange, RecipePlace, RecipePlan, RecipeTrouble, ScriptChange};
pub use repositories::{Repositories, RepositoryFile};
pub use tart::{TartFindings, TartImage};

/// The largest config file that is read. A real one has a few kilobytes.
const MAX_CONFIG_BYTES: u64 = 4 * 1024 * 1024;

/// How long the alert webhooks wait between two looks at the problems of the fleet. `FleetEngine.alertInterval`.
pub const ALERT_INTERVAL: Duration = Duration::from_secs(15);

/// Why there is no engine for the config file as it is now.
#[derive(Debug, thiserror::Error)]
pub enum SetupError {
    /// There is no config file.
    #[error("config not found at {} — run `kinhin config init` to create one", .0.display())]
    NoConfig(PathBuf),
    /// The config file cannot be read.
    #[error("config could not be read at {}: {source}", path.display())]
    Unreadable {
        /// The file.
        path: PathBuf,
        /// Why.
        source: kinhin_core::Error,
    },
    /// It holds something else than text.
    #[error("config could not be read at {}: {source}", path.display())]
    NotText {
        /// The file.
        path: PathBuf,
        /// Where the text ends.
        source: std::string::FromUtf8Error,
    },
    /// Something in it is wrong.
    #[error(transparent)]
    Invalid(#[from] ConfigError),
    /// It asks for what this engine cannot do.
    #[error(transparent)]
    Unsupported(#[from] Unsupported),
    /// It names no forge.
    #[error(
        "no forge ready — add an account under `accounts:` in the config, and store its token (`kinhin auth set \
         --account NAME`)"
    )]
    NoAccount,
    /// No token is stored for any of its accounts.
    #[error("no account has a token in {0} — run `kinhin auth list`, then `kinhin auth set --account NAME`")]
    NoToken(&'static str),
    /// The config runs jobs in Hyper-V VMs, and nobody can sign in to them.
    #[error("the password of the Windows in the Hyper-V VMs is not stored — run `kinhin auth set --hyperv`")]
    NoGuestPassword,
    /// The stored tokens cannot be read.
    #[error(transparent)]
    Credentials(#[from] CredentialError),
    /// The forges cannot be reached from here at all.
    #[error(transparent)]
    Connector(#[from] ConnectError),
    /// The engine cannot be made.
    #[error(transparent)]
    Engine(#[from] EngineError),
    /// Reading all this broke down.
    #[error("the config could not be applied: {0}")]
    Broken(#[from] JoinError),
}

impl SetupError {
    /// What a client does about it.
    #[must_use]
    pub const fn problem(&self) -> SetupProblem {
        match self {
            Self::NoConfig(_) => SetupProblem::ConfigMissing,
            Self::Unreadable { .. } | Self::NotText { .. } | Self::Invalid(_) => SetupProblem::ConfigInvalid,
            Self::Unsupported(_) => SetupProblem::Unsupported,
            Self::NoAccount => SetupProblem::NoAccounts,
            Self::NoToken(_) => SetupProblem::NoToken,
            Self::NoGuestPassword | Self::Credentials(_) | Self::Connector(_) | Self::Engine(_) | Self::Broken(_) => {
                SetupProblem::Other
            }
        }
    }
}

/// Why there is no fleet.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Gap {
    pub(crate) problem: SetupProblem,
    /// For people. It can still hold a secret.
    pub(crate) reason: String,
}

impl From<&SetupError> for Gap {
    fn from(error: &SetupError) -> Self {
        Self {
            problem: error.problem(),
            reason: error.to_string(),
        }
    }
}

impl CategorizedError for SetupError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::NoConfig(_)
            | Self::Unreadable { .. }
            | Self::NotText { .. }
            | Self::Invalid(_)
            | Self::Unsupported(_)
            | Self::NoAccount => ErrorCategory::Config,
            Self::NoToken(_) | Self::NoGuestPassword => ErrorCategory::Auth,
            Self::Credentials(error) => error.category(),
            Self::Connector(_) | Self::Engine(_) | Self::Broken(_) => ErrorCategory::Runtime,
        }
    }
}

/// What an engine reaches outside this process. [`ThisMachine`] is the real one.
#[async_trait]
pub trait Outside: Send + Sync {
    /// What the machine has.
    fn resources(&self) -> HostResources;

    /// The disk that is free for new instances, in GB.
    fn free_disk_gb(&self) -> u32;

    /// Runs the containers `docker` describes. A step leaves `reserve_disk_gb` GB of the disk of this machine free.
    fn runtime(&self, docker: &Docker, reserve_disk_gb: u32) -> Arc<dyn Runtime>;

    /// Runs the Apple containers that `config` describes, on a Mac. Also when it has none: the runtime then finds and removes
    /// what an earlier config left. `None` on another system.
    fn apple_runtime(&self, config: &Config) -> Option<Arc<dyn Runtime>>;

    /// Runs the Tart VMs that `config` describes, on a Mac. Also when it has none: the runtime then finds and removes what an
    /// earlier config left. `None` on another system.
    fn tart_runtime(&self, config: &Config) -> Option<Arc<dyn VmPhases>>;

    /// Runs the Hyper-V VMs that `config` describes, on Windows. `password` reads the one of the Windows in them. Without
    /// `hyperv:` it finds and removes what an earlier config left, and is `None` when there never was a VM. `None` on another
    /// system.
    fn hyperv_runtime(&self, config: Option<&Config>, password: Arc<GuestPassword>) -> Option<Arc<dyn Runtime>>;

    /// Makes the base disk that `section` names, as `disk` says and at `now`, with the account of the section in it.
    /// Fails on another system than Windows.
    async fn make_hyperv_disk(
        &self,
        section: &HyperV,
        password: Arc<GuestPassword>,
        disk: &NewDisk,
        now: Timestamp,
        cancel: &CancellationToken,
    ) -> Result<(), RuntimeError>;

    /// What Tart pulled, with the bounds of `tart_cache:` in `config`. `None` without any, and on another system than a
    /// Mac's.
    fn pulled_images(&self, config: &Config) -> Option<Arc<dyn BoundedCache>>;

    /// The downloads of toolchains that the VMs of `config` share, with the bounds of `toolchain_cache:`. `None` when it has no
    /// VMs or `auto_prune: false`, and on another system than a Mac's.
    fn toolchain_downloads(&self, config: &Config) -> Option<Arc<dyn BoundedCache>>;

    /// What is missing here for runners that stay outside the guests of `runtimes`, each with the command that helps. `tart`
    /// is where the config says that is.
    async fn outside_lacks(&self, runtimes: &BTreeSet<RuntimeId>, tart: Option<&Path>) -> BTreeSet<String>;

    /// Runs the container of a task, of the size that `docker` describes and as closed as a strict one. With
    /// `accepts_shared_kernel` also where all containers share one VM.
    fn task_runtime(&self, docker: &Docker, accepts_shared_kernel: bool) -> Arc<dyn Runtime>;

    /// Runs the commands of tasks. It stops all that a command started.
    fn task_commands(&self) -> Arc<dyn CommandRunner>;

    /// kinhin's own command, which looks after those of a task on Windows.
    fn task_supervisor(&self) -> PathBuf;

    /// The images of the Docker that `docker` describes. The bakes are recorded in `baked`.
    fn images(&self, docker: &Docker, baked: BakedImages) -> DockerImages;

    /// The images of the VMs that `config` describes, or of the usual ones without a config. The bakes are recorded in
    /// `baked`. `None` on another system than a Mac's.
    fn tart_images(&self, config: Option<&Config>, baked: BakedImages) -> Option<TartImages>;

    /// The images of the Apple containers that `config` describes, or of the usual ones where it says nothing. The bakes are
    /// recorded in `baked`. `None` on another system than a Mac's.
    fn apple_images(&self, config: Option<&Config>, baked: BakedImages) -> Option<AppleImages>;

    /// The command that has the images of `runtime`, which is not Tart, for the runners that `config` describes.
    ///
    /// # Errors
    /// When it is not installed.
    fn image_tool(&self, runtime: RecipeRuntime, config: &Config) -> Result<ImageTool, RuntimeError>;

    /// Runs jobs on the machine itself. `sandbox` says what to do about routes that ask for isolation.
    fn host_runtime(&self, sandbox: HostSandboxMode) -> Arc<dyn Runtime>;

    /// The command line tools that have containers and are installed here: Docker's first. It waits for the disk.
    fn container_tools(&self) -> Vec<ContainerTool>;

    /// Apple's Command Line Tools, for the doctor. `None` on another system than a Mac.
    async fn examine_command_line_tools(&self) -> Option<CommandLineTools>;

    /// The doctor's row about the task that starts the daemon. `None` on another system than Windows.
    async fn examine_daemon_task(&self) -> Option<DoctorReplyCheck>;

    /// How this copy of kinhin was installed, for the doctor. `None` when it does not know where it is. It waits for the disk.
    fn examine_install(&self) -> Option<DoctorReplyInstall>;

    /// Looks at Docker for the doctor: with `docker`, also whether it can run the containers it describes.
    async fn examine_docker(&self, docker: Option<&Docker>) -> DockerFindings;

    /// Looks at Apple's `container`, and whether it can run those containers of `config` that are `wanted`. `None` on another
    /// system than a Mac's, and when there are none.
    async fn examine_container(&self, config: Option<&Config>, wanted: WantedContainers) -> Option<ContainerFindings>;

    /// Looks at Tart for the doctor, and whether it can run the VMs that `config` describes, or the usual ones without a
    /// config. `None` when that has no use for Tart, and on another system than a Mac's.
    async fn examine_tart(&self, config: Option<&Config>) -> Option<TartFindings>;

    /// Looks for the programs that run jobs or install others. It waits for the disk.
    fn programs(&self) -> Programs;

    /// Installs those programs. All that a command starts ends with it. Finding them waits for the disk.
    fn tool_installer(&self) -> ToolInstaller;

    /// The same machine for work that somebody follows: what is logged about it and what its scripts write also goes to
    /// `output`.
    fn watched(&self, output: &Arc<JobOutput>) -> Arc<dyn Outside>;

    /// Whether gVisor, the kernel of `docker.runtime_sandbox`, is installed. It waits for the disk.
    fn has_gvisor(&self) -> bool;

    /// Whether all of `agents`, which run jobs on the machine itself, are installed, or why nobody can tell.
    async fn has_host_agents(&self, agents: &[HostAgent]) -> Result<bool, String>;

    /// Installs those that are not. Returns their names and versions, or why one is not there.
    async fn install_host_agents(&self, agents: &[HostAgent]) -> Result<String, String>;

    /// Reaches the forges of the accounts whose tokens `tokens` has.
    ///
    /// # Errors
    /// When this machine cannot reach any.
    fn connector(&self, tokens: Arc<dyn TokenSource>) -> Result<Arc<dyn ForgeConnector>, ConnectError>;

    /// The names of the repositories, groups or clusters that `token` sees on the forge of `account`, whatever its scope.
    /// `None` for a forge that cannot be asked.
    async fn repositories(&self, account: &Account, token: Secret<String>) -> Result<Option<Vec<String>>, String>;

    /// Reads the files of the repositories that `token` sees on the forge of `account`. `None` for a forge that kinhin
    /// cannot ask for files.
    ///
    /// # Errors
    /// When there is no way to reach that forge.
    fn reader(&self, account: &Account, token: Secret<String>) -> Result<Option<Arc<dyn Repositories>>, String>;

    /// Sends messages to the webhooks of `alerts:`, with the tokens that `read_token` has. `item` is what an entry of
    /// their store is called.
    ///
    /// # Errors
    /// When this machine cannot send any.
    fn alerts(&self, read_token: Arc<ReadToken>, item: &'static str) -> Result<Arc<dyn Delivery>, alerts::Error>;
}

/// An engine and what it was made from.
#[derive(Clone)]
pub struct Built {
    /// The engine.
    pub engine: Arc<Engine>,
    /// Its parts.
    pub parts: Parts,
    /// The config.
    pub config: Config,
}

/// Reads the config file and makes the parts of the engine it asks for.
#[derive(Clone)]
pub struct Workshop {
    /// Where the files are.
    pub paths: Paths,
    /// The user's home folder, for a `~` in the config.
    pub home: PathBuf,
    /// The machine.
    pub os: Arc<dyn Os>,
    /// What the machine is, which decides what the config can ask for.
    pub host: HostFacts,
    /// The date.
    pub clock: Arc<dyn Clock>,
    /// The log of the process.
    pub log: Log,
    /// Masks credentials.
    pub redactor: Arc<LogRedactor>,
    /// How instances are named.
    pub naming: InstanceNaming,
    /// Holds the instances of the fleet. Made with [`instance_ledger`], and for the engines of this process only: its
    /// tasks have one of their own.
    pub ledger: Arc<InstanceLedger>,
    /// Where `strict` keeps a runner outside its guest.
    pub pairings: StepPairings,
    /// Where the tokens are. Opened anew for each engine, so that a store that did not work once is tried again.
    pub credentials: credentials::Settings,
    /// Docker and the forges.
    pub outside: Arc<dyn Outside>,
    /// This boot ([`boot_id`](kinhin_core::host::boot_id)).
    pub boot_id: Option<String>,
    /// How long the engine waits for what.
    pub timings: Timings,
    /// How often the webhooks of `alerts:` are compared with the problems there are. [`ALERT_INTERVAL`] is the usual one.
    pub alert_interval: Duration,
}

/// The instances of the fleet and of every task, in whichever process. What this one holds is let go when it is dropped.
#[must_use]
pub fn instance_ledger(paths: &Paths, os: &Arc<dyn Os>, log: &Log) -> InstanceLedger {
    InstanceLedger::new(paths.state().join("instances"), Arc::clone(os), log.clone())
}

impl Workshop {
    /// Whether an engine could be made for the config file as it is now. Makes none.
    pub(crate) fn rehearse(&self) -> Result<(), SetupError> {
        self.config().and_then(|config| self.parts(&config)).map(drop)
    }

    /// An engine for the config file as it is now, which does nothing yet.
    ///
    /// # Errors
    /// [`SetupError`] with the first thing that is in the way.
    pub async fn engine(&self) -> Result<Built, SetupError> {
        let workshop = self.clone();
        // The disk and the store of the tokens can take a while.
        let work = spawn_blocking(move || {
            let config = workshop.config()?;
            workshop.parts(&config).map(|parts| (config, parts))
        });
        let (config, parts) = work.await??;
        Ok(Built {
            engine: Arc::new(Engine::new(parts.clone())?),
            parts,
            config,
        })
    }

    /// Reads and checks the config file. Logs the keys that were ignored.
    ///
    /// # Errors
    /// [`SetupError`] when there is none or it is wrong.
    pub fn config(&self) -> Result<Config, SetupError> {
        let Loaded { config, warnings, .. } = self.load(&self.config_text(self.config_bytes()?)?)?;
        for warning in &warnings {
            // It names a key, which can hold anything.
            self.log.warn("config", &self.without_secrets(warning, Some(&config)));
        }
        Ok(config)
    }

    /// Checks `text` as a config file of this machine.
    pub(crate) fn load(&self, text: &str) -> Result<Loaded, ConfigError> {
        self.with_facts(|facts| load(text, facts))
    }

    /// Checks whether a config file with the text `old` may become `new`: a good one has to stay good, and one that does
    /// not load may not get worse.
    pub(crate) fn check_change(&self, old: &str, new: &str) -> Result<(), ConfigError> {
        self.with_facts(|facts| check_change(old, new, facts))
    }

    /// What there is to know from the config file, also when it does not load. `None` without one that can be read.
    #[must_use]
    pub fn outline(&self) -> Option<Config> {
        let text = self.config_bytes().and_then(|bytes| self.config_text(bytes)).ok()?;
        self.with_facts(|facts| outline(&text, facts))
    }

    pub(crate) fn with_facts<T>(&self, check: impl FnOnce(&Facts) -> T) -> T {
        check(&Facts {
            host: self.host,
            naming: &self.naming,
            home: &self.home.to_string_lossy(),
            support_directory: &self.paths.support().to_string_lossy(),
            time_zone: &Machine::time_zone(),
            probe: &Machine,
        })
    }

    /// What the config file holds.
    pub(crate) fn config_bytes(&self) -> Result<Vec<u8>, SetupError> {
        self.bytes_of(self.paths.config())
    }

    /// What `path` holds, a config file.
    fn bytes_of(&self, path: PathBuf) -> Result<Vec<u8>, SetupError> {
        read_bounded(&*self.os, &path, MAX_CONFIG_BYTES).map_err(|source| match source {
            kinhin_core::Error::Os(error) if error.kind() == std::io::ErrorKind::NotFound => SetupError::NoConfig(path),
            source => SetupError::Unreadable { path, source },
        })
    }

    /// `bytes` of the config file as text.
    pub(crate) fn config_text(&self, bytes: Vec<u8>) -> Result<String, SetupError> {
        text_of(self.paths.config(), bytes)
    }

    /// The parts of an engine for `config`. At least one of its accounts has a token.
    fn parts(&self, config: &Config) -> Result<Parts, SetupError> {
        let (settings, docker) = self.settings(config)?;
        let tokens = self.tokens(config)?;
        tokens.require_one(self.credentials.place())?;
        tokens.require_guest_password(config)?;
        let outside = Arc::clone(&self.outside);
        let probe = UsageProbe::new();
        Ok(Parts {
            host: self.outside.host_runtime(settings.host_sandbox()),
            settings,
            apple: self.outside.apple_runtime(config),
            hyperv: self.hyperv(Some(config)),
            tart: self.outside.tart_runtime(config).map(|vms| -> Arc<dyn Runtime> { vms }),
            runtime: self
                .outside
                .runtime(&docker, u32::try_from(config.reserve.disk_gb).unwrap_or(u32::MAX)),
            connector: self.outside.connector(Arc::new(tokens))?,
            os: Arc::clone(&self.os),
            clock: Arc::clone(&self.clock),
            log: self.log.clone(),
            redactor: Arc::clone(&self.redactor),
            naming: self.naming.clone(),
            state_directory: self.paths.state(),
            ledger: Arc::clone(&self.ledger),
            eta_file: self.paths.support().join("eta.sqlite"),
            free_disk_gb: Arc::new(move || outside.free_disk_gb()),
            host_usage: Arc::new(move || probe.sample()),
            run_stamp: self.run_stamp(),
            timings: self.timings,
            healing: self.healing(config),
            images: Arc::new(Images::new(self, Some(config.clone()), &docker)),
        })
    }

    /// What `config` asks of the engine on this machine, which has `host`.
    pub(crate) fn fleet_settings(&self, config: &Config, host: &HostResources) -> Result<Settings, Unsupported> {
        Settings::new(config, host).map(|settings| settings.serving(self.pairings.clone()))
    }

    /// What `config` asks of the engine, and its Docker. A Mac that only runs Apple containers still has the usual one:
    /// an earlier config may have left some in it.
    fn settings(&self, config: &Config) -> Result<(Settings, Docker), SetupError> {
        if config.accounts.is_empty() {
            return Err(SetupError::NoAccount);
        }
        let host = self.outside.resources();
        let settings = self.fleet_settings(config, &host)?;
        let usual = Docker::new(LINUX_IMAGE.to_owned(), LinuxPlatform::native(host.arch));
        Ok((settings, config.docker.clone().unwrap_or(usual)))
    }

    /// Why the config file as it is now is of no use to an engine, if it is not. Asks nothing about tokens.
    pub(crate) fn file_problem(&self) -> Option<String> {
        let text = self.config_bytes().and_then(|bytes| self.config_text(bytes));
        let loaded = text.and_then(|text| self.load(&text).map_err(SetupError::from));
        let usable = loaded.and_then(|loaded| self.settings(&loaded.config).map(drop));
        usable.err().map(|error| error.to_string())
    }

    /// The stored tokens of the accounts in `config`.
    pub(crate) fn tokens(&self, config: &Config) -> Result<Tokens, CredentialError> {
        let store = credentials::open(self.credentials.clone());
        store.map(|store| Tokens::of_store(store, config.accounts.clone()))
    }

    /// Reads the token of a webhook, from the store as it is then.
    pub(crate) fn alert_tokens(&self) -> Arc<ReadToken> {
        let settings = self.credentials.clone();
        Arc::new(move |name| alert_token(settings.clone(), name))
    }

    /// Remembers whether the fleet runs.
    pub(crate) fn run_stamp(&self) -> RunStamp {
        RunStamp::new(
            self.paths.support(),
            self.boot_id.clone(),
            Arc::clone(&self.os),
            self.log.clone(),
        )
    }
}

/// `bytes` of the config file `path` as text.
fn text_of(path: PathBuf, bytes: Vec<u8>) -> Result<String, SetupError> {
    String::from_utf8(bytes).map_err(|source| SetupError::NotText { path, source })
}

/// The stored token `name` of `headers_keychain:`, or why it cannot be read.
fn alert_token(settings: credentials::Settings, name: &str) -> Result<Option<Secret<String>>, String> {
    stored(settings, &credentials::Account::alerts(name))
}

/// What is stored for `account`, or why it cannot be read.
pub(crate) fn stored(
    settings: credentials::Settings,
    account: &credentials::Account,
) -> Result<Option<Secret<String>>, String> {
    let redactor = Arc::clone(&settings.redactor);
    let store = credentials::open(settings);
    let token = store.and_then(|store| store.get(account));
    token.map_err(|error| redactor.redact(&error.to_string()))
}

type ReadAccountToken = dyn Fn(&credentials::Account) -> Result<Option<Secret<String>>, CredentialError> + Send + Sync;

type WriteAccountToken = dyn Fn(&credentials::Account, &Secret<String>) -> Result<(), CredentialError> + Send + Sync;

/// The stored tokens, by account.
pub(crate) struct Tokens {
    read: Box<ReadAccountToken>,
    write: Box<WriteAccountToken>,
    accounts: Vec<Account>,
}

impl Tokens {
    fn of_store(store: Arc<dyn CredentialStore>, accounts: Vec<Account>) -> Self {
        let written = Arc::clone(&store);
        Self {
            read: Box::new(move |account| store.get(account)),
            write: Box::new(move |account, token| written.set(account, token)),
            accounts,
        }
    }

    fn of(&self, account: &Account) -> Result<Option<Secret<String>>, CredentialError> {
        self.token(account.forge, &account.name)
    }

    /// Checks that some account has a token. A token that cannot be read only counts when no other one can.
    fn require_one(&self, place: &'static str) -> Result<(), SetupError> {
        let mut unreadable = None;
        for account in &self.accounts {
            match self.of(account) {
                Ok(Some(_)) => return Ok(()),
                Ok(None) => {}
                Err(error) => unreadable = unreadable.or(Some(error)),
            }
        }
        Err(unreadable.map_or(SetupError::NoToken(place), SetupError::from))
    }
}

impl TokenSource for Tokens {
    fn token(&self, forge: ForgeId, name: &AccountName) -> Result<Option<Secret<String>>, CredentialError> {
        (self.read)(&credentials::Account::forge(forge, name))
    }

    fn replace(&self, forge: ForgeId, name: &AccountName, token: &Secret<String>) -> Result<(), CredentialError> {
        (self.write)(&credentials::Account::forge(forge, name), token)
    }
}

#[cfg(test)]
mod tests {
    use kinhin_core::clock::SystemClock;
    use kinhin_core::credentials::{Environment, StoreError};
    use kinhin_core::log::LogOptions;
    use kinhin_core::os::SystemOs;
    use kinhin_core::paths::Platform;
    use kinhin_domain::HostOs;

    use super::*;

    fn account(name: &str) -> Account {
        Account {
            name: AccountName::new(name).unwrap(),
            forge: ForgeId::Gitea,
            scope: "acme/api".to_owned(),
            instance: None,
            labels: None,
            allow_insecure_http: false,
            scale_set: None,
            isolation: None,
        }
    }

    /// A store that keeps nothing.
    fn unwritable(_: &credentials::Account, _: &Secret<String>) -> Result<(), CredentialError> {
        let platform = Platform::MacOs;
        Err(StoreError::Unavailable { platform }.into())
    }

    /// `stored` has a token, `empty` none, and that of `locked` cannot be read.
    fn tokens(accounts: &[&str]) -> Tokens {
        let named = |name| credentials::Account::forge(ForgeId::Gitea, &account(name).name);
        let (stored, locked) = (named("stored"), named("locked"));
        Tokens {
            read: Box::new(move |asked| {
                if *asked == locked {
                    let platform = Platform::MacOs;
                    return Err(StoreError::Unavailable { platform }.into());
                }
                Ok((*asked == stored).then(|| Secret::new("a-token".to_owned())))
            }),
            write: Box::new(unwritable),
            accounts: accounts.iter().copied().map(account).collect(),
        }
    }

    #[test]
    fn a_webhook_token_that_cannot_be_read_says_why() {
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let (clock, sink) = (Arc::new(SystemClock::new()), Box::new(std::io::sink()));
        let (log, _writer) = Log::new(LogOptions::default(), Arc::clone(&redactor), clock, sink);
        // The Keychain of a Mac, which this build cannot open or does not have.
        let mut settings = credentials::Settings {
            session: credentials::SessionTokens::default(),
            os: Arc::new(SystemOs),
            log,
            redactor,
            platform: Platform::MacOs,
            support: PathBuf::new(),
            environment: Environment::default(),
        };
        let why = alert_token(settings.clone(), "ops").unwrap_err();
        assert!(why.contains("cannot keep tokens"), "{why}");
        settings.environment = Environment::from_iter([("KINHIN_TOKEN_STORE", "env")]);
        assert_eq!(alert_token(settings.clone(), "ops"), Ok(None));

        // What an account gets in place of its token is there at once.
        let tokens = Tokens::of_store(credentials::open(settings).unwrap(), Vec::new());
        let (forge, name) = (ForgeId::KinhinRelay, account("relay").name);
        assert!(tokens.token(forge, &name).unwrap().is_none());
        tokens
            .replace(forge, &name, &Secret::new("another".to_owned()))
            .unwrap();
        assert_eq!(tokens.token(forge, &name).unwrap().unwrap().expose(), "another");
    }

    #[test]
    fn every_reason_has_its_kind() {
        let path = || PathBuf::from("config.yaml");
        let not_text = || String::from_utf8(vec![0xff]).unwrap_err();
        let nothing_there = || std::io::Error::from(std::io::ErrorKind::PermissionDenied);
        let unavailable = StoreError::Unavailable {
            platform: Platform::MacOs,
        };
        for (error, problem) in [
            (SetupError::NoConfig(path()), SetupProblem::ConfigMissing),
            (SetupError::NoAccount, SetupProblem::NoAccounts),
            (
                SetupError::Unreadable {
                    path: path(),
                    source: nothing_there().into(),
                },
                SetupProblem::ConfigInvalid,
            ),
            (
                SetupError::NotText {
                    path: path(),
                    source: not_text(),
                },
                SetupProblem::ConfigInvalid,
            ),
            (
                ConfigError::Invalid("no".to_owned()).into(),
                SetupProblem::ConfigInvalid,
            ),
            (Unsupported(Vec::new()).into(), SetupProblem::Unsupported),
            (SetupError::NoToken("the token file"), SetupProblem::NoToken),
            (SetupError::NoGuestPassword, SetupProblem::Other),
            (CredentialError::from(unavailable).into(), SetupProblem::Other),
        ] {
            let gap = Gap::from(&error);
            assert_eq!((gap.problem, gap.reason), (problem, error.to_string()));
        }
    }

    /// `ConfigLoader.engineToken`
    #[test]
    fn one_token_is_enough() {
        let nothing = "no account has a token in the token file";
        let cases: [(&[&str], Result<(), &str>); 5] = [
            (&["stored"], Ok(())),
            (&["empty", "locked", "stored"], Ok(())),
            (&["empty"], Err(nothing)),
            (&["empty", "locked"], Err("cannot keep tokens")),
            (&["locked", "empty"], Err("cannot keep tokens")),
        ];
        for (accounts, expected) in cases {
            let found = tokens(accounts).require_one("the token file");
            let found = found.map_err(|error| error.to_string());
            let is_expected = match (&found, expected) {
                (Err(text), Err(part)) => text.contains(part),
                _ => found.is_ok() && expected.is_ok(),
            };
            assert!(is_expected, "{accounts:?}: {found:?}");
        }
    }

    #[test]
    fn the_password_of_the_vms_is_only_needed_with_vms() {
        let platform = Platform::MacOs;
        let locked = Tokens {
            read: Box::new(move |_| Err(StoreError::Unavailable { platform }.into())),
            write: Box::new(unwritable),
            accounts: Vec::new(),
        };
        let hyperv = "hyperv: {image: 'C:\\base.vhdx'}";
        let config = |more| crate::doctor::tests::config_with(HostOs::Windows, "", more);
        let error = locked.require_guest_password(&config(hyperv)).unwrap_err();
        assert!(error.to_string().contains("cannot keep tokens"), "{error}");
        locked.require_guest_password(&config("docker: {image: ci}")).unwrap();
    }

    #[test]
    fn a_token_that_cannot_be_read_is_not_a_missing_one() {
        let tokens = tokens(&["stored", "empty", "locked"]);
        let token = |name| tokens.token(ForgeId::Gitea, &account(name).name);
        assert_eq!(token("stored").unwrap().unwrap().expose(), "a-token");
        assert!(token("empty").unwrap().is_none());
        // An account of another forge has a token of its own.
        let other = tokens.token(ForgeId::Forgejo, &account("stored").name);
        assert!(other.unwrap().is_none());
        // An image without its agent would be of no use.
        assert!(tokens.forges().is_err());
        assert_eq!(
            self::tokens(&["stored", "empty"]).forges().unwrap(),
            [ForgeId::Gitea].into()
        );
        let replaced = tokens.replace(
            ForgeId::Gitea,
            &account("stored").name,
            &Secret::new("another".to_owned()),
        );
        assert!(replaced.unwrap_err().to_string().contains("cannot keep tokens"));
        assert!(token("locked").unwrap_err().to_string().contains("cannot keep tokens"));
    }
}
