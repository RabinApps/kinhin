//! The token store: `TokenFileTests`, `TokenKeySealTests`, `TokenStoreEnvTests`, `TokenReadFailureTests` (its part on the
//! store), `KeychainAccountNameTests` and `KeychainRepairAccountsTests` in Swift.
//!
//! No test reaches a real store: files are in a temporary directory, and `PATH` leads only to a stand-in for
//! `systemd-creds`, never to the one of this host. Entries in the Windows Credential Manager and in the login keychain
//! belong to a service of the test's own.
#![cfg(test)]

#[cfg(unix)]
mod compatibility;
mod conformance;
#[cfg(windows)]
mod credential_manager;
#[cfg(unix)]
mod encryption;
#[cfg(unix)]
mod fake_creds;
mod fake_keyring;
#[cfg(unix)]
mod faults;
#[cfg(target_os = "macos")]
mod keychain;
mod keyring;
#[cfg(unix)]
mod keys;
#[cfg(unix)]
mod legacy;
mod opening;
#[cfg(unix)]
mod sealing;
mod session;
#[cfg(unix)]
mod token_file;

use std::fs;
use std::io;
use std::path::PathBuf;
use std::sync::Arc;

use kinhin_core::clock::SystemClock;
use kinhin_core::credentials::{Account, CredentialStore, Environment, Settings, open};
use kinhin_core::log::{Level, Log, LogOptions, LogWriter};
use kinhin_core::paths::Platform;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{AccountName, ForgeId, Secret};
use kinhin_testkit::os::FaultyOs;
use tempfile::{TempDir, tempdir};

/// A host of its own, in a temporary directory.
struct Host {
    root: TempDir,
    os: Arc<FaultyOs>,
    log: Log,
    redactor: Arc<LogRedactor>,
    platform: Platform,
    _writer: LogWriter,
}

impl Host {
    fn new(platform: Platform) -> Self {
        let root = tempdir().unwrap();
        fs::create_dir(root.path().join("bin")).unwrap();
        let redactor = Arc::new(LogRedactor::new().unwrap());
        let options = LogOptions {
            minimum: Level::Debug,
            ..LogOptions::default()
        };
        let clock = Arc::new(SystemClock::new());
        let (log, writer) = Log::new(options, Arc::clone(&redactor), clock, Box::new(io::sink()));
        Self {
            root,
            os: Arc::new(FaultyOs::new()),
            log,
            redactor,
            platform,
            _writer: writer,
        }
    }

    fn support(&self) -> PathBuf {
        self.root.path().join("Kinhin")
    }

    fn settings(&self, variables: &[(&str, &str)]) -> Settings {
        let path = self.root.path().join("bin").into_os_string().into_string().unwrap();
        let path = [("PATH", path.as_str())];
        let os = Arc::clone(&self.os);
        Settings {
            session: kinhin_core::credentials::SessionTokens::default(),
            os,
            log: self.log.clone(),
            redactor: Arc::clone(&self.redactor),
            platform: self.platform,
            support: self.support(),
            environment: path.iter().chain(variables).copied().collect::<Environment>(),
        }
    }

    fn store(&self, variables: &[(&str, &str)]) -> Arc<dyn CredentialStore> {
        open(self.settings(variables)).unwrap()
    }

    /// What was logged, as "warn tokens: …".
    fn logged(&self) -> Vec<String> {
        let entries = self.log.recent(1_000);
        let line = |entry: &kinhin_core::log::Entry| {
            format!("{} {}: {}", entry.level.as_str(), entry.component, entry.message)
        };
        entries.iter().map(|entry| line(entry)).collect()
    }
}

fn github(name: &str) -> Account {
    Account::forge(ForgeId::GitHub, &AccountName::new(name).unwrap())
}

fn secret(text: &str) -> Secret<String> {
    Secret::new(text.to_owned())
}

fn token(store: &dyn CredentialStore, account: &Account) -> Option<String> {
    let token = store.get(account).unwrap();
    token.map(|token| token.expose().clone())
}
