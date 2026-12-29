//! `config.yaml` for a client: its text without secrets, and whether it loads. `ConfigCommands.validationDocument`.

use std::hash::{DefaultHasher, Hash, Hasher};
use std::path::Path;

use kinhin_config::{
    Config, ConfigError, Edit, EditError, Loaded, RestoreError, Restored, Setting, Shown, Values, edit, template,
};
use kinhin_core::host;
use kinhin_core::os::FileKind;
use kinhin_core::private_file::{PRIVATE_FILE_MODE, create_private_directory, write_private_file};
use kinhin_core::redact::MASK;
use kinhin_domain::{HostOs, ToolchainsConfig};
use kinhin_fleet::{Unsupported, docker_labels};
use kinhin_schema::rpc::{ConfigEditReplyOutcome, ConfigReply, ConfigValidation, ConfigValidationAccount};

use super::{SetupError, Workshop, text_of};
use crate::ConfigChange;

/// Why a change of the config file is not made. Nothing was written then.
#[derive(Debug, thiserror::Error)]
pub(crate) enum ChangeError {
    /// There is no config file to change, or it cannot be read.
    #[error(transparent)]
    Setup(#[from] SetupError),
    /// A new value holds what `config_get` put in the place of a secret.
    #[error("{MASK} stands for a secret that was cut out, so it cannot be a new value. Type the value itself")]
    Masked,
    /// The secrets in the text of the file are not in one value each, so nothing says where they belong.
    #[error("{MASK} stands for a secret that cannot be put back into this file. Edit config.yaml itself")]
    Unclear,
    /// A secret cannot go back to where the new text has a mask.
    #[error("nothing was saved: {0}")]
    NotRestored(#[from] RestoreError),
    /// It could, but it would mean something else there, or be shown.
    #[error(
        "nothing was saved: a hidden value would no longer be hidden, or be read differently, because of what was \
         changed around it. Type the value where the text has {MASK}, or undo that change"
    )]
    NotHidden,
    #[error(transparent)]
    Edit(#[from] EditError),
    /// What an edit makes of the file does not load, because of the edit.
    #[error(transparent)]
    Invalid(ConfigError),
    /// The new text does not load.
    #[error("config validation failed — nothing was saved:\n\n{0}")]
    Rejected(String),
    /// The disk refused.
    #[error("config could not be written: {0}")]
    NotWritten(#[from] kinhin_core::Error),
}

impl Workshop {
    /// Changes the config file, if it still is the one that `expected` names. `ConfigFileEdit.apply` and
    /// `ConfigEditor.save`.
    ///
    /// A file that loads stays one that does. One that is refused already may stay refused for the same reasons, so that a
    /// setup can go on step by step. With [`NO_REVISION`] a missing file is made: the one of `config init`, with the
    /// change.
    ///
    /// The server lets one change run at a time. Another process has no lock to take, as in Swift, but its change is seen
    /// up to the moment before the new file takes the place of the old one.
    pub(crate) fn change_config(
        &self,
        expected: &str,
        change: &ConfigChange,
    ) -> Result<ConfigEditReplyOutcome, ChangeError> {
        let bytes = match self.config_bytes() {
            Ok(bytes) => bytes,
            Err(SetupError::NoConfig(_)) if expected == NO_REVISION => return self.create_config(change),
            Err(SetupError::NoConfig(_)) => return Ok(ConfigEditReplyOutcome::Conflict),
            Err(error) => return Err(error.into()),
        };
        if revision(&bytes) != expected {
            return Ok(ConfigEditReplyOutcome::Conflict);
        }
        let old = self.config_text(bytes)?;
        let new = match change {
            ConfigChange::Text(text) if text.contains(MASK) => self.with_secrets(&old, text)?,
            ConfigChange::Text(_) | ConfigChange::Edits(_) => self.changed(&old, change)?,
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

    /// Makes the config file, which is missing.
    fn create_config(&self, change: &ConfigChange) -> Result<ConfigEditReplyOutcome, ChangeError> {
        let new = self.changed(&template(&host::facts()), change)?;
        // Somebody else can have made one meanwhile, also one that cannot be read.
        if !matches!(self.config_bytes(), Err(SetupError::NoConfig(_))) {
            return Ok(ConfigEditReplyOutcome::Conflict);
        }
        self.write_new_config(&new)?;
        Ok(ConfigEditReplyOutcome::Saved)
    }

    /// Writes the config file a setup starts from, over the one there is only with `force`. Returns whether it did.
    /// `ConfigCommands.configInit`.
    ///
    /// # Errors
    /// When the disk refuses, or the folder belongs to someone else.
    pub fn init_config(&self, force: bool) -> Result<bool, kinhin_core::Error> {
        if !force && !matches!(self.config_bytes(), Err(SetupError::NoConfig(_))) {
            return Ok(false);
        }
        self.write_new_config(&template(&host::facts())).map(|()| true)
    }

    /// The first run has no support folder yet.
    fn write_new_config(&self, text: &str) -> Result<(), kinhin_core::Error> {
        create_private_directory(&*self.os, self.paths.support())
            .and_then(|()| write_private_file(&*self.os, text.as_bytes(), &self.paths.config()))
    }

    /// `old` with `change`, which has no masks.
    pub(crate) fn changed(&self, old: &str, change: &ConfigChange) -> Result<String, ChangeError> {
        match change {
            ConfigChange::Edits(edits) => {
                if edits.iter().any(has_mask) {
                    return Err(ChangeError::Masked);
                }
                let new = edit(old, edits)?;
                self.check_change(old, &new).map_err(ChangeError::Invalid)?;
                Ok(new)
            }
            ConfigChange::Text(text) => {
                if text.contains(MASK) {
                    return Err(ChangeError::Masked);
                }
                self.check_change(old, text)
                    .map_err(|error| ChangeError::Rejected(error.to_string()))?;
                Ok(text.clone())
            }
        }
    }

    /// `text`, which a client made from what it was shown of `old`, with the secrets that were cut out. Each one goes back
    /// to where it was or the text is refused, so that this cannot bring one to a place where it is shown.
    fn with_secrets(&self, old: &str, text: &str) -> Result<String, ChangeError> {
        let loaded = self.load(old).ok();
        let shown = self.view(old, loaded.as_ref().map(|loaded| &loaded.config));
        if shown.text() == text {
            return Ok(old.to_owned());
        }
        let shown = shown.parts().ok_or(ChangeError::Unclear)?;
        let restored = shown.restore(text)?;
        self.check_change(old, restored.text()).map_err(|_| {
            // The reason can quote a secret, whole or in part. So it is asked of the texts that have none.
            let old = Restored::without_masks(shown.text());
            let error = self.check_change(&old, restored.readable()).err();
            let error = error.map(|error| error.to_string());
            let unknown = "a value that is hidden here does not fit to the rest of the new text";
            ChangeError::Rejected(Restored::with_masks(error.as_deref().unwrap_or(unknown)))
        })?;
        let loaded = self.load(restored.text()).ok();
        let now = self.view(restored.text(), loaded.as_ref().map(|loaded| &loaded.config));
        let is_hidden = now.parts().is_some_and(|now| restored.is_hidden_in(shown, now));
        is_hidden
            .then(|| restored.text().to_owned())
            .ok_or(ChangeError::NotHidden)
    }

    /// The config file as it is now. One that is missing, cannot be read or does not load has a `problem`.
    pub(crate) fn config_reply(&self) -> ConfigReply {
        let path = self.paths.config().display().to_string();
        let without_text = |error: &SetupError, revision: String| ConfigReply {
            config: None,
            masked: false,
            path: path.clone(),
            problem: Some(self.without_secrets(&error.to_string(), None)),
            revision,
            text: String::new(),
        };
        let bytes = match self.config_bytes() {
            Ok(bytes) => bytes,
            Err(error) => return without_text(&error, NO_REVISION.to_owned()),
        };
        let revision = revision(&bytes);
        let text = match self.config_text(bytes) {
            Ok(text) => text,
            Err(error) => return without_text(&error, revision),
        };
        let loaded = self.load(&text);
        let config = loaded.as_ref().ok().map(|loaded| &loaded.config);
        let shown = self.view(&text, config);
        ConfigReply {
            // Also of a file that does not load, so that a client can show what there is to mend.
            config: shown.parts().and_then(Shown::read),
            masked: shown.text() != text,
            path,
            problem: loaded.err().map(|error| self.without_secrets(&error.to_string(), None)),
            revision,
            text: shown.text().to_owned(),
        }
    }

    /// The revision of the config file as it is now.
    pub(crate) fn config_revision(&self) -> String {
        let bytes = self.config_bytes();
        bytes.map_or_else(|_| NO_REVISION.to_owned(), |bytes| revision(&bytes))
    }

    /// Whether `text` would load as the config file, or without it the file as it is now.
    pub(crate) fn validate(&self, text: Option<String>) -> ConfigValidation {
        match text {
            Some(text) => self.judge(&self.paths.config(), Ok(text)),
            None => self.validate_file(&self.paths.config()),
        }
    }

    /// Whether `file` would load as the config file, wherever it is. It waits for the disk and changes nothing.
    #[must_use]
    pub fn validate_file(&self, file: &Path) -> ConfigValidation {
        let bytes = self.bytes_of(file.to_owned());
        self.judge(file, bytes.and_then(|bytes| text_of(file.to_owned(), bytes)))
    }

    /// Says whether `text`, which `file` holds, loads.
    fn judge(&self, file: &Path, text: Result<String, SetupError>) -> ConfigValidation {
        let path = file.display().to_string();
        match text.and_then(|text| self.checked(file, &text).map_err(SetupError::from)) {
            Ok(Loaded { config, mut notes, .. }) => {
                let engine = self.fleet_settings(&config, &self.outside.resources());
                let unsupported = engine.err();
                notes.extend(unsupported.as_ref().map(ToString::to_string));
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
                    labels: labels(host::OS, &config),
                    notes: Some(notes).filter(|notes| !notes.is_empty()),
                    path,
                    runtime_routes: i64::try_from(routes).unwrap_or(i64::MAX),
                    unsupported: unsupported.map(|Unsupported(names)| names),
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
                unsupported: None,
                valid: false,
            },
        }
    }

    /// Loads `text` and checks what only counts for someone who asks about a config.
    fn checked(&self, file: &Path, text: &str) -> Result<Loaded, ConfigError> {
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
                file.display()
            )));
        }
        Ok(loaded)
    }
}

