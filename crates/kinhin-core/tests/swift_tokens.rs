//! Token files that the Swift command wrote, in `Tests/Fixtures/state`, where a Swift test reads them too. They were made on Linux with a debug build of `kinhin`
//! at commit 237a9abe: `auth set --gitea --account main`, `auth set` and `task set-secret report`, each with
//! `--token-stdin` and a made-up token. For `tokens-encrypted.json`, `auth set` ran once more with
//! `KINHIN_TOKEN_KEY=made-up-key-material`.
#![cfg(unix)]
#![cfg(test)]

use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_core::clock::SystemClock;
use kinhin_core::credentials::{Account, CredentialStore, Environment, Settings, open};
use kinhin_core::log::{Log, LogOptions};
use kinhin_core::os::SystemOs;
use kinhin_core::paths::Platform;
use kinhin_core::redact::LogRedactor;
use kinhin_domain::{AccountName, ForgeId, Secret};
use tempfile::{TempDir, tempdir};

const KEY: &str = "made-up-key-material";

fn file(support: &Path) -> PathBuf {
    support.join("tokens-com.kinhin.runner.json")
}

/// A support directory with this fixture as its token file.
fn support_with(fixture: &str) -> TempDir {
    let support = tempdir().unwrap();
    let fixtures = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../Tests/Fixtures/state");
    fs::copy(fixtures.join(fixture), file(support.path())).unwrap();
    support
}

/// The store of a process with this key. It has no `PATH`, so it finds no `systemd-creds`.
fn store(support: &Path, key: Option<&str>) -> Arc<dyn CredentialStore> {
    let redactor = Arc::new(LogRedactor::new().unwrap());
    let clock = Arc::new(SystemClock::new());
    let (log, _writer) = Log::new(
        LogOptions::default(),
        Arc::clone(&redactor),
        clock,
        Box::new(io::sink()),
    );
    let settings = Settings {
        session: kinhin_core::credentials::SessionTokens::default(),
        os: Arc::new(SystemOs),
        log,
        redactor,
        platform: Platform::Linux,
        support: support.to_owned(),
        environment: key
            .map(|key| ("KINHIN_TOKEN_KEY", key))
            .into_iter()
            .collect::<Environment>(),
    };
    open(settings).unwrap()
}

fn main_account() -> Account {
    Account::forge(ForgeId::Gitea, &AccountName::new("main").unwrap())
}

fn github() -> Account {
    Account::forge(ForgeId::GitHub, &AccountName::new("github").unwrap())
}

fn token(store: &dyn CredentialStore, account: &Account) -> Option<String> {
    let token = store.get(account).unwrap();
    token.map(|token| token.expose().clone())
}

#[test]
fn every_token_that_swift_stored_is_read_and_survives_a_save() {
    for (fixture, key) in [("tokens-plain.json", None), ("tokens-encrypted.json", Some(KEY))] {
        let support = support_with(fixture);
        let tokens = store(support.path(), key);
        assert_eq!(
            tokens.list().unwrap(),
            ["gitea-pat:main", "github-pat", "task:report"],
            "{fixture}"
        );
        assert_eq!(token(&*tokens, &github()).as_deref(), Some("made-up-github"));

        tokens.set(&github(), &Secret::new("made-up-too".to_owned())).unwrap();
        let again = store(support.path(), key);
        assert_eq!(token(&*again, &github()).as_deref(), Some("made-up-too"));
        assert_eq!(token(&*again, &main_account()).as_deref(), Some("made-up-gitea/\"é"));
        assert_eq!(
            token(&*again, &Account::task("report")).as_deref(),
            Some("made-up task")
        );
    }
}

/// So a token file that nothing changed stays as it is when the user goes back to Swift.
#[test]
fn a_plain_file_is_written_byte_for_byte_as_swift_wrote_it() {
    let support = support_with("tokens-plain.json");
    let before = fs::read(file(support.path())).unwrap();
    let tokens = store(support.path(), None);
    tokens
        .set(&github(), &Secret::new("made-up-github".to_owned()))
        .unwrap();
    assert_eq!(fs::read(file(support.path())).unwrap(), before);
}

#[test]
fn without_swifts_key_the_file_is_refused_and_kept() {
    let support = support_with("tokens-encrypted.json");
    let before = fs::read(file(support.path())).unwrap();
    for (key, reason) in [(None, "its key is missing"), (Some("another"), "cannot be decrypted")] {
        let tokens = store(support.path(), key);
        let error = tokens.get(&github()).unwrap_err().to_string();
        assert!(error.contains(reason), "{error}");
        tokens
            .set(&github(), &Secret::new("made-up-too".to_owned()))
            .unwrap_err();
        assert_eq!(fs::read(file(support.path())).unwrap(), before);
    }
}
