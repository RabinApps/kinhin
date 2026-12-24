//! The real Windows Credential Manager. Every test has a service of its own and removes its entries, also when it fails,
//! so it never reads or changes one of kinhin's.

use std::collections::HashMap;
use std::process;
use std::sync::Arc;

use kinhin_core::credentials::{CredentialStore, StoreError, credential_manager, open_keyring};
use kinhin_core::paths::Platform;
use kinhin_domain::Redactor;

use super::conformance::check;
use super::{Host, github, secret, token};

/// The entries of one test.
struct Entries {
    host: Host,
    service: String,
}

impl Entries {
    fn new() -> Self {
        let host = Host::new(Platform::Windows);
        // The name of the temporary directory is random, and no other running process has this id.
        let folder = host.root.path().file_name().unwrap().to_str().unwrap();
        let service = format!("com.kinhin.runner.test-{}-{folder}", process::id());
        Self { host, service }
    }

    fn store(&self, variables: &[(&str, &str)]) -> Arc<dyn CredentialStore> {
        let settings = self.host.settings(variables);
        open_keyring(settings, credential_manager().unwrap(), &self.service)
    }

    /// Stores `bytes` for the account `github` as another program could.
    fn plant(&self, bytes: &[u8]) {
        // As kinhin's entries: Windows may fail to read one just after a change from the default persistence.
        let modifiers = HashMap::from([("persistence", "Local")]);
        let keyring = credential_manager().unwrap();
        let entry = keyring.build(&self.service, "github-pat", Some(&modifiers));
        entry.unwrap().set_secret(bytes).unwrap();
    }
}

impl Drop for Entries {
    fn drop(&mut self) {
        // Not an assertion: a second panic would end the process before the other entries are removed.
        if let Err(error) = self.store(&[]).delete_all() {
            eprintln!("entries of {} are left: {error}", self.service);
        }
    }
}

#[test]
fn it_keeps_tokens() {
    let entries = Entries::new();
    check(&entries.host, &|variables| entries.store(variables));
}

#[test]
fn an_entry_stays_on_this_computer() {
    let entries = Entries::new();
    entries.store(&[]).set(&github("github"), &secret("one")).unwrap();
    let keyring = credential_manager().unwrap();
    let entry = keyring.build(&entries.service, "github-pat", None).unwrap();
    let attributes = entry.get_attributes().unwrap();
    assert_eq!(attributes["persistence"], "Local");
    assert_eq!(attributes["target_name"], format!("github-pat@{}", entries.service));
}

#[test]
fn a_token_of_2560_bytes_fits_and_a_longer_one_changes_nothing() {
    let entries = Entries::new();
    let store = entries.store(&[]);
    let long = "x".repeat(2560);
    store.set(&github("github"), &secret(&long)).unwrap();
    let error = store.set(&github("github"), &secret(&format!("{long}y"))).unwrap_err();
    assert!(
        matches!(error.reason(), StoreError::TooLong { limit: 2560 }),
        "{error:?}"
    );
    assert_eq!(token(store.as_ref(), &github("github")), Some(long));
}

#[test]
fn a_damaged_entry_is_reported_and_can_be_replaced() {
    let entries = Entries::new();
    entries.plant(b"hunter2\xff");
    let store = entries.store(&[]);
    let error = store.get(&github("github")).unwrap_err();
    assert!(matches!(error.reason(), StoreError::NotText), "{error:?}");
    let rows = store.repair().unwrap();
    assert_eq!(rows.len(), 1);
    assert!(!rows[0].is_readable);

    store.set(&github("github"), &secret("new-token")).unwrap();
    assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("new-token"));
    assert_eq!(entries.host.redactor.redact("new-token"), "[REDACTED]");
}
