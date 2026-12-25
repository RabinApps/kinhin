//! The environment as the store, so that a developer never touches a real one. Ported from `TokenStore+Environment.swift`.

use std::collections::BTreeMap;
use std::fmt;
use std::sync::{Arc, Mutex, MutexGuard, PoisonError};

use kinhin_domain::Secret;

use super::{Account, CredentialError, CredentialStore, Repaired, Settings, place_in_ported_text};

/// The tokens that were saved while the environment is the store. A daemon opens the store anew for each request, so they are
/// kept beside it.
#[derive(Clone, Default)]
pub struct SessionTokens(
    /// A leaf lock, held only to copy a token in or out.
    Arc<Mutex<Session>>,
);

impl fmt::Debug for SessionTokens {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str("SessionTokens")
    }
}

/// Reads tokens from `KINHIN_TOKEN_<ACCOUNT>`. What is saved lasts until the process ends and wins over the variable.
pub(super) struct SessionStore {
    settings: Settings,
}

#[derive(Default)]
struct Session {
    announced: bool,
    /// By variable: accounts that share one share the token.
    tokens: BTreeMap<String, (String, Secret<String>)>,
    warned: bool,
}

impl Session {
    fn keys(&self) -> Vec<String> {
        let mut keys: Vec<_> = self.tokens.values().map(|(key, _)| key.clone()).collect();
        keys.sort();
        keys
    }
}

impl SessionStore {
    pub(super) fn new(settings: Settings) -> Self {
        let store = Self { settings };
        if !std::mem::replace(&mut store.session().announced, true) {
            let message = format!(
                "token store: environment (KINHIN_TOKEN_STORE=env, debug build) — {} is not used",
                place_in_ported_text(store.settings.platform)
            );
            store.settings.log.info("keychain", &message);
        }
        store
    }

    fn session(&self) -> MutexGuard<'_, Session> {
        // No change to it can stop half way, so it is whole after a panic too.
        self.settings.session.0.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

impl CredentialStore for SessionStore {
    fn get(&self, account: &Account) -> Result<Option<Secret<String>>, CredentialError> {
        let saved = self.session().tokens.get(account.variable()).cloned();
        let token = saved
            .map(|(_, token)| token)
            .or_else(|| self.settings.environment.token(account));
        if let Some(token) = &token {
            self.settings.redactor.register_secret(token.expose());
        }
        Ok(token)
    }

    fn set(&self, account: &Account, token: &Secret<String>) -> Result<(), CredentialError> {
        self.settings.redactor.register_secret(token.expose());
        let entry = (account.key().to_owned(), token.clone());
        let mut session = self.session();
        session.tokens.insert(account.variable().to_owned(), entry);
        let warned = std::mem::replace(&mut session.warned, true);
        drop(session);
        if !warned {
            self.settings.log.warn(
                "keychain",
                "environment token mode: tokens entered now last for this run only — set the env var to keep one",
            );
        }
        Ok(())
    }

    fn delete(&self, account: &Account) -> Result<(), CredentialError> {
        self.session().tokens.remove(account.variable());
        Ok(())
    }

    /// Only what was saved: a variable does not say which kind of account it belongs to.
    fn list(&self) -> Result<Vec<String>, CredentialError> {
        Ok(self.session().keys())
    }

    fn repair(&self) -> Result<Vec<Repaired>, CredentialError> {
        Ok(Vec::new())
    }

    fn delete_all(&self) -> Result<Vec<String>, CredentialError> {
        let mut session = self.session();
        let removed = session.keys();
        session.tokens.clear();
        Ok(removed)
    }

    /// Swift names the Keychain here, which this store never writes to.
    fn saved_place(&self) -> &'static str {
        "memory, until this process ends"
    }
}
