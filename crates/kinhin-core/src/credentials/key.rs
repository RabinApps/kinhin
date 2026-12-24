//! Where the key of the token file comes from.

use std::path::{Path, PathBuf};

use kinhin_domain::Secret;

use super::Settings;
use super::envelope::KeyMaterial;
use super::error::StoreError;
use super::key_seal::{CREDENTIAL_NAME, KeySeal};
use crate::state_file::read_bounded;

const KEY: &str = "KINHIN_TOKEN_KEY";
const KEY_FILE: &str = "KINHIN_TOKEN_KEY_FILE";
/// The most a key file may hold. An honest one is under 100 bytes.
const MAX_KEY_BYTES: u64 = 1024 * 1024;

/// A key that is there, though it may not be readable.
pub(super) enum KeySource {
    /// The value of a variable.
    Variable(KeyMaterial),
    /// A file, and what messages call it.
    File { path: PathBuf, place: &'static str },
    /// Sealed by `systemd-creds`.
    Sealed,
}

impl KeySource {
    /// The key to use: the operator's comes first, then the ones kinhin made.
    pub(super) fn find(settings: &Settings) -> Option<Self> {
        let environment = &settings.environment;
        let exists = |path: &PathBuf| settings.os.metadata(path).is_ok();
        let variable = environment.value(KEY).map(|value| {
            // As Swift reads it, so that both derive the same key.
            let text = value.to_string_lossy().into_owned();
            Self::Variable(Secret::new(text.into_bytes()))
        });
        let named = || {
            environment.value(KEY_FILE).map(|path| Self::File {
                path: path.into(),
                place: "the file that KINHIN_TOKEN_KEY_FILE names",
            })
        };
        let credential = || {
            let directory = environment.value("CREDENTIALS_DIRECTORY").map(Path::new);
            let path = directory.map(|directory| directory.join(CREDENTIAL_NAME));
            path.filter(exists).map(|path| Self::File {
                path,
                place: "$CREDENTIALS_DIRECTORY/kinhin-token-key",
            })
        };
        let sealed = || KeySeal::new(settings).exists().then_some(Self::Sealed);
        let own = || {
            default_key_file(settings).filter(exists).map(|path| Self::File {
                path,
                place: "~/.config/kinhin/token-key",
            })
        };
        variable.or_else(named).or_else(credential).or_else(sealed).or_else(own)
    }

    /// Reads the key and registers it with the redactor. One that is there but does not open is an error, never "no key":
    /// the file would be written in plain form.
    fn read(self, settings: &Settings) -> Result<KeyMaterial, StoreError> {
        let key = match self {
            Self::Variable(key) => key,
            Self::File { path, place } => read_key_file(settings, &path, place)?,
            Self::Sealed => KeySeal::new(settings).unseal()?,
        };
        register(settings, &key);
        Ok(key)
    }
}

/// The key of the token file, or `None` when there is none.
pub(super) fn find_key(settings: &Settings) -> Result<Option<KeyMaterial>, StoreError> {
    KeySource::find(settings)
        .map(|source| source.read(settings))
        .transpose()
}

/// The key file that kinhin makes itself. It is not beside the token file, so a copy of that folder does not hold both.
pub(super) fn default_key_file(settings: &Settings) -> Option<PathBuf> {
    let home = settings.environment.value("HOME").map(Path::new);
    home.filter(|home| home.has_root())
        .map(|home| home.join(".config/kinhin/token-key"))
}

pub(super) fn register(settings: &Settings, key: &KeyMaterial) {
    settings
        .redactor
        .register_secret(&String::from_utf8_lossy(key.expose()));
}

fn read_key_file(settings: &Settings, path: &Path, place: &'static str) -> Result<KeyMaterial, StoreError> {
    let mut key = read_bounded(settings.os.as_ref(), path, MAX_KEY_BYTES)
        .map_err(|source| StoreError::KeyFile { place, source })?;
    let end = key.iter().rposition(|byte| !matches!(byte, b'\n' | b'\r'));
    key.truncate(end.map_or(0, |last| last + 1));
    if key.is_empty() {
        return Err(StoreError::EmptyKey { place });
    }
    Ok(Secret::new(key))
}
