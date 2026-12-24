//! The tokens of Linux, in a file that only its owner can read. Ported from `TokenFile.swift`.
//!
//! In its plain form it is a JSON object of account to token, protected by its permissions alone, as with `gh` or
//! `docker login`. With a key it is an [`Envelope`] around that. A plain file is read as it is and becomes an envelope
//! at the next write. An envelope is never read without its key and never written back in plain form.

use std::collections::BTreeMap;
use std::path::PathBuf;

use kinhin_domain::Secret;

use super::Settings;
use super::envelope::{self, Envelope, KeyMaterial, NONCE_LENGTH};
use super::error::StoreError;
use super::key::find_key;
use super::key_seal::KeySeal;
use crate::file_lock::{FileLock, IfHeld};
use crate::private_file::{PRIVATE_FILE_MODE, create_private_directory, write_private_file};
use crate::state_file::{MAX_BYTES, read_bounded};

/// Lets the first encrypted write seal a new key.
const SEAL_VARIABLE: &str = "KINHIN_TOKEN_SEAL";
/// The service of kinhin's tokens, and the one from before it had its name.
const SERVICE: &str = "com.kinhin.runner";
const LEGACY_SERVICE: &str = "com.orchard.runner";

/// Tokens by the key of their account.
pub(super) type Tokens = BTreeMap<String, Secret<String>>;

/// The token file of one service.
pub(super) struct TokenFile<'a> {
    settings: &'a Settings,
    name: String,
    path: PathBuf,
}

#[derive(Default)]
struct Content {
    tokens: Tokens,
    /// What an encrypted file was opened with.
    key: Option<KeyMaterial>,
}

impl<'a> TokenFile<'a> {
    pub(super) fn current(settings: &'a Settings) -> Self {
        Self::of_service(settings, SERVICE)
    }

    pub(super) fn legacy(settings: &'a Settings) -> Self {
        Self::of_service(settings, LEGACY_SERVICE)
    }

    fn of_service(settings: &'a Settings, service: &str) -> Self {
        let name = format!("tokens-{service}.json");
        Self {
            settings,
            path: settings.support.join(&name),
            name,
        }
    }

    /// Every stored token. A missing file has none; one that cannot be read is an error, so that it is not mistaken for
    /// "no token" and the next save does not overwrite it.
    pub(super) fn tokens(&self) -> Result<Tokens, StoreError> {
        self.read().map(|content| content.tokens)
    }

    /// Whether the file is encrypted already. One that cannot be read counts as not; reading its tokens says why.
    pub(super) fn is_encrypted(&self) -> bool {
        let raw = read_bounded(self.settings.os.as_ref(), &self.path, MAX_BYTES);
        raw.is_ok_and(|raw| Envelope::parse(&raw).is_some())
    }

    /// Changes the tokens. A lock keeps another process, the Swift engine too, from losing this change or its own.
    pub(super) fn update<T>(&self, change: impl FnOnce(&mut Tokens) -> T) -> Result<T, StoreError> {
        let os = self.settings.os.as_ref();
        create_private_directory(os, &self.settings.support)?;
        let _lock = FileLock::acquire(os, &self.path.with_added_extension("lock"), IfHeld::Wait)?;
        let mut content = self.read()?;
        let result = change(&mut content.tokens);
        let key = match content.key {
            Some(key) => Some(key),
            None => find_key(self.settings)?.or_else(|| self.sealed_key()),
        };
        let members = content.tokens.iter();
        let plain = envelope::json(members.map(|(account, token)| (account, token.expose().as_str().into())));
        let text = match key {
            Some(key) => self.encrypted(&plain, &key)?,
            None => plain,
        };
        write_private_file(os, text.as_bytes(), &self.path)?;
        Ok(result)
    }

    fn read(&self) -> Result<Content, StoreError> {
        let os = self.settings.os.as_ref();
        if os.metadata(&self.path).is_err() {
            return Ok(Content::default());
        }
        // At every read: a copied or restored file may be open to others.
        os.set_mode(&self.path, PRIVATE_FILE_MODE)?;
        let raw = read_bounded(os, &self.path, MAX_BYTES)?;
        let Some(envelope) = Envelope::parse(&raw) else {
            return self.decode(&raw).map(|tokens| Content { tokens, key: None });
        };
        let file = || self.name.clone();
        let sealed = envelope
            .sealed()
            .ok_or_else(|| StoreError::UnknownFormat { file: file() })?;
        let key = find_key(self.settings)?.ok_or_else(|| StoreError::Locked { file: file() })?;
        let plain = envelope::decrypt(&sealed, &key).ok_or_else(|| StoreError::WrongKey { file: file() })?;
        self.decode(plain.expose())
            .map(|tokens| Content { tokens, key: Some(key) })
    }

    fn decode(&self, plain: &[u8]) -> Result<Tokens, StoreError> {
        // The decoder's own message quotes what it found, which can be a token.
        let tokens: BTreeMap<String, String> =
            serde_json::from_slice(plain).map_err(|error| StoreError::Malformed {
                file: self.name.clone(),
                line: error.line(),
                column: error.column(),
            })?;
        let tokens = tokens.into_iter();
        Ok(tokens.map(|(account, token)| (account, Secret::new(token))).collect())
    }

    fn encrypted(&self, plain: &str, key: &KeyMaterial) -> Result<String, StoreError> {
        let mut nonce = [0; NONCE_LENGTH];
        self.settings.os.random(&mut nonce)?;
        envelope::encrypt(plain, key, nonce)
    }

    /// A new key, when the user asked for one to be sealed. Where that is not possible (no `systemd-creds`, or the host's
    /// key needs root) the file stays plain, as it was before they asked.
    fn sealed_key(&self) -> Option<KeyMaterial> {
        let wanted = self.settings.environment.value(SEAL_VARIABLE);
        wanted.filter(|value| *value == "systemd-creds")?;
        let sealed = KeySeal::new(self.settings).seal_if_needed();
        let failed = |error: &StoreError| {
            let message = format!("could not seal a token key with systemd-creds: {error}");
            self.settings.log.warn("tokens", &message);
        };
        sealed.inspect_err(failed).ok()
    }
}
