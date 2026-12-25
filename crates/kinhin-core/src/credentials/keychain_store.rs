//! The store of macOS: the login keychain, with the same entries as the Swift engine.
//!
//! macOS binds an entry to the signature of the program that made it. A program with another one gets it only after the
//! user was asked. Nobody can answer a daemon's question, so only [`CredentialStore::repair`] lets macOS ask. Every other
//! call fails at once with [`StoreError::KeychainRefused`].
//!
//! The crate behind this replaces an entry only after it could read it, and otherwise fails and leaves it as it was. The
//! newer calls of macOS, which Swift uses, do replace the entry of another build. Tried on macOS 27.2 with two builds, that
//! left an entry which neither of them could read.

use std::collections::HashMap;
use std::sync::{Arc, Mutex, PoisonError, mpsc};
use std::thread;
use std::time::Duration;

use apple_native_keyring_store::keychain::{Store, decode_error};
use keyring_core::Entry;
use kinhin_domain::Secret;
use security_framework::base::Error as SystemError;
use security_framework::os::macos::keychain::SecKeychain;

use super::error::StoreError;
use super::{Account, CredentialError, CredentialStore, Repaired, Settings, legacy_label, place};
use crate::paths::Platform;

/// The codes of macOS for "the user would have to be asked": `errSecAuthFailed`, `errSecInteractionNotAllowed` and
/// `errSecUserCanceled`.
const REFUSALS: [i32; 3] = [-25293, -25308, -128];

/// Whether macOS may ask the user, and how long it has. Both times are Swift's.
#[derive(Clone, Copy)]
struct Manner {
    may_ask: bool,
    limit: Duration,
}

const QUIET: Manner = Manner {
    may_ask: false,
    limit: Duration::from_secs(5),
};
const ASKING: Manner = Manner {
    may_ask: true,
    limit: Duration::from_mins(1),
};

/// Whether macOS may ask is a switch of the whole program, so one call goes at a time.
static TURN: Mutex<()> = Mutex::new(());

pub(super) struct KeychainStore {
    settings: Settings,
    keyring: Arc<keyring_core::CredentialStore>,
    service: String,
    /// What kinhin's entries were called before it had its name.
    legacy: String,
}

impl KeychainStore {
    pub(super) fn new(
        settings: Settings,
        keyring: Arc<keyring_core::CredentialStore>,
        service: &str,
        legacy: &str,
    ) -> Self {
        Self {
            settings,
            keyring,
            service: service.to_owned(),
            legacy: legacy.to_owned(),
        }
    }