/// Whether something in `edit` came from an answer that had secrets cut out.
fn has_mask(edit: &Edit) -> bool {
    let is_masked = |text: &String| text.contains(MASK);
    let in_toolchains = |tools: &ToolchainsConfig| {
        let names = [&tools.specs, &tools.brew, &tools.stacks]
            .into_iter()
            .flatten()
            .flatten();
        let releases = tools.releases.iter().flatten().flat_map(|(name, release)| {
            let texts = [&release.repository, &release.base_url, &release.checksum];
            texts.into_iter().flatten().chain([name])
        });
        names.chain(releases).any(is_masked)
    };
    let in_values = |values: &Values| {
        values.iter().any(|(_, setting)| match setting {
            Some(Setting::Text(text)) => is_masked(text),
            Some(Setting::List(texts)) => texts.iter().any(is_masked),
            Some(Setting::Toolchains(tools)) => in_toolchains(tools),
            Some(Setting::Flag(_) | Setting::Number(_) | Setting::Shares(_)) | None => false,
        })
    };
    match edit {
        Edit::Set(values) => in_values(values),
        Edit::Add { name, values, .. } => is_masked(name) || in_values(values),
        Edit::Update { new_name, values, .. } => new_name.iter().any(is_masked) || in_values(values),
        Edit::SaveTask { new, .. } => is_masked(&new.run) || new.env.values().any(is_masked),
        Edit::Remove { .. } | Edit::OwnToolchains { .. } => false,
    }
}

/// What the runners of `config` register with on `os`. The fleet's own labels name a Mac, which only a VM on one is.
pub(crate) fn labels(os: HostOs, config: &Config) -> Vec<String> {
    let docker = config
        .docker
        .as_ref()
        .filter(|docker| docker.enabled && os != HostOs::MacOs);
    docker.map_or_else(
        || config.fleet.labels.clone(),
        |docker| docker_labels(&config.fleet.labels, docker),
    )
}

/// The revision of a file that is not there, or cannot be read.
const NO_REVISION: &str = "none";

/// Changes with every change of the file.
pub(super) fn revision(bytes: &[u8]) -> String {
    let mut hasher = DefaultHasher::new();
    bytes.hash(&mut hasher);
    format!("{:016x}", hasher.finish())
}
