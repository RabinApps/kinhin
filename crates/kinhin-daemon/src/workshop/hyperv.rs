//! The Hyper-V VMs of a config, for the engine and the doctor. They are only there on Windows.
//!
//! As with Tart, the system comes as a value, so that the tests on every system see what a Windows PC does.

use std::io;
use std::path::PathBuf;
use std::sync::Arc;

use kinhin_config::{Config, HyperV};
use kinhin_core::credentials::{self, Account};
use kinhin_core::os::Os;
use kinhin_domain::{CategorizedError, ErrorCategory, HostOs, Runtime, RuntimeError, RuntimeHealth, Secret};
use kinhin_runtimes::{GuestAccount, GuestPassword, HyperVMachines, HyperVSettings, NewDisk};
use kinhin_schema::SecretText;
use thiserror::Error;
use tokio::task::spawn_blocking;
use tokio_util::sync::CancellationToken;

use super::machine::size;
use super::{SetupError, ThisMachine, Tokens, Workshop, stored};
use crate::Refusal;

impl ThisMachine {
    /// The VMs that `config` describes, on a machine with `os`. Without a `hyperv:` in it, those that an earlier config left.
    #[must_use]
    pub fn hyperv_on(
        &self,
        os: HostOs,
        config: Option<&Config>,
        password: Arc<GuestPassword>,
    ) -> Option<Arc<dyn Runtime>> {
        if os != HostOs::Windows {
            return None;
        }
        let section = config.and_then(|config| config.hyperv.clone());
        // Whoever never had a VM needs no PowerShell to look for them.
        let section = section.or_else(|| {
            let has_had = self.os.metadata(&self.hyperv_folder()).is_ok();
            has_had.then(|| HyperV::new(String::new()))
        })?;
        Some(Arc::new(self.hyperv_machines(section, password)))
    }

    /// Where the VMs are.
    fn hyperv_folder(&self) -> PathBuf {
        self.support.join("hyperv")
    }

    pub(super) fn hyperv_machines(&self, section: HyperV, password: Arc<GuestPassword>) -> HyperVMachines {
        let guest = GuestAccount {
            user: section.user,
            password,
        };
        let settings = HyperVSettings {
            cpus: size(section.cpus),
            memory_gb: size(section.memory_gb),
            switch: section.switch,
            ..HyperVSettings::new(PathBuf::from(section.image), self.hyperv_folder(), guest)
        };
        HyperVMachines::new(settings, self.naming.clone(), self.host(), self.services())
    }
}

