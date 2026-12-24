//! The store of Windows over a stand-in for the Windows Credential Manager: names, errors and other programs' entries.

use std::sync::Arc;

use keyring_core::Error;
use kinhin_core::credentials::{Account, CredentialError, CredentialStore, Repaired, StoreError, open_keyring};
use kinhin_core::paths::Platform;
use kinhin_domain::{CategorizedError, ErrorCategory, Redactor};

use super::fake_keyring::{FakeKeyring, Step};
use super::{Host, github, secret, token};

const SERVICE: &str = "com.kinhin.runner";

pub(crate) fn keyring_store(
    host: &Host,
    keyring: &FakeKeyring,
    variables: &[(&str, &str)],
) -> Arc<dyn CredentialStore> {
    open_keyring(host.settings(variables), Arc::new(keyring.clone()), SERVICE)
}

/// A store with a token for the accounts `github` and `work`.
fn filled() -> (Host, FakeKeyring, Arc<dyn CredentialStore>) {
    let host = Host::new(Platform::Windows);
    let keyring = FakeKeyring::default();
    let store = keyring_store(&host, &keyring, &[]);
    store.set(&github("github"), &secret("one")).unwrap();
    store.set(&github("work"), &secret("two")).unwrap();
    (host, keyring, store)
}

fn system_error(text: &str) -> Box<dyn std::error::Error + Send + Sync> {
    text.into()
}

#[test]
fn entries_are_named_after_their_account_and_nothing_is_written_to_disk() {
    let (host, keyring, store) = filled();
    store.set(&Account::task("A b"), &secret("three")).unwrap();
    // The stand-in shows names in small letters.
    assert_eq!(
        keyring.names(),
        [
            "github-pat:work@com.kinhin.runner",
            "github-pat@com.kinhin.runner",
            "task:%41%20b@com.kinhin.runner",
        ]
    );
    assert_eq!(store.saved_place(), "the Windows Credential Manager");
    assert!(!host.support().exists());
}

#[test]
fn entries_of_other_programs_are_neither_listed_nor_removed() {
    let (_host, keyring, store) = filled();
    keyring.plant(None, b"x");
    keyring.plant(Some(("com.kinhin.runner.other", "github-pat")), b"x");
    assert_eq!(store.list().unwrap(), ["github-pat", "github-pat:work"]);
    assert_eq!(store.delete_all().unwrap(), ["github-pat", "github-pat:work"]);
    assert_eq!(keyring.names(), ["foreign", "github-pat@com.kinhin.runner.other"]);
}

#[test]
fn every_failure_says_why_and_changes_nothing() {
    let closed = "the Windows Credential Manager is closed to this session; sign in to Windows, or let the task or \
                  service log on with the password of its user";
    let locked: fn() -> Error = || Error::NoStorageAccess(system_error("Windows ERROR_NO_SUCH_LOGON_SESSION"));
    let failed: fn() -> Error = || Error::PlatformFailure(system_error("Windows error code 8"));
    let failure = "the Windows Credential Manager failed: Windows error code 8";
    for step in [Step::Build, Step::Read, Step::Write, Step::Remove, Step::Search] {
        for (error, message) in [(locked, closed), (failed, failure)] {
            let (_host, keyring, store) = filled();
            let account = github("github");
            let mut errors = Vec::new();
            let mut attempt = |result: Result<(), CredentialError>| errors.extend(result.err());
            keyring.fail(step, error());
            match step {
                Step::Build => {
                    attempt(store.set(&account, &secret("new")));
                    keyring.fail(step, error());
                    attempt(store.delete(&account));
                }
                Step::Write => attempt(store.set(&account, &secret("new"))),
                Step::Remove => attempt(store.delete(&account)),
                Step::Search => {
                    attempt(store.list().map(drop));
                    keyring.fail(step, error());
                    attempt(store.repair().map(drop));
                    keyring.fail(step, error());
                    attempt(store.delete_all().map(drop));
                }
                Step::Read => {}
            }
            for error in &errors {
                assert_eq!(error.to_string(), message, "{step:?}");
                assert_eq!(error.category(), ErrorCategory::Other);
            }
            let expected = match step {
                Step::Read => 0,
                Step::Write | Step::Remove => 1,
                Step::Build => 2,
                Step::Search => 3,
            };
            assert_eq!(errors.len(), expected, "{step:?}");

            if matches!(step, Step::Build | Step::Read) {
                keyring.fail(step, error());
                let error = store.get(&account).unwrap_err();
                assert_eq!(
                    error.to_string(),
                    format!("couldn't read the github-pat token from the Windows Credential Manager: {message}")
                );
                assert_eq!(error.category(), ErrorCategory::Auth);
            }
            assert_eq!(token(store.as_ref(), &account).as_deref(), Some("one"), "{step:?}");
        }
    }
}

