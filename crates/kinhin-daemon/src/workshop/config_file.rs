//! `config.yaml` for a client: its text without secrets, and whether it loads. `ConfigCommands.validationDocument`.

use std::hash::{DefaultHasher, Hash, Hasher};

use kinhin_config::{Config, ConfigError, Edit, EditError, Loaded, Setting, Values, edit};
use kinhin_core::os::FileKind;
use kinhin_core::private_file::{PRIVATE_FILE_MODE, write_private_file};
use kinhin_core::redact::MASK;
use kinhin_domain::Redactor;
use kinhin_fleet::Settings;
use kinhin_schema::rpc::{ConfigEditReplyOutcome, ConfigReply, ConfigValidation, ConfigValidationAccount};

use super::{SetupError, Workshop};
use crate::ConfigChange;

/// Why a change of the config file is not made. Nothing was written then.
#[derive(Debug, thiserror::Error)]
pub(crate) enum ChangeError {
    /// There is no config file to change, or it cannot be read.
    #[error(transparent)]
    Setup(#[from] SetupError),
    /// It holds what `config_get` put in the place of a secret.
    #[error("{MASK} stands for a secret that was cut out, so it cannot be saved. Edit config.yaml itself")]
    Masked,
    #[error(transparent)]
    Edit(#[from] EditError),
    /// What an edit makes of the file does not load.
    #[error(transparent)]
    Invalid(ConfigError),
    /// The new text does not load.
    #[error("config validation failed — nothing was saved:\n\n{0}")]
    Rejected(ConfigError),
    /// The disk refused.
    #[error("config could not be written: {0}")]
    NotWritten(#[from] kinhin_core::Error),
}

impl Workshop {
    /// Changes the config file, if it still is the one that `expected` names. `ConfigFileEdit.apply` and
    /// `ConfigEditor.save`.
    ///
    /// The server lets one change run at a time. Another process has no lock to take, as in Swift, but its change is seen
    /// up to the moment before the new file takes the place of the old one.
    pub(crate) fn change_config(
        &self,
        expected: &str,
        change: &ConfigChange,
    ) -> Result<ConfigEditReplyOutcome, ChangeError> {
        let bytes = self.config_bytes()?;
        if revision(&bytes) != expected {
            return Ok(ConfigEditReplyOutcome::Conflict);
        }
        let old = self.config_text(bytes)?;
        if has_mask(change) {
            return Err(ChangeError::Masked);
        }
        let new = match change {
            ConfigChange::Edits(edits) => {
                let new = edit(&old, edits)?;
                self.load(&new).map_err(ChangeError::Invalid)?;
                new
            }
            ConfigChange::Text(text) => {
                self.load(text).map_err(ChangeError::Rejected)?;
                text.clone()
            }
        };
        if new == old {
            return Ok(ConfigEditReplyOutcome::Unchanged);
        }
        let path = self.paths.config();
        let mode = self
            .os
            .metadata(&path)
            .map_or(PRIVATE_FILE_MODE, |found| found.mode & 0o777);
        // A file that is gone or cannot be read any more has changed too.
        if self.config_bytes().ok().as_deref() != Some(old.as_bytes()) {
            return Ok(ConfigEditReplyOutcome::Conflict);
        }
        write_private_file(&*self.os, new.as_bytes(), &path)?;
        if let Err(error) = self.os.set_mode(&path, mode) {
            let text = format!("{} is readable for its owner only now: {error}", path.display());
            self.log.warn("config", &text);
        }
        Ok(ConfigEditReplyOutcome::Saved)
    }

    /// The config file as it is now. One that is missing, cannot be read or does not load has a `problem`.
    pub(crate) fn config_reply(&self) -> ConfigReply {
        let path = self.paths.config().display().to_string();
        let without_text = |error: &SetupError, revision: String| ConfigReply {
            masked: false,
            path: path.clone(),
            problem: Some(self.without_secrets(&error.to_string(), None)),
            revision,
            text: String::new(),
        };
        let bytes = match self.config_bytes() {
            Ok(bytes) => bytes,
            Err(error) => return without_text(&error, "none".to_owned()),
        };
        let revision = revision(&bytes);
        let text = match self.config_text(bytes) {
            Ok(text) => text,
            Err(error) => return without_text(&error, revision),
        };
        let loaded = self.load(&text);
        let shown = self.without_secrets(&text, loaded.as_ref().ok().map(|loaded| &loaded.config));
        ConfigReply {
            masked: shown != text,
            path,
            problem: loaded.err().map(|error| self.without_secrets(&error.to_string(), None)),
            revision,
            text: shown,
        }
    }

    /// Whether `text` would load as the config file, or without it the file as it is now.
    pub(crate) fn validate(&self, text: Option<String>) -> ConfigValidation {
        let path = self.paths.config().display().to_string();
        let text = text.map_or_else(|| self.config_bytes().and_then(|bytes| self.config_text(bytes)), Ok);
        match text.and_then(|text| self.checked(&text).map_err(SetupError::from)) {
            Ok(Loaded { config, mut notes, .. }) => {
                let engine = Settings::new(&config, &self.outside.resources());
                notes.extend(engine.err().map(|unsupported| unsupported.to_string()));
                let notes: Vec<_> = notes
                    .iter()
                    .map(|note| self.without_secrets(note, Some(&config)))
                    .collect();
                let accounts = config.accounts.iter().map(|account| ConfigValidationAccount {
                    forge: account.forge.as_str().to_owned(),
                    name: account.name.to_string(),
                    scope: account.scope.clone(),
                });
                let routes = config.runtimes.as_ref().map_or(0, |runtimes| runtimes.routes.len());
                ConfigValidation {
                    accounts: accounts.collect(),
                    error: None,
                    labels: config.fleet.labels,
                    notes: Some(notes).filter(|notes| !notes.is_empty()),
                    path,
                    runtime_routes: i64::try_from(routes).unwrap_or(i64::MAX),
                    valid: true,
                }
            }
            Err(error) => ConfigValidation {
                accounts: Vec::new(),
                error: Some(self.without_secrets(&error.to_string(), None)),
                labels: Vec::new(),
                notes: None,
                path,
                runtime_routes: 0,
                valid: false,
            },
        }
    }

    /// Loads `text` and checks what only counts for someone who asks about a config.
    fn checked(&self, text: &str) -> Result<Loaded, ConfigError> {
        let loaded = self.load(text)?;
        let storage = &loaded.config.storage;
        let folders = [
            ("tart_home", &storage.tart_home),
            ("container_app_root", &storage.container_app_root),
            ("registry_cache_path", &storage.registry_cache_path),
            ("toolchain_cache_path", &storage.toolchain_cache_path),
        ];
        // A folder that is missing is no error: its disk may not be mounted.
        let is_file = |path: &str| {
            let found = self.os.metadata(path.as_ref());
            found.is_ok_and(|found| found.kind != FileKind::Directory)
        };
        for (key, path) in folders {
            if let Some(path) = path.as_ref().filter(|path| is_file(path)) {
                let text = format!("{key}: {path} exists but is not a directory");
                return Err(ConfigError::Invalid(text));
            }
        }
        if loaded.config.accounts.is_empty() {
            return Err(ConfigError::Invalid(format!(
                "{} has no accounts yet; add one (accounts: [{{name: github, forge: github, scope: owner/name}}]) or \
                 run `kinhin auth add`",
                self.paths.config().display()
            )));
        }
        Ok(loaded)
    }

    /// `text` of the config without what gives access to something. Tokens are never in it, but the address of a webhook
    /// can be a secret, so only its host is left, as in Swift's doctor. While `config` does not load nobody knows which
    /// addresses are webhooks, and all of them are cut.
    pub(crate) fn without_secrets(&self, text: &str, config: Option<&Config>) -> String {
        let webhooks = config.iter().flat_map(|config| &config.alerts.webhooks);
        let mut shown = text.to_owned();
        // An address can be written in a way that the text does not have, such as with an escape. Then all are cut too.
        let mut is_known = config.is_some();
        for webhook in webhooks {
            is_known &= text.contains(&webhook.url);
            shown = shown.replace(&webhook.url, &cut_addresses(&webhook.url, |_| true));
        }
        let shown = cut_addresses(&shown, |before| !is_known || is_after_url_key(before));
        self.redactor.redact(&shown)
    }
}

/// Whether something in `change` came from an answer that had secrets cut out.
fn has_mask(change: &ConfigChange) -> bool {
    let is_masked = |text: &String| text.contains(MASK);
    let in_values = |values: &Values| {
        values.iter().any(|(_, setting)| match setting {
            Some(Setting::Text(text)) => is_masked(text),
            Some(Setting::List(texts)) => texts.iter().any(is_masked),
            Some(Setting::Flag(_) | Setting::Number(_) | Setting::Shares(_)) | None => false,
        })
    };
    match change {
        ConfigChange::Text(text) => is_masked(text),
        ConfigChange::Edits(edits) => edits.iter().any(|edit| match edit {
            Edit::Set(values) => in_values(values),
            Edit::Add { name, values, .. } => is_masked(name) || in_values(values),
            Edit::Update { new_name, values, .. } => new_name.iter().any(is_masked) || in_values(values),
            Edit::Remove { .. } => false,
        }),
    }
}

/// Changes with every change of the file.
fn revision(bytes: &[u8]) -> String {
    let mut hasher = DefaultHasher::new();
    bytes.hash(&mut hasher);
    format!("{:016x}", hasher.finish())
}

/// Leaves only the scheme and the host of the addresses that `applies` to, by the text in front of them.
fn cut_addresses(text: &str, applies: impl Fn(&str) -> bool) -> String {
    let mut shown = String::with_capacity(text.len());
    let mut rest = text;
    while let Some(start) = rest.find("://") {
        let (before, after) = rest.split_at(start + "://".len());
        shown.push_str(before);
        // A comma or a bracket can be a part of it, so what follows one is cut with it.
        let ends = |letter: char| letter.is_whitespace() || matches!(letter, '"' | '\'');
        let (address, next) = after.split_at(after.find(ends).unwrap_or(after.len()));
        rest = next;
        let (host, path) = address.split_at(address.find(['/', '?', '#']).unwrap_or(address.len()));
        let (user, host) = host.rsplit_once('@').map_or((false, host), |(_, host)| (true, host));
        // What follows a mask is no part of the address any more.
        let is_cut = path.trim_start_matches('/').starts_with(MASK);
        if !is_cut && (user || path.len() > 1) && applies(&shown) {
            shown.push_str(host);
            shown.push('/');
            shown.push_str(MASK);
        } else {
            shown.push_str(address);
        }
    }
    shown + rest
}

/// Whether `before`, which ends with the scheme of an address, has the key `url` in front of it.
fn is_after_url_key(before: &str) -> bool {
    let blank = |letter: char| letter.is_whitespace() || matches!(letter, '"' | '\'');
    let key = before
        .trim_end_matches("://")
        .trim_end_matches(char::is_alphanumeric)
        .trim_end_matches(blank);
    let key = key
        .strip_suffix(':')
        .map(|key| key.trim_end_matches(blank).to_lowercase());
    key.is_some_and(|key| key.ends_with("url"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_host_of_an_address_is_left() {
        for (text, expected) in [
            ("url: https://h/a/b", "url: https://h/[REDACTED]"),
            ("url: 'https://h?k=1', x: 1", "url: 'https://h/[REDACTED]', x: 1"),
            (
                "a https://h:1/ b http://u:p@h c",
                "a https://h:1/ b http://h/[REDACTED] c",
            ),
            ("https://h", "https://h"),
            ("{url: https://h/[REDACTED]}", "{url: https://h/[REDACTED]}"),
            ("no address", "no address"),
        ] {
            assert_eq!(cut_addresses(text, |_| true), expected);
            assert_eq!(cut_addresses(text, |_| false), text);
        }
    }

    #[test]
    fn the_key_in_front_says_what_an_address_is() {
        for before in [
            "url: https://",
            "# URL : \"http://",
            "{\"url\": 'https://",
            "url:\n    https://",
        ] {
            assert!(is_after_url_key(before), "{before}");
        }
        for before in ["instance: https://", "see https://", "https://"] {
            assert!(!is_after_url_key(before), "{before}");
        }
    }
}