/// Why there is no new base disk.
#[derive(Debug, Error)]
pub enum DiskError {
    /// The config or the store of the passwords is in the way.
    #[error(transparent)]
    Setup(#[from] SetupError),
    /// A step failed.
    #[error(transparent)]
    Runtime(#[from] RuntimeError),
    /// Windows 10 and 11 keep this account locked.
    #[error("hyperv.user is Administrator, which Windows locks: give another name to the account that the disk gets")]
    Locked,
    /// There is no new password.
    #[error("no password for the disk could be made: {0}")]
    Random(io::Error),
}

impl CategorizedError for DiskError {
    fn category(&self) -> ErrorCategory {
        match self {
            Self::Setup(error) => error.category(),
            Self::Runtime(error) => error.category(),
            Self::Locked => ErrorCategory::Config,
            Self::Random(_) => ErrorCategory::Other,
        }
    }
}

/// A password that nobody guesses and that Windows takes, which wants several kinds of characters.
fn new_password(os: &dyn Os) -> io::Result<Secret<String>> {
    const LETTERS: &str = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_";
    let mut random = [0; 24];
    os.random(&mut random)?;
    // There are 64 of them, so each is as likely as the others.
    let letters = random
        .iter()
        .filter_map(|byte| LETTERS.chars().nth(usize::from(byte % 64)));
    Ok(Secret::new(letters.chain("-aA1".chars()).collect()))
}

impl Tokens {
    /// Checks that the password for the VMs of `config` is there, if it uses any.
    pub(super) fn require_guest_password(&self, config: &Config) -> Result<(), SetupError> {
        if config.enabled_hyperv().is_none() {
            return Ok(());
        }
        let password = (self.read)(&Account::hyperv())?;
        password.map(drop).ok_or(SetupError::NoGuestPassword)
    }
}

impl Workshop {
    /// Reads the password of the Windows in the VMs, from the store as it is then.
    pub(crate) fn guest_password(&self) -> Arc<GuestPassword> {
        let settings = self.credentials.clone();
        Arc::new(move || stored(settings.clone(), &Account::hyperv()))
    }

    /// The VMs of `config`, or those that an earlier config left.
    pub(crate) fn hyperv(&self, config: Option<&Config>) -> Option<Arc<dyn Runtime>> {
        self.outside.hyperv_runtime(config, self.guest_password())
    }

    /// Whether they work. `None` when `config` does not use them.
    pub(crate) async fn hyperv_health(&self, config: Option<&Config>) -> Option<RuntimeHealth> {
        let used = config.filter(|config| config.enabled_hyperv().is_some())?;
        Some(self.hyperv(Some(used))?.health().await)
    }

    /// Makes the base disk `target` as `disk` says, for the `hyperv:` of the config or the usual one, which it returns with
    /// the new disk in it. The account in it gets the stored password, or a new one that is stored then: with one password
    /// for all base disks, a fleet goes on with the old one until its config names the new one.
    ///
    /// # Errors
    /// When the config is wrong, no password can be stored, or the disk cannot be made.
    pub async fn make_hyperv_disk(
        &self,
        target: String,
        disk: &NewDisk,
        cancel: &CancellationToken,
    ) -> Result<HyperV, DiskError> {
        let workshop = self.clone();
        let section = spawn_blocking(move || workshop.prepare_guest()).await;
        let section = section.map_err(SetupError::from).map_err(DiskError::from);
        let section = HyperV {
            image: target,
            ..section.flatten()?
        };
        let (password, now) = (self.guest_password(), self.clock.wall().into());
        let made = self.outside.make_hyperv_disk(&section, password, disk, now, cancel);
        made.await?;
        Ok(section)
    }

    /// The `hyperv:` of the config, or the usual one. Stores a password for its account unless there is one.
    fn prepare_guest(&self) -> Result<HyperV, DiskError> {
        let config = match self.config() {
            Err(SetupError::NoConfig(_)) => None,
            config => config?.hyperv,
        };
        let section = config.unwrap_or_else(|| HyperV::new(String::new()));
        if section.user.eq_ignore_ascii_case("administrator") {
            return Err(DiskError::Locked);
        }
        let password = new_password(&*self.os).map_err(DiskError::Random)?;
        let account = Account::hyperv();
        let store = credentials::open(self.credentials.clone());
        let kept = store.and_then(|store| {
            let found = store.get(&account);
            found.and_then(|found| found.map_or_else(|| store.set(&account, &password), |_| Ok(())))
        });
        kept.map_err(SetupError::from)?;
        Ok(section)
    }

    /// Stores the password of the Windows in the Hyper-V VMs, and returns where it is, as messages call the place. The VMs
    /// of a fleet that runs use it from their next script on.
    ///
    /// # Errors
    /// When it cannot be a password, or was not stored.
    pub async fn store_guest_password(&self, password: &SecretText) -> Result<&'static str, Refusal> {
        // Unlike a token it can have spaces, also at its ends.
        let password = password.expose();
        if password.is_empty() || password.contains(char::is_control) {
            return Err(Refusal::new(
                "a password has at least one character, and no line breaks",
            ));
        }
        let password = Secret::new(password.to_owned());
        let save = move |workshop: &Self| {
            workshop.with_store(|store| store.set(&Account::hyperv(), &password).map(|()| store.saved_place()))
        };
        self.away(save).await.flatten()
    }
}