    /// Does `work` with the entry of `account` in `service`.
    fn with_entry<T: Send + 'static>(
        &self,
        manner: Manner,
        service: &str,
        account: &str,
        work: impl FnOnce(&Entry) -> keyring_core::Result<T> + Send + 'static,
    ) -> Result<T, StoreError> {
        let entry = self.keyring.build(service, account, None).map_err(store_error)?;
        in_turn(manner, move || work(&entry))
    }

    /// The accounts with an entry in `service`, sorted. This reads no token, so macOS never has to ask.
    fn accounts(&self, service: &str) -> Result<Vec<String>, StoreError> {
        let (keyring, wanted) = (Arc::clone(&self.keyring), service.to_owned());
        let search = move || keyring.search(&HashMap::from([("service", wanted.as_str())]));
        let names = in_turn(QUIET, search)?.into_iter().filter_map(|entry| {
            let (of, account) = entry.get_specifiers()?;
            (of == service).then_some(account)
        });
        let mut names: Vec<_> = names.collect();
        names.sort();
        Ok(names)
    }

    fn read(&self, manner: Manner, service: &str, account: &str) -> Result<Option<Secret<String>>, StoreError> {
        let bytes = self.with_entry(manner, service, account, |entry| found(entry.get_secret()))?;
        let Some(bytes) = bytes else { return Ok(None) };
        // The decoder's own error holds the bytes, which can be a token.
        let token = String::from_utf8(bytes).map_err(|_| StoreError::KeychainNotText)?;
        self.settings.redactor.register_secret(&token);
        Ok(Some(Secret::new(token)))
    }

    /// Removes an entry, unless that has happened already.
    fn remove(&self, service: &str, account: &str) -> Result<(), StoreError> {
        let removed = self.with_entry(QUIET, service, account, |entry| found(entry.delete_credential()));
        removed.map(drop)
    }

    /// Removes every entry of `service`, also after one that could not be removed, and fails with the first error.
    fn empty(&self, service: &str) -> Result<Vec<String>, StoreError> {
        let accounts = self.accounts(service)?;
        let failures: Vec<_> = accounts
            .iter()
            .filter_map(|account| self.remove(service, account).err())
            .collect();
        failures.into_iter().next().map_or(Ok(accounts), Err)
    }

    /// The token as an old build stored it. It is moved to its new name; when that fails it stays, and the next call tries
    /// again.
    fn migrate(&self, account: &Account) -> Result<Option<Secret<String>>, StoreError> {
        let token = self.read(QUIET, &self.legacy, account.key())?;
        if let Some(token) = &token {
            let moved = self.set(account, token).and_then(|()| {
                let removed = self.remove(&self.legacy, account.key());
                removed.map_err(CredentialError::from)
            });
            if let Err(error) = moved {
                let message = format!("legacy token migration failed: {error}");
                self.settings.log.warn("keychain", &message);
            }
        }
        Ok(token)
    }

    /// Reads every token in this `manner`. A legacy token whose account has a current one is left out, because nothing reads
    /// it any more.
    fn try_all(&self, manner: Manner) -> Result<Vec<Repaired>, StoreError> {
        let current = self.accounts(&self.service)?;
        let mut legacy = self.accounts(&self.legacy)?;
        legacy.retain(|account| !current.contains(account));
        let rows = [(current, &self.service, false), (legacy, &self.legacy, true)];
        let rows = rows.into_iter().flat_map(|(accounts, service, is_legacy)| {
            accounts.into_iter().filter_map(move |account| {
                // One that was removed in the meantime is left out.
                let token = self.read(manner, service, &account).transpose()?;
                Some(Repaired {
                    account,
                    is_legacy,
                    is_readable: token.is_ok(),
                })
            })
        });
        Ok(rows.collect())
    }
}

impl CredentialStore for KeychainStore {
    /// The variable of the account wins, as on the other systems.
    fn get(&self, account: &Account) -> Result<Option<Secret<String>>, CredentialError> {
        if let Some(token) = self.settings.environment.token(account) {
            self.settings.redactor.register_secret(token.expose());
            return Ok(Some(token));
        }
        let token = match self.read(QUIET, &self.service, account.key()) {
            Ok(None) if account.is_forge() => self.migrate(account),
            result => result,
        };
        token.map_err(|source| CredentialError::Unreadable {
            account: account.key().to_owned(),
            place: place(Platform::MacOs),
            source,
        })
    }

    fn set(&self, account: &Account, token: &Secret<String>) -> Result<(), CredentialError> {
        self.settings.redactor.register_secret(token.expose());
        let token = token.clone();
        let store = move |entry: &Entry| entry.set_secret(token.expose().as_bytes());
        self.with_entry(QUIET, &self.service, account.key(), store)?;
        Ok(())
    }

    fn delete(&self, account: &Account) -> Result<(), CredentialError> {
        self.remove(&self.service, account.key())?;
        Ok(())
    }

    fn list(&self) -> Result<Vec<String>, CredentialError> {
        Ok(self.accounts(&self.service)?)
    }

    /// Here macOS may ask. "Always Allow" lets this build read the token from then on. "Allow" only lets this process.
    fn repair(&self) -> Result<Vec<Repaired>, CredentialError> {
        Ok(self.try_all(ASKING)?)
    }

    fn verify(&self) -> Result<Vec<Repaired>, CredentialError> {
        Ok(self.try_all(QUIET)?)
    }

    fn delete_all(&self) -> Result<Vec<String>, CredentialError> {
        // Both are tried before either can fail.
        let (current, legacy) = (self.empty(&self.service), self.empty(&self.legacy));
        let mut removed = current?;
        removed.extend(legacy?.iter().map(|account| legacy_label(account)));
        Ok(removed)
    }

    fn saved_place(&self) -> &'static str {
        place(Platform::MacOs)
    }
}

/// "There is none" is an answer, not a failure.
fn found<T>(result: keyring_core::Result<T>) -> keyring_core::Result<Option<T>> {
    match result {
        Err(keyring_core::Error::NoEntry) => Ok(None),
        result => result.map(Some),
    }
}

