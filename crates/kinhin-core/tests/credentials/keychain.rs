//! The store of macOS, over the login keychain of whoever runs the tests and over a stand-in.
//!
//! In the real one every test has services of its own and removes its entries, also when it fails, so it never reads or
//! changes one of kinhin's. A debug build could not open those anyway. No test makes macOS ask a question.

use std::process::{self, Command};
use std::sync::Arc;

use keyring_core::Error;
use kinhin_core::credentials::{
    Account, CredentialError, CredentialStore, Repaired, StoreError, login_keychain, open_keychain,
};
use kinhin_core::paths::Platform;
use kinhin_domain::{CategorizedError, ErrorCategory, Redactor};

use super::conformance::check;
use super::fake_keyring::{FakeKeyring, Step};
use super::{Host, github, secret, token};

/// The entries of one test in the login keychain.
struct Entries {
    host: Host,
    service: String,
}

impl Entries {
    fn new() -> Self {
        let host = Host::new(Platform::MacOs);
        // The name of the temporary directory is random, and no other running process has this id.
        let folder = host.root.path().file_name().unwrap().to_str().unwrap();
        let service = format!("com.kinhin.runner.test-{}-{folder}", process::id());
        Self { host, service }
    }

    fn legacy(&self) -> String {
        format!("{}-legacy", self.service)
    }

    fn store(&self, variables: &[(&str, &str)]) -> Arc<dyn CredentialStore> {
        let keyring = login_keychain().unwrap();
        open_keychain(self.host.settings(variables), keyring, &self.service, &self.legacy())
    }

    /// Runs `security`, the program of macOS, with an entry of this test.
    fn security(&self, arguments: &[&str]) {
        let mut command = Command::new("/usr/bin/security");
        let output = command.args(arguments).args(["-s", &self.service]).output().unwrap();
        assert!(output.status.success(), "{output:?}");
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
fn the_login_keychain_keeps_tokens() {
    let entries = Entries::new();
    check(&entries.host, &|variables| entries.store(variables));
    assert_eq!(entries.store(&[]).saved_place(), "the Keychain");
    assert!(!entries.host.support().exists(), "nothing is written to disk");
}

/// What a new build finds after one with another signature: the token is there, only not for it.
#[test]
fn an_entry_of_another_program_is_refused_at_once_and_stays() {
    let entries = Entries::new();
    entries.security(&["add-generic-password", "-a", "github-pat", "-w", "their-token"]);
    let store = entries.store(&[]);
    assert_eq!(store.list().unwrap(), ["github-pat"]);

    let unreadable = store.get(&github("github")).unwrap_err();
    assert!(
        matches!(unreadable, CredentialError::Unreadable { .. }),
        "{unreadable:?}"
    );
    assert_eq!(unreadable.category(), ErrorCategory::Auth);
    let text = unreadable.to_string();
    assert!(
        text.starts_with("couldn't read the github-pat token from the Keychain: macOS refused"),
        "{text}"
    );
    let refused = |error: CredentialError| matches!(error.reason(), StoreError::KeychainRefused);
    assert!(refused(store.set(&github("github"), &secret("mine")).unwrap_err()));
    assert!(refused(store.delete(&github("github")).unwrap_err()));
    assert!(refused(store.delete_all().unwrap_err()));
    assert_eq!(store.verify().unwrap(), [row("github-pat", false, false)]);
    assert_eq!(store.list().unwrap(), ["github-pat"]);
    entries.security(&["delete-generic-password", "-a", "github-pat"]);
}

const SERVICE: &str = "com.kinhin.runner";
const LEGACY: &str = "com.orchard.runner";

fn stand_in() -> (Host, FakeKeyring, Arc<dyn CredentialStore>) {
    let host = Host::new(Platform::MacOs);
    let keyring = FakeKeyring::keychain();
    let store = open_keychain(host.settings(&[]), Arc::new(keyring.clone()), SERVICE, LEGACY);
    (host, keyring, store)
}

fn denied() -> Error {
    Error::NoStorageAccess("denied".into())
}

fn row(account: &str, is_legacy: bool, is_readable: bool) -> Repaired {
    Repaired {
        account: account.to_owned(),
        is_legacy,
        is_readable,
    }
}

#[test]
fn a_forge_token_of_an_old_build_is_moved_at_its_first_read() {
    let (host, keyring, store) = stand_in();
    keyring.plant(Some((LEGACY, "github-pat")), b"old-token");
    keyring.plant(Some((LEGACY, "alerts:ops")), b"x");
    assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("old-token"));
    assert_eq!(
        keyring.names(),
        ["alerts:ops@com.orchard.runner", "github-pat@com.kinhin.runner"]
    );
    assert_eq!(host.redactor.redact("old-token"), "[REDACTED]");
    assert!(host.logged().is_empty());

    assert_eq!(token(store.as_ref(), &github("work")), None);
    // Old builds had forge tokens only.
    assert_eq!(token(store.as_ref(), &Account::alerts("ops")), None);
}

#[test]
fn a_move_that_fails_still_gives_the_token_and_keeps_the_old_one() {
    for step in [Step::Write, Step::Remove] {
        let (host, keyring, store) = stand_in();
        keyring.plant(Some((LEGACY, "github-pat")), b"old-token");
        keyring.fail(step, denied());
        assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("old-token"));
        assert!(keyring.names().contains(&"github-pat@com.orchard.runner".to_owned()));
        let logged = host.logged();
        assert_eq!(logged.len(), 1);
        assert!(
            logged[0].starts_with("warn keychain: legacy token migration failed: macOS refused"),
            "{logged:?}"
        );
    }
}