#[test]
fn a_damaged_entry_is_an_error_that_does_not_show_what_it_holds() {
    let (_host, keyring, store) = filled();
    keyring.plant(Some((SERVICE, "github-pat")), b"hunter2\xff");
    let error = store.get(&github("github")).unwrap_err();
    assert_eq!(
        error.to_string(),
        "couldn't read the github-pat token from the Windows Credential Manager: its entry in the Windows Credential \
         Manager is damaged: it is not a text"
    );
    assert_eq!(format!("{:?}", error.reason()), "NotText");

    let row = |account: &str, is_readable| Repaired {
        account: account.to_owned(),
        is_legacy: false,
        is_readable,
    };
    let rows = [row("github-pat", false), row("github-pat:work", true)];
    assert_eq!(store.repair().unwrap(), rows);
    store.set(&github("github"), &secret("new")).unwrap();
    assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("new"));
}

/// Errors of `keyring-core` can hold the bytes of an entry.
#[test]
fn no_error_of_the_library_carries_its_bytes_along() {
    let (_host, keyring, store) = filled();
    keyring.fail(Step::Read, Error::BadEncoding(b"hunter2".to_vec()));
    let error = store.get(&github("github")).unwrap_err();
    assert_eq!(
        format!("{:?}", error.reason()),
        r#"CredentialManager("Password data is not valid UTF-8")"#
    );
}

#[test]
fn a_token_that_is_too_long_is_refused_and_masked_all_the_same() {
    let (host, _keyring, store) = filled();
    let long = "x".repeat(2560);
    store.set(&github("github"), &secret(&long)).unwrap();
    let error = store.set(&github("github"), &secret(&format!("{long}y"))).unwrap_err();
    assert!(
        matches!(error, CredentialError::Store(StoreError::TooLong { limit: 2560 })),
        "{error:?}"
    );
    assert_eq!(
        error.to_string(),
        "the token or its name is too long for the Windows Credential Manager, which takes at most 2560 bytes"
    );
    assert_eq!(token(store.as_ref(), &github("github")), Some(long.clone()));
    assert_eq!(host.redactor.redact(&format!("{long}y")), "[REDACTED]");
}

#[test]
fn a_token_that_repair_reads_is_masked() {
    let (host, keyring, store) = filled();
    keyring.plant(Some((SERVICE, "alerts:ops")), b"planted-token");
    assert_eq!(host.redactor.redact("planted-token"), "planted-token");
    assert_eq!(store.repair().unwrap().len(), 3);
    assert_eq!(host.redactor.redact("planted-token"), "[REDACTED]");
}

/// Another process removes the entry between the listing and the read.
#[test]
fn an_entry_that_is_gone_by_then_is_nothing_to_repair_and_not_a_failed_reset() {
    let (_host, keyring, store) = filled();
    keyring.fail(Step::Read, Error::NoEntry);
    assert_eq!(store.repair().unwrap().len(), 1);
    keyring.fail(Step::Remove, Error::NoEntry);
    assert_eq!(store.delete_all().unwrap(), ["github-pat", "github-pat:work"]);
}

#[test]
fn a_reset_goes_on_after_an_entry_that_stays() {
    let (_host, keyring, store) = filled();
    keyring.fail(
        Step::Remove,
        Error::PlatformFailure(system_error("Windows error code 5")),
    );
    let error = store.delete_all().unwrap_err();
    assert_eq!(
        error.to_string(),
        "the Windows Credential Manager failed: Windows error code 5"
    );
    assert_eq!(store.list().unwrap(), ["github-pat"]);
}