/// Makes one call when it is its turn, and waits for `manner.limit` at most: macOS can keep a call for as long as a
/// question is open. A call that has begun may still have its effect afterwards. One that has not is never made.
fn in_turn<T: Send + 'static>(
    manner: Manner,
    call: impl FnOnce() -> keyring_core::Result<T> + Send + 'static,
) -> Result<T, StoreError> {
    let (answer, answered) = mpsc::channel();
    let caller = Arc::new(());
    let waiting = Arc::downgrade(&caller);
    thread::spawn(move || {
        let _turn = TURN.lock().unwrap_or_else(PoisonError::into_inner);
        if waiting.strong_count() == 0 {
            return;
        }
        // Dropping the guard lets macOS ask again.
        let silence = (!manner.may_ask).then(SecKeychain::disable_user_interaction);
        let result = silence.transpose().map_err(decode_error).and_then(|_silence| call());
        // Nobody may be waiting any more.
        let _ = answer.send(result);
    });
    let result = answered.recv_timeout(manner.limit);
    drop(caller);
    result
        .map_err(|_| StoreError::KeychainSilent(manner.limit))?
        .map_err(store_error)
}

/// Keeps only texts: some of these errors hold the bytes of the entry.
fn store_error(error: keyring_core::Error) -> StoreError {
    match error {
        keyring_core::Error::NoStorageAccess(_) => StoreError::KeychainRefused,
        keyring_core::Error::PlatformFailure(source) => {
            let code = source.downcast_ref::<SystemError>().map(|error| error.code());
            if code.is_some_and(|code| REFUSALS.contains(&code)) {
                StoreError::KeychainRefused
            } else {
                StoreError::Keychain(source.to_string())
            }
        }
        other => StoreError::Keychain(other.to_string()),
    }
}

/// The login keychain of this user.
///
/// # Errors
/// When the crate behind it refuses. It reaches the Keychain only when an entry is used.
pub fn login_keychain() -> Result<Arc<keyring_core::CredentialStore>, StoreError> {
    Store::new()
        .map(|store| -> Arc<keyring_core::CredentialStore> { store })
        .map_err(store_error)
}

#[cfg(test)]
mod tests {
    use super::*;

    const SHORT: Manner = Manner {
        may_ask: false,
        limit: Duration::from_millis(50),
    };

    #[test]
    fn a_call_that_hangs_is_left_and_the_next_one_is_not_made_too_late() {
        // Tells that it was made. When it never is, the other end hears that it is gone.
        let tells = |made: mpsc::Sender<()>| {
            move || {
                made.send(()).unwrap();
                Ok(())
            }
        };
        let (release, held) = mpsc::channel::<()>();
        let hangs = in_turn(SHORT, move || {
            held.recv().unwrap();
            Ok(())
        });
        assert_eq!(format!("{hangs:?}"), "Err(KeychainSilent(50ms))");

        let (made, was_made) = mpsc::channel();
        let waits = in_turn(SHORT, tells(made));
        assert_eq!(format!("{waits:?}"), "Err(KeychainSilent(50ms))");
        release.send(()).unwrap();
        assert!(was_made.recv().is_err());

        let (made, was_made) = mpsc::channel();
        in_turn(QUIET, tells(made)).unwrap();
        was_made.recv().unwrap();
    }

    #[test]
    fn macos_may_ask_only_during_a_repair() {
        let may_ask = || Ok(SecKeychain::user_interaction_allowed().unwrap());
        assert!(!in_turn(QUIET, may_ask).unwrap());
        assert!(in_turn(ASKING, may_ask).unwrap());
    }

    #[test]
    fn only_a_question_that_was_not_answered_is_a_refusal() {
        let system = |code| keyring_core::Error::PlatformFailure(Box::new(SystemError::from_code(code)));
        for code in REFUSALS {
            assert_eq!(format!("{:?}", store_error(system(code))), "KeychainRefused");
        }
        let disk_full = store_error(system(-34)).to_string();
        assert!(disk_full.starts_with("the Keychain failed: "));
        let damaged = store_error(keyring_core::Error::BadEncoding(b"a-token".to_vec()));
        assert!(!format!("{damaged:?}").contains("a-token"));
    }
}