#[test]
fn repair_reports_what_can_be_read_and_old_tokens_that_are_still_used() {
    let (_host, keyring, store) = stand_in();
    store.set(&github("github"), &secret("new")).unwrap();
    for account in ["github-pat", "gitea-pat"] {
        keyring.plant(Some((LEGACY, account)), b"old-token");
    }
    let readable = [row("github-pat", false, true), row("gitea-pat", true, true)];
    assert_eq!(store.repair().unwrap(), readable);
    assert_eq!(store.verify().unwrap(), readable);
    let first_refused = [row("github-pat", false, false), row("gitea-pat", true, true)];
    keyring.fail(Step::Read, denied());
    assert_eq!(store.repair().unwrap(), first_refused);
    keyring.fail(Step::Read, denied());
    assert_eq!(store.verify().unwrap(), first_refused);
    keyring.fail(Step::Read, Error::NoEntry);
    assert_eq!(
        store.repair().unwrap(),
        [row("gitea-pat", true, true)],
        "it went meanwhile"
    );
}

#[test]
fn a_reset_removes_all_of_them_and_goes_on_after_a_failure() {
    let (_host, keyring, store) = stand_in();
    let fill = || {
        store.set(&github("work"), &secret("one")).unwrap();
        store.set(&Account::task("deploy"), &secret("two")).unwrap();
        keyring.plant(Some((LEGACY, "github-pat")), b"old-token");
        keyring.plant(Some(("com.example.other", "github-pat")), b"x");
        keyring.plant(None, b"x");
    };
    let foreign = ["foreign", "github-pat@com.example.other"];
    fill();
    let removed = ["github-pat:work", "task:deploy", "legacy:github-pat"];
    assert_eq!(store.delete_all().unwrap(), removed);
    assert_eq!(keyring.names(), foreign);

    fill();
    keyring.fail(Step::Remove, denied());
    assert!(matches!(
        store.delete_all(),
        Err(CredentialError::Store(StoreError::KeychainRefused))
    ));
    let left = [foreign[0], "github-pat:work@com.kinhin.runner", foreign[1]];
    assert_eq!(keyring.names(), left);
}

#[test]
fn every_failure_is_passed_on() {
    let (_host, keyring, store) = stand_in();
    let work = github("work");
    keyring.fail(Step::Build, denied());
    assert!(store.get(&work).is_err());
    // Nothing is stored under the new name, and the old one cannot be read.
    keyring.fail_later(Step::Read, 1, denied());
    assert!(store.get(&work).is_err());
    keyring.fail(Step::Build, denied());
    assert!(store.set(&work, &secret("one")).is_err());
    keyring.fail(Step::Search, denied());
    assert!(store.list().is_err());
    for searches_before in [0, 1] {
        // The search for the old entries is the second one.
        keyring.fail_later(Step::Search, searches_before, denied());
        assert!(store.repair().is_err());
        keyring.fail_later(Step::Search, searches_before, denied());
        assert!(store.verify().is_err());
        keyring.fail_later(Step::Search, searches_before, denied());
        assert!(store.delete_all().is_err());
    }

    keyring.plant(Some((SERVICE, "github-pat:work")), &[0xff]);
    let damaged = store.get(&work).unwrap_err();
    assert!(matches!(damaged.reason(), StoreError::KeychainNotText), "{damaged:?}");
}
