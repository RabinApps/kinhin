//! What every store does alike: the token file of Linux, the store of Windows over a stand-in, that store over the
//! real Windows Credential Manager (in `credential_manager.rs`), and that of macOS over the login keychain (in
//! `keychain.rs`).

use std::sync::Arc;

use kinhin_core::credentials::{Account, CredentialStore, Repaired};
use kinhin_core::paths::Platform;
use kinhin_domain::{AccountName, ForgeId, Redactor};

use super::fake_keyring::FakeKeyring;
use super::keyring::keyring_store;
use super::{Host, github, secret, token};

/// Opens a store of its host with these variables.
pub(crate) type Opens<'a> = &'a dyn Fn(&[(&str, &str)]) -> Arc<dyn CredentialStore>;

/// Checks the store that `open` gives for these variables. Each call must open the same, empty store again.
pub(crate) fn check(host: &Host, open: Opens<'_>) {
    let gitea = Account::forge(ForgeId::Gitea, &AccountName::new("work").unwrap());
    let odd = Account::task("Deploy key/ä%2F");
    let stored = [
        (github("github"), "first-token"),
        (github("work"), "quotes\"slash/percent%"),
        (gitea, "grüß 🔑"),
        (Account::alerts("ops"), "line\nbreak"),
        (Account::telemetry("otel.eu"), ""),
        (Account::task("deploy"), "small-letters"),
        (Account::task("Deploy"), "capital-letter"),
        (odd.clone(), "odd-name-token"),
    ];

    let store = open(&[]);
    assert!(store.list().unwrap().is_empty());
    assert_eq!(store.repair().unwrap(), []);
    assert!(store.delete_all().unwrap().is_empty());
    assert_eq!(token(store.as_ref(), &odd), None);
    store.delete(&odd).unwrap();

    for (account, _) in &stored {
        store.set(account, &secret("replaced-token")).unwrap();
    }
    for (account, text) in &stored {
        store.set(account, &secret(text)).unwrap();
    }
    assert_eq!(host.redactor.redact("first-token"), "[REDACTED]");

    let store = open(&[]);
    for (account, text) in &stored {
        assert_eq!(token(store.as_ref(), account).as_deref(), Some(*text), "{account:?}");
    }
    let mut keys = stored.each_ref().map(|(account, _)| account.key().to_owned());
    keys.sort();
    assert_eq!(store.list().unwrap(), keys);
    let rows = keys.clone().map(|account| Repaired {
        account,
        is_legacy: false,
        is_readable: true,
    });
    assert_eq!(store.repair().unwrap(), rows);
    assert_eq!(store.verify().unwrap(), rows);

    let injected = open(&[("KINHIN_TOKEN_WORK", " injected-token\n"), ("KINHIN_TOKEN_GITHUB", " ")]);
    assert_eq!(
        token(injected.as_ref(), &github("work")).as_deref(),
        Some("injected-token")
    );
    assert_eq!(host.redactor.redact("injected-token"), "[REDACTED]");
    assert_eq!(
        token(injected.as_ref(), &github("github")).as_deref(),
        Some("first-token")
    );

    for _ in 0..2 {
        store.delete(&odd).unwrap();
        assert_eq!(token(store.as_ref(), &odd), None);
    }
    let left: Vec<_> = keys.into_iter().filter(|key| key != odd.key()).collect();
    assert_eq!(store.list().unwrap(), left);
    assert_eq!(store.delete_all().unwrap(), left);
    assert!(open(&[]).list().unwrap().is_empty());
}

#[cfg(unix)]
#[test]
fn the_token_file_keeps_tokens() {
    let host = Host::new(Platform::Linux);
    check(&host, &|variables| host.store(variables));
    let host = Host::new(Platform::Linux);
    check(&host, &|variables| {
        let key = [super::token_file::KEY];
        host.store(&[&key, variables].concat())
    });
}

#[test]
fn the_store_of_windows_keeps_tokens() {
    let host = Host::new(Platform::Windows);
    let keyring = FakeKeyring::default();
    check(&host, &|variables| keyring_store(&host, &keyring, variables));
}
