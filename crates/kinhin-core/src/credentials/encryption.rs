//! Turning on encryption of the token file from a prompt, on a host without a Keychain. Ported from
//! `TokenEncryption.swift`.
//!
//! The key comes from the first of: `KINHIN_TOKEN_KEY`; the file that `KINHIN_TOKEN_KEY_FILE` names; the credential
//! `kinhin-token-key` of the systemd unit; `token-key.cred` next to the token file, sealed by `systemd-creds`;
//! `~/.config/kinhin/token-key`. [`turn_on`] makes one of the last two.

use std::fs;
use std::io;
use std::path::{Path, PathBuf};

use super::Settings;
use super::error::StoreError;
use super::key::{KeySource, default_key_file, register};
use super::key_seal::{KeySeal, random_key};
use super::token_file::TokenFile;
use crate::os::Os;
use crate::paths::Platform;
use crate::private_file::{create_private_directory, directory_of, write_private_file};

/// Where [`turn_on`] put the key.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum KeyPlace {
    /// Sealed to this host and user by `systemd-creds`.
    Sealed,
    /// In this file.
    File(PathBuf),
}

/// Whether a key is configured, readable or not. For `doctor`.
#[must_use]
pub fn has_key(settings: &Settings) -> bool {
    KeySource::find(settings).is_some()
}

/// Whether to offer encryption: this host keeps its tokens in a file, which is not encrypted, and has no key for it.
#[must_use]
pub fn should_offer(settings: &Settings) -> bool {
    settings.platform == Platform::Linux
        && !settings.uses_environment()
        && !has_key(settings)
        && !TokenFile::current(settings).is_encrypted()
}

/// Makes a key that every later read and write finds by itself, the daemon's too. The next save encrypts the whole file.
/// A key that exists is kept.
///
/// # Errors
/// When no key could be kept, and when a sealed key does not open although the token file needs it.
pub fn turn_on(settings: &Settings) -> Result<KeyPlace, StoreError> {
    let os = settings.os.as_ref();
    let seal = KeySeal::new(settings);
    let Err(error) = seal_and_check(&seal) else {
        return Ok(KeyPlace::Sealed);
    };
    settings.log.debug(
        "tokens",
        &format!("using a key file: systemd-creds cannot keep one here ({error})"),
    );
    if seal.exists() {
        // Another process may have sealed this key and encrypted the file with it: then it must stay.
        if TokenFile::current(settings).is_encrypted() {
            return Err(error);
        }
        os.remove_file(seal.path())?;
    }
    let path = default_key_file(settings).ok_or(StoreError::NoHome)?;
    create_private_directory(os, directory_of(&path))?;
    write_new_key(settings, &path)?;
    Ok(KeyPlace::File(path))
}

/// Reads the key back before anything depends on it: one that only seals would lock the file for good.
fn seal_and_check(seal: &KeySeal<'_>) -> Result<(), StoreError> {
    let key = seal.seal_if_needed()?;
    if seal.unseal()? == key {
        Ok(())
    } else {
        Err(StoreError::KeyNotKept)
    }
}

fn write_new_key(settings: &Settings, path: &Path) -> Result<(), StoreError> {
    let os = settings.os.as_ref();
    let key = random_key(settings)?;
    register(settings, &key);
    let text = [key.expose().as_slice(), b"\n"].concat();
    let temporary = temporary_name(os, path)?;
    write_private_file(os, &text, &temporary)?;
    let linked = link_unless_taken(&temporary, path);
    if let Err(error) = os.remove_file(&temporary) {
        let message = format!("removing a temporary file failed: {error}");
        settings.log.warn("tokens", &message);
    }
    linked.map_err(StoreError::from)
}

fn temporary_name(os: &dyn Os, path: &Path) -> io::Result<PathBuf> {
    let mut random = [0; 16];
    os.random(&mut random)?;
    let name = format!(".token-key.{:032X}.tmp", u128::from_be_bytes(random));
    Ok(path.with_file_name(name))
}

/// Never replaces a key, as a rename would: one that another process made at the same moment may already have encrypted
/// the file.
fn link_unless_taken(from: &Path, to: &Path) -> io::Result<()> {
    fs::hard_link(from, to).or_else(|error| {
        if error.kind() == io::ErrorKind::AlreadyExists {
            Ok(())
        } else {
            Err(error)
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_link_keeps_the_key_that_is_there_and_reports_any_other_failure() {
        let root = tempfile::tempdir().unwrap();
        let (new, key) = (root.path().join("new"), root.path().join("token-key"));
        assert_eq!(
            link_unless_taken(&new, &key).unwrap_err().kind(),
            io::ErrorKind::NotFound
        );
        fs::write(&new, "first").unwrap();
        link_unless_taken(&new, &key).unwrap();
        fs::remove_file(&new).unwrap();
        fs::write(&new, "second").unwrap();
        link_unless_taken(&new, &key).unwrap();
        assert_eq!(fs::read_to_string(&key).unwrap(), "first");
    }
}
