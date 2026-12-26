//! The Hyper-V VMs of a config, for the engine and the doctor. They are only there on Windows.
//!
//! As with Tart, the system comes as a value, so that the tests on every system see what a Windows PC does.

use std::path::PathBuf;
use std::sync::Arc;

use kinhin_config::{Config, HyperV};
use kinhin_core::credentials::Account;
use kinhin_domain::{HostOs, Runtime, RuntimeHealth, Secret};
use kinhin_runtimes::{GuestAccount, GuestPassword, HyperVMachines, HyperVSettings};
use kinhin_schema::SecretText;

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
        let machines = self.support.join("hyperv");
        let section = config.and_then(|config| config.hyperv.clone());
        // Whoever never had a VM needs no PowerShell to look for them.
        let section = section.or_else(|| {
            let has_had = self.os.metadata(&machines).is_ok();
            has_had.then(|| HyperV::new(String::new()))
        })?;
        let guest = GuestAccount {
            user: section.user,
            password,
        };
        let settings = HyperVSettings {
            cpus: size(section.cpus),
            memory_gb: size(section.memory_gb),
            switch: section.switch,
            ..HyperVSettings::new(PathBuf::from(section.image), machines, guest)
        };
        let naming = self.naming.clone();
        Some(Arc::new(HyperVMachines::new(
            settings,
            naming,
            self.host(),
            self.services(),
        )))
    }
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
