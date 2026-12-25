//! Where kinhin keeps its tokens. Ported from `KeychainTokenStore`, `TokenFile`, `TokenKeySeal` and `TokenEncryption`.
//!
//! [`open`] picks the store of this host: on Linux a file that only its owner can read, encrypted when there is a key
//! ([`encryption`]), on Windows the Windows Credential Manager, on macOS the login keychain. A debug build with
//! `KINHIN_TOKEN_STORE=env` reads tokens from the environment instead and keeps nothing.
//!
//! **A debug build has no code that opens kinhin's own entries in the Keychain.** So no test, and no daemon that someone
//! tries out, can read or remove the tokens of the kinhin that is installed on the same Mac.
//!
//! Every call is synchronous and can wait: for the disk, for another process that holds the lock, or up to 20 seconds
//! for `systemd-creds`. On the async runtime, call it in `spawn_blocking`.
//!
//! The store registers every token and key that it reads or saves with the log redactor, so no caller can forget.

mod account;
#[cfg(unix)]
pub mod encryption;
#[cfg(unix)]
mod envelope;
mod environment;
mod error;
#[cfg(unix)]
mod file_store;
#[cfg(unix)]
mod key;
#[cfg(unix)]
mod key_seal;
#[cfg(target_os = "macos")]
mod keychain_store;
mod keyring_store;
mod session_store;
#[cfg(unix)]
mod token_file;

pub use account::Account;
pub use environment::Environment;
pub use error::{CredentialError, StoreError};
#[cfg(target_os = "macos")]
pub use keychain_store::login_keychain;
#[cfg(windows)]
pub use keyring_store::credential_manager;

use std::path::PathBuf;
use std::sync::Arc;

use kinhin_domain::Secret;

use crate::log::Log;
use crate::os::Os;
use crate::paths::Platform;
use crate::redact::LogRedactor;
use keyring_store::KeyringStore;
use session_store::SessionStore;
pub use session_store::SessionTokens;

/// Turns the environment into the store when its value is `env`. Debug builds only.
const MODE_VARIABLE: &str = "KINHIN_TOKEN_STORE";
/// What kinhin's tokens are stored under.
const SERVICE: &str = "com.kinhin.runner";

/// Keeps tokens. [`open`] makes one.
pub trait CredentialStore: Send + Sync {
    /// The token of `account`, or `None` when none is stored.
    ///
    /// # Errors
    /// [`CredentialError::Unreadable`] when there may be one but it cannot be read. That is never `None`, so nobody is
    /// asked again for a token they already saved.
    fn get(&self, account: &Account) -> Result<Option<Secret<String>>, CredentialError>;

    /// Stores `token` for `account`, replacing the one that is there.
    ///
    /// # Errors
    /// When it was not stored. What was stored before is then unchanged.
    fn set(&self, account: &Account, token: &Secret<String>) -> Result<(), CredentialError>;

    /// Removes the token of `account`. Without one this does nothing.
    ///
    /// # Errors
    /// When it may still be there.
    fn delete(&self, account: &Account) -> Result<(), CredentialError>;

    /// The [`Account::key`] of every stored token, sorted.
    ///
    /// # Errors
    /// When the store cannot be read.
    fn list(&self) -> Result<Vec<String>, CredentialError>;

    /// Reads every stored token, where the system can ask the user for access also with that question, and reports which
    /// ones are readable. Changes no token. Empty when there is nothing to check.
    ///
    /// # Errors
    /// When the store cannot be listed.
    fn repair(&self) -> Result<Vec<Repaired>, CredentialError>;

    /// What [`repair`](Self::repair) reports when the system must not ask the user: whether a daemon can read the tokens.
    ///
    /// # Errors
    /// When the store cannot be listed.
    fn verify(&self) -> Result<Vec<Repaired>, CredentialError> {
        // Only macOS asks.
        self.repair()
    }

    /// Removes every token, for a reset, and returns what was removed. A token that was still under kinhin's former name
    /// is called `legacy:<key>`.
    ///
    /// # Errors
    /// When some may still be there.
    fn delete_all(&self) -> Result<Vec<String>, CredentialError>;

    /// Where a token that was just saved is, for a sentence: "token stored in …".
    fn saved_place(&self) -> &'static str;
}

/// One stored token in the result of [`CredentialStore::repair`].
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Repaired {
    /// Its [`Account::key`].
    pub account: String,
    /// Whether it is still stored under kinhin's former name.
    pub is_legacy: bool,
    /// Whether it can be read.
    pub is_readable: bool,
}

impl Repaired {
    /// What the user sees: the account, or `legacy:<account>`.
    #[must_use]
    pub fn label(&self) -> String {
        if self.is_legacy {
            legacy_label(&self.account)
        } else {
            self.account.clone()
        }
    }
}

fn legacy_label(account: &str) -> String {
    format!("legacy:{account}")
}

