//! From the config file to the parts of an engine. `ConfigLoader.load`, `ConfigLoader.engineToken` and
//! `FleetEngine.production`.

mod config_file;
mod docker;
mod machine;
mod secrets;

use std::path::PathBuf;
use std::sync::Arc;

use async_trait::async_trait;
use kinhin_config::{Account, Config, ConfigError, Docker, Facts, Loaded, Machine, load};
use kinhin_core::clock::Clock;
use kinhin_core::credentials::{self, CredentialError};
use kinhin_core::host::{self, HostResources};
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::paths::{Paths, Platform};
use kinhin_core::redact::LogRedactor;
use kinhin_core::state_file::read_bounded;
use kinhin_domain::{
    AccountName, CategorizedError, ErrorCategory, ForgeId, HostSandboxMode, InstanceNaming, Runtime, Secret,
};
use kinhin_fleet::{
    ConnectError, Engine, EngineError, ForgeConnector, Parts, RunStamp, Settings, Timings, TokenSource, Unsupported,
};
use tokio::task::{JoinError, spawn_blocking};

pub use docker::{DockerFindings, ImageFound};
pub use machine::ThisMachine;

/// The largest config file that is read. A real one has a few kilobytes.
const MAX_CONFIG_BYTES: u64 = 4 * 1024 * 1024;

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

impl CategorizedError for SetupError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::NoConfig(_)
            | Self::Unreadable { .. }
            | Self::NotText { .. }
            | Self::Invalid(_)
            | Self::Unsupported(_)
            | Self::NoAccount => ErrorCategory::Config,
            Self::NoToken(_) => ErrorCategory::Auth,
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

    /// Runs the containers `docker` describes.
    fn runtime(&self, docker: &Docker) -> Arc<dyn Runtime>;

    /// Runs jobs on the machine itself. `sandbox` says what to do about routes that ask for isolation.
    fn host_runtime(&self, sandbox: HostSandboxMode) -> Arc<dyn Runtime>;

    /// Looks at Docker for the doctor: with `docker`, also whether it can run the containers it describes.
    async fn examine_docker(&self, docker: Option<&Docker>) -> DockerFindings;

    /// Whether what runs jobs on the machine itself is installed, or why nobody can tell.
    async fn has_host_agent(&self) -> Result<bool, String>;

    /// Installs it. Returns its version, or why it is not there. Only called when there is none.
    async fn install_host_agent(&self) -> Result<String, String>;

    /// Reaches the forges of the accounts whose tokens `tokens` has.
    ///
    /// # Errors
    /// When this machine cannot reach any.
    fn connector(&self, tokens: Arc<dyn TokenSource>) -> Result<Arc<dyn ForgeConnector>, ConnectError>;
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
    /// The date.
    pub clock: Arc<dyn Clock>,
    /// The log of the process.
    pub log: Log,
    /// Masks credentials.
    pub redactor: Arc<LogRedactor>,
    /// How instances are named.
    pub naming: InstanceNaming,
    /// Where the tokens are. Opened anew for each engine, so that a store that did not work once is tried again.
    pub credentials: credentials::Settings,
    /// Docker and the forges.
    pub outside: Arc<dyn Outside>,
    /// This boot ([`host::boot_id`]).
    pub boot_id: Option<String>,
    /// How long the engine waits for what.
    pub timings: Timings,
}

