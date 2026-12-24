//! The store of Windows: the Windows Credential Manager, with one entry per token.
//!
//! It was chosen over a file sealed with DPAPI because a maintained and widely used crate gives it a safe interface, and
//! the safe crates for DPAPI have few users. Windows also keeps the entries of each user apart and replaces one at a
//! time, so kinhin needs no file and no lock.
//!
//! Limits: a token has at most 2,560 bytes, and Windows opens the store only for a session with the user's logon. A
//! task or service must therefore log on with the user's password, or run while the user is signed in.
//!
//! Everything here works on the interface of `keyring-core`, so that tests on any system can bring a stand-in. Only
//! [`credential_manager`] is about Windows.

use std::collections::HashMap;
use std::sync::Arc;

use keyring_core::Entry;
use kinhin_domain::Secret;
use percent_encoding::percent_decode_str;

use super::error::StoreError;
use super::{Account, CredentialError, CredentialStore, Repaired, Settings, place_in_ported_text};
use crate::paths::Platform;

/// Stays on this computer. The default would follow the user to other computers of a company.
const PERSISTENCE: (&str, &str) = ("persistence", "Local");

pub(super) struct KeyringStore {
    settings: Settings,
    keyring: Arc<keyring_core::CredentialStore>,
    /// Tells kinhin's entries from those of other programs.
    service: String,
}

impl KeyringStore {
    pub(super) fn new(settings: Settings, keyring: Arc<keyring_core::CredentialStore>, service: &str) -> Self {
        Self {
            settings,
            keyring,
            service: service.to_owned(),
        }
    }

    fn entry(&self, account: &Account) -> Result<Entry, StoreError> {
        let modifiers = HashMap::from([PERSISTENCE]);
        let name = entry_name(account.key());
        let entry = self.keyring.build(&self.service, &name, Some(&modifiers));
        entry.map_err(StoreError::from)
    }

    /// Every entry of kinhin with the key of its account, sorted by that.
    fn entries(&self) -> Result<Vec<(String, Entry)>, StoreError> {
        let all = self.keyring.search(&HashMap::new())?;
        let own = all.into_iter().filter_map(|entry| {
            let (service, name) = entry.get_specifiers()?;
            (service == self.service).then(|| (account_key(&name), entry))
        });
        let mut own: Vec<_> = own.collect();
        own.sort_by(|(one, _), (other, _)| one.cmp(other));
        Ok(own)
    }

    fn read(&self, entry: &Entry) -> Result<Option<Secret<String>>, StoreError> {
        let bytes = match entry.get_secret() {
            Err(keyring_core::Error::NoEntry) => return Ok(None),
            result => result?,
        };
        // The decoder's own error holds the bytes, which can be a token.
        let token = String::from_utf8(bytes).map_err(|_| StoreError::NotText)?;
        self.settings.redactor.register_secret(&token);
        Ok(Some(Secret::new(token)))
    }
}

/// Removes `entry`, unless that has happened already.
fn remove(entry: &Entry) -> Result<(), StoreError> {
    match entry.delete_credential() {
        Err(keyring_core::Error::NoEntry) => Ok(()),
        result => result.map_err(StoreError::from),
    }
}

impl CredentialStore for KeyringStore {
    /// The variable of the account wins, so that a service or CI can inject a token.
    fn get(&self, account: &Account) -> Result<Option<Secret<String>>, CredentialError> {
        if let Some(token) = self.settings.environment.token(account) {
            self.settings.redactor.register_secret(token.expose());
            return Ok(Some(token));
        }
        let token = self.entry(account).and_then(|entry| self.read(&entry));
        token.map_err(|source| CredentialError::Unreadable {
            account: account.key().to_owned(),
            place: place_in_ported_text(self.settings.platform),
            source,
        })
    }

    fn set(&self, account: &Account, token: &Secret<String>) -> Result<(), CredentialError> {
        self.settings.redactor.register_secret(token.expose());
        // As bytes: a password would be stored as UTF-16, which halves the room.
        let bytes = token.expose().as_bytes();
        let stored = self
            .entry(account)
            .and_then(|entry| entry.set_secret(bytes).map_err(StoreError::from));
        stored.map_err(CredentialError::from)
    }

    fn delete(&self, account: &Account) -> Result<(), CredentialError> {
        let removed = self.entry(account).and_then(|entry| remove(&entry));
        removed.map_err(CredentialError::from)
    }

    fn list(&self) -> Result<Vec<String>, CredentialError> {
        let entries = self.entries()?;
        Ok(entries.into_iter().map(|(account, _)| account).collect())
    }

    /// Windows asks nobody, so this only finds the entries that cannot be read. No entry is legacy: kinhin had its name
    /// before it ran on Windows.
    fn repair(&self) -> Result<Vec<Repaired>, CredentialError> {
        let entries = self.entries()?.into_iter();
        let rows = entries.filter_map(|(account, entry)| {
            // One that was removed in the meantime is left out.
            let token = self.read(&entry).transpose()?;
            Some(Repaired {
                account,
                is_legacy: false,
                is_readable: token.is_ok(),
            })
        });
        Ok(rows.collect())
    }

    /// Tries every entry, also after one that could not be removed, and fails with the first error.
    fn delete_all(&self) -> Result<Vec<String>, CredentialError> {
        let entries = self.entries()?.into_iter();
        let removed: Vec<_> = entries
            .map(|(account, entry)| remove(&entry).map(|()| account))
            .collect();
        let removed: Result<_, StoreError> = removed.into_iter().collect();
        removed.map_err(CredentialError::from)
    }

    fn saved_place(&self) -> &'static str {
        super::place(Platform::Windows)
    }
}

/// The name of an entry: the key of the account, with `%` and two hexadecimal digits for each byte that is not a small
/// letter, a digit or one of `-._:`. Windows may not tell `Work` from `work`, and the other
/// stores do.
fn entry_name(account: &str) -> String {
    let bytes = account.bytes().map(|byte| match byte {
        b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b':' => char::from(byte).to_string(),
        _ => format!("%{byte:02X}"),
    });
    bytes.collect()
}

fn account_key(entry_name: &str) -> String {
    percent_decode_str(entry_name).decode_utf8_lossy().into_owned()
}

/// The Windows Credential Manager of this user. An entry is called `<account>@<service>` there.
///
/// # Errors
/// When the crate behind it refuses its settings. It reaches the store only when an entry is used.
#[cfg(windows)]
pub fn credential_manager() -> Result<Arc<keyring_core::CredentialStore>, StoreError> {
    // The default, a dot, is also part of the service, and a listing could not tell the two apart.
    let names = HashMap::from([("divider", "@")]);
    windows_native_keyring_store::Store::new_with_configuration(&names)
        .map(|store| -> Arc<keyring_core::CredentialStore> { store })
        .map_err(StoreError::from)
}