/// What a store works with.
#[derive(Clone)]
pub struct Settings {
    /// The machine.
    pub os: Arc<dyn Os>,
    /// Gets what goes wrong without stopping a call.
    pub log: Log,
    /// Learns every token and key.
    pub redactor: Arc<LogRedactor>,
    /// Decides which store it is.
    pub platform: Platform,
    /// The support directory ([`Paths::support`](crate::paths::Paths::support)), which holds the token file.
    pub support: PathBuf,
    /// The environment of the process.
    pub environment: Environment,
    /// What is saved while the environment is the store. Copies of these settings share it.
    pub session: SessionTokens,
}

impl Settings {
    /// Whether the environment is the store. That one keeps nothing longer than this program runs.
    #[must_use]
    pub fn uses_environment(&self) -> bool {
        is_environment_mode(cfg!(debug_assertions), &self.environment)
    }

    /// What messages call the place where [`open`] looks for tokens, as [`place`] does.
    #[must_use]
    pub fn place(&self) -> &'static str {
        if self.uses_environment() {
            "the environment"
        } else {
            place(self.platform)
        }
    }

    /// What messages call one entry of it, as [`item_noun`] does.
    #[must_use]
    pub fn item_noun(&self) -> &'static str {
        if self.uses_environment() {
            "environment variable"
        } else {
            item_noun(self.platform)
        }
    }
}

fn is_environment_mode(is_debug_build: bool, environment: &Environment) -> bool {
    is_debug_build && environment.value(MODE_VARIABLE).is_some_and(|value| value == "env")
}

/// The store of this host.
///
/// # Errors
/// [`StoreError::Unavailable`] for a debug build on macOS, and for a platform that is not this host's, unless the environment is the store.
pub fn open(settings: Settings) -> Result<Arc<dyn CredentialStore>, CredentialError> {
    if settings.uses_environment() {
        return Ok(Arc::new(SessionStore::new(settings)));
    }
    match settings.platform {
        #[cfg(unix)]
        Platform::Linux => Ok(Arc::new(file_store::FileStore::new(settings))),
        #[cfg(windows)]
        Platform::Windows => credential_manager()
            .map(|keyring| open_keyring(settings, keyring, SERVICE))
            .map_err(CredentialError::from),
        #[cfg(all(target_os = "macos", not(debug_assertions)))]
        Platform::MacOs => login_keychain()
            .map(|keyring| open_keychain(settings, keyring, SERVICE, "com.orchard.runner"))
            .map_err(CredentialError::from),
        platform => Err(StoreError::Unavailable { platform }.into()),
    }
}

/// The store of Windows over `keyring`, for the entries of `service`. [`open`] uses it with the Windows Credential
/// Manager. A test brings a stand-in, or a service of its own so that it never touches kinhin's entries.
#[must_use]
pub fn open_keyring(
    settings: Settings,
    keyring: Arc<keyring_core::CredentialStore>,
    service: &str,
) -> Arc<dyn CredentialStore> {
    Arc::new(KeyringStore::new(settings, keyring, service))
}

/// The store of macOS over `keyring`, for the entries of `service` and those that a build from before kinhin had its name
/// left under `legacy_service`. [`open`] uses it with the login keychain in a release build. A test brings services of its
/// own.
#[cfg(target_os = "macos")]
#[must_use]
pub fn open_keychain(
    settings: Settings,
    keyring: Arc<keyring_core::CredentialStore>,
    service: &str,
    legacy_service: &str,
) -> Arc<dyn CredentialStore> {
    Arc::new(keychain_store::KeychainStore::new(
        settings,
        keyring,
        service,
        legacy_service,
    ))
}

/// What messages call the place tokens are kept: "stored in the token file".
#[must_use]
pub const fn place(platform: Platform) -> &'static str {
    match platform {
        Platform::MacOs => "the Keychain",
        Platform::Linux => "the token file",
        Platform::Windows => "the Windows Credential Manager",
    }
}

/// What the texts that come from Swift call that place: they name the Keychain on Linux too. Swift has none for Windows.
const fn place_in_ported_text(platform: Platform) -> &'static str {
    match platform {
        Platform::MacOs | Platform::Linux => "the Keychain",
        Platform::Windows => place(platform),
    }
}

/// What messages call one entry of the store: "no stored item 'x'".
#[must_use]
pub const fn item_noun(platform: Platform) -> &'static str {
    match platform {
        Platform::MacOs => "Keychain item",
        Platform::Linux | Platform::Windows => "stored item",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // TokenStoreEnvTests.testOnlyTheExactEnvValueTurnsTheEnvironmentOn, and the release half of `mode`.
    #[test]
    fn only_a_debug_build_with_the_exact_value_uses_the_environment() {
        let with = |value: &str| Environment::from_iter([(MODE_VARIABLE, value)]);
        assert!(!is_environment_mode(true, &Environment::default()));
        for value in ["keychain", "", "ENV", "true", "1", "env "] {
            assert!(!is_environment_mode(true, &with(value)), "{value:?}");
        }
        assert!(is_environment_mode(true, &with("env")));
        assert!(!is_environment_mode(false, &with("env")));
    }
}
