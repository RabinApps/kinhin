//! The store of Linux: the token file, and what builds from before kinhin had its name left.

use kinhin_domain::Secret;

use super::token_file::TokenFile;
use super::{Account, CredentialError, CredentialStore, Repaired, Settings, legacy_label, place_in_ported_text};

pub(super) struct FileStore {
    settings: Settings,
}

impl FileStore {
    pub(super) const fn new(settings: Settings) -> Self {
        Self { settings }
    }

    fn current(&self) -> TokenFile<'_> {
        TokenFile::current(&self.settings)
    }

    fn legacy(&self) -> TokenFile<'_> {
        TokenFile::legacy(&self.settings)
    }

    fn read(&self, file: &TokenFile<'_>, account: &Account) -> Result<Option<Secret<String>>, CredentialError> {
        let tokens = file.tokens().map_err(|source| CredentialError::Unreadable {
            account: account.key().to_owned(),
            place: place_in_ported_text(self.settings.platform),
            source,
        });
        tokens.map(|mut tokens| tokens.remove(account.key()))
    }

    /// The token as an old build stored it. It is moved to the current file; when that fails it stays, and the next call
    /// tries again.
    fn migrate(&self, account: &Account) -> Result<Option<Secret<String>>, CredentialError> {
        let token = self.read(&self.legacy(), account)?;
        if let Some(token) = &token {
            self.settings.redactor.register_secret(token.expose());
            let moved = self.set(account, token).map_err(|error| {
                let message = format!("legacy token migration failed: {error}");
                self.settings.log.warn("keychain", &message);
            });
            let dropped = moved.map(|()| self.legacy().update(|tokens| tokens.remove(account.key())));
            if let Ok(Err(error)) = dropped {
                let message = format!("couldn't remove the {} token: {error}", account.key());
                self.settings.log.warn("tokens", &message);
            }
        }
        Ok(token)
    }

    /// Empties `file` and returns whose tokens it held. A file without any is not touched.
    fn empty(file: &TokenFile<'_>) -> Result<Vec<String>, CredentialError> {
        if file.tokens()?.is_empty() {
            return Ok(Vec::new());
        }
        let removed = file.update(std::mem::take)?;
        Ok(removed.into_keys().collect())
    }
}

impl CredentialStore for FileStore {
    /// The variable of the account wins, so that a service or CI can inject a token.
    fn get(&self, account: &Account) -> Result<Option<Secret<String>>, CredentialError> {
        let token = match self.settings.environment.token(account) {
            Some(token) => Some(token),
            None => self.read(&self.current(), account)?,
        };
        if let Some(token) = &token {
            self.settings.redactor.register_secret(token.expose());
        } else if account.is_forge() {
            return self.migrate(account);
        }
        Ok(token)
    }

    fn set(&self, account: &Account, token: &Secret<String>) -> Result<(), CredentialError> {
        self.settings.redactor.register_secret(token.expose());
        let entry = (account.key().to_owned(), token.clone());
        self.current().update(|tokens| tokens.extend([entry]))?;
        Ok(())
    }

    fn delete(&self, account: &Account) -> Result<(), CredentialError> {
        self.current().update(|tokens| tokens.remove(account.key()))?;
        Ok(())
    }

    fn list(&self) -> Result<Vec<String>, CredentialError> {
        let tokens = self.current().tokens()?;
        Ok(tokens.into_keys().collect())
    }

    /// A file asks nobody: when it opens, every token in it is readable. A legacy token whose account has a current one
    /// is left out, because nothing reads it any more.
    fn repair(&self) -> Result<Vec<Repaired>, CredentialError> {
        let current = self.current().tokens()?;
        let mut legacy = self.legacy().tokens()?;
        legacy.retain(|account, _| !current.contains_key(account));
        let found = |tokens: super::token_file::Tokens, is_legacy| {
            tokens.into_keys().map(move |account| Repaired {
                account,
                is_legacy,
                is_readable: true,
            })
        };
        Ok(found(current, false).chain(found(legacy, true)).collect())
    }

    fn delete_all(&self) -> Result<Vec<String>, CredentialError> {
        let mut removed = Self::empty(&self.current())?;
        let legacy = Self::empty(&self.legacy())?;
        removed.extend(legacy.iter().map(|account| legacy_label(account)));
        Ok(removed)
    }

    /// Also says whether the file is encrypted: it is only with a key.
    fn saved_place(&self) -> &'static str {
        if self.current().is_encrypted() {
            "the token file (encrypted)"
        } else {
            "the token file (only you can read it; it is not encrypted, set KINHIN_TOKEN_KEY_FILE to encrypt it)"
        }
    }
}