impl Workshop {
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
        let facts = Facts {
            host: host::facts(),
            naming: &self.naming,
            home: &self.home.to_string_lossy(),
            support_directory: &self.paths.support().to_string_lossy(),
            // Only `tasks:` uses it, which this engine refuses.
            time_zone: "UTC",
            probe: &Machine,
        };
        load(text, &facts)
    }

    /// What the config file holds.
    pub(crate) fn config_bytes(&self) -> Result<Vec<u8>, SetupError> {
        let path = self.paths.config();
        read_bounded(&*self.os, &path, MAX_CONFIG_BYTES).map_err(|source| match source {
            kinhin_core::Error::Os(error) if error.kind() == std::io::ErrorKind::NotFound => SetupError::NoConfig(path),
            source => SetupError::Unreadable { path, source },
        })
    }

    /// `bytes` of the config file as text.
    pub(crate) fn config_text(&self, bytes: Vec<u8>) -> Result<String, SetupError> {
        let path = self.paths.config();
        String::from_utf8(bytes).map_err(|source| SetupError::NotText { path, source })
    }

    /// The parts of an engine for `config`. At least one of its accounts has a token.
    fn parts(&self, config: &Config) -> Result<Parts, SetupError> {
        if config.accounts.is_empty() {
            return Err(SetupError::NoAccount);
        }
        let (settings, docker) = match (Settings::new(config, &self.outside.resources()), &config.docker) {
            (Ok(settings), Some(docker)) => (settings, docker),
            (refused, _) => {
                let no_docker = Unsupported(vec!["a fleet without docker:".to_owned()]);
                return Err(refused.err().unwrap_or(no_docker).into());
            }
        };
        let tokens = self.tokens(config)?;
        tokens.require_one(self.credentials.platform)?;
        let outside = Arc::clone(&self.outside);
        Ok(Parts {
            host: self.outside.host_runtime(settings.host_sandbox()),
            settings,
            runtime: self.outside.runtime(docker),
            connector: self.outside.connector(Arc::new(tokens))?,
            os: Arc::clone(&self.os),
            clock: Arc::clone(&self.clock),
            log: self.log.clone(),
            redactor: Arc::clone(&self.redactor),
            naming: self.naming.clone(),
            state_directory: self.paths.state(),
            free_disk_gb: Arc::new(move || outside.free_disk_gb()),
            run_stamp: self.run_stamp(),
            timings: self.timings,
            healing: self.healing(config),
        })
    }

    /// The stored tokens of the accounts in `config`.
    pub(crate) fn tokens(&self, config: &Config) -> Result<Tokens, CredentialError> {
        let store = credentials::open(self.credentials.clone())?;
        Ok(Tokens {
            read: Box::new(move |account| store.get(account)),
            accounts: config.accounts.clone(),
        })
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

type ReadToken = dyn Fn(&credentials::Account) -> Result<Option<Secret<String>>, CredentialError> + Send + Sync;

/// The stored tokens, by account.
pub(crate) struct Tokens {
    read: Box<ReadToken>,
    accounts: Vec<Account>,
}

impl Tokens {
    fn of(&self, account: &Account) -> Result<Option<Secret<String>>, CredentialError> {
        self.token(account.forge, &account.name)
    }

    /// Checks that some account has a token. A token that cannot be read only counts when no other one can.
    fn require_one(&self, platform: Platform) -> Result<(), SetupError> {
        let mut unreadable = None;
        for account in &self.accounts {
            match self.of(account) {
                Ok(Some(_)) => return Ok(()),
                Ok(None) => {}
                Err(error) => unreadable = unreadable.or(Some(error)),
            }
        }
        Err(unreadable.map_or(SetupError::NoToken(credentials::place(platform)), SetupError::from))
    }
}

impl TokenSource for Tokens {
    fn token(&self, forge: ForgeId, name: &AccountName) -> Result<Option<Secret<String>>, CredentialError> {
        (self.read)(&credentials::Account::forge(forge, name))
    }
}

#[cfg(test)]
mod tests {
    use kinhin_core::credentials::StoreError;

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
            accounts: accounts.iter().copied().map(account).collect(),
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
            let found = tokens(accounts).require_one(Platform::Linux);
            let found = found.map_err(|error| error.to_string());
            let is_expected = match (&found, expected) {
                (Err(text), Err(part)) => text.contains(part),
                _ => found.is_ok() && expected.is_ok(),
            };
            assert!(is_expected, "{accounts:?}: {found:?}");
        }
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
        assert!(token("locked").unwrap_err().to_string().contains("cannot keep tokens"));
    }
}
