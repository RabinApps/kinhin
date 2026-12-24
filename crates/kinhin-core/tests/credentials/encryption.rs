//! Turning on encryption from a prompt: the `TokenEncryption` part of `TokenKeySealTests`, and
//! `TokenEncryptionPromptTests.testAsksOnlyAtATerminalAndWhenThereIsNoKey`.

use std::fs;

use kinhin_core::credentials::StoreError;
use kinhin_core::credentials::encryption::{KeyPlace, has_key, should_offer, turn_on};
use kinhin_core::os::{Os, SystemOs};
use kinhin_core::paths::Platform;
use kinhin_domain::Redactor;

use super::fake_creds::{DECRYPT, ENCRYPT, NO_HOST_KEY, install, install_working, remove};
use super::token_file::{KEY, mode, text};
use super::{Host, github, secret, token};

fn home(host: &Host) -> String {
    host.root.path().join("home").into_os_string().into_string().unwrap()
}

#[test]
fn it_is_offered_only_for_a_plain_file_without_a_key() {
    let host = Host::new(Platform::Linux);
    assert!(should_offer(&host.settings(&[])));
    assert!(!should_offer(&host.settings(&[KEY])));
    #[cfg(debug_assertions)]
    assert!(!should_offer(&host.settings(&[("KINHIN_TOKEN_STORE", "env")])));
    host.store(&[KEY]).set(&github("github"), &secret("one")).unwrap();
    assert!(
        !should_offer(&host.settings(&[])),
        "it is encrypted, and its key is missing"
    );
    assert!(
        !should_offer(&Host::new(Platform::MacOs).settings(&[])),
        "a Mac has a Keychain"
    );
}

// testTurningEncryptionOnSealsAKeyWhereSystemdCan
#[test]
fn the_key_is_sealed_where_systemd_can() {
    let host = Host::new(Platform::Linux);
    install_working(&host);
    let settings = host.settings(&[("HOME", &home(&host))]);
    let store = host.store(&[]);
    store.set(&github("github"), &secret("one")).unwrap();
    for _ in 0..2 {
        assert_eq!(turn_on(&settings).unwrap(), KeyPlace::Sealed);
        assert!(has_key(&settings) && !should_offer(&settings));
    }
    store.set(&github("work"), &secret("two")).unwrap();
    assert!(text(&host).contains("AES-256-GCM"));
    assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("one"));
    assert!(!host.root.path().join("home").exists());
}

// testTurningEncryptionOnMakesAKeyFileElsewhereAndNeverReplacesIt
#[test]
fn elsewhere_a_key_file_is_made_and_never_replaced() {
    let host = Host::new(Platform::Linux);
    install(&host, "echo 'systemd 255 (255.1)'", NO_HOST_KEY, DECRYPT);
    let home = home(&host);
    let settings = host.settings(&[("HOME", &home)]);
    let folder = host.root.path().join("home/.config/kinhin");
    let path = folder.join("token-key");
    assert_eq!(turn_on(&settings).unwrap(), KeyPlace::File(path.clone()));
    let key = fs::read_to_string(&path).unwrap();
    assert_eq!((key.len(), key.ends_with("=\n")), (45, true));
    assert_eq!(host.redactor.redact(&key), "[REDACTED]\n");
    assert_eq!((mode(&path), mode(&folder)), (0o600, 0o700));

    let store = host.store(&[("HOME", &home)]);
    store.set(&github("github"), &secret("one")).unwrap();
    assert!(text(&host).contains("AES-256-GCM"));
    assert_eq!(turn_on(&settings).unwrap(), KeyPlace::File(path.clone()));
    assert_eq!(fs::read_to_string(&path).unwrap(), key);
    assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("one"));
    assert_eq!(
        fs::read_dir(&folder).unwrap().count(),
        1,
        "no temporary copy of the key is left"
    );
    assert!(host.logged()[0].starts_with("debug tokens: using a key file: systemd-creds cannot keep one here ("));
}

/// A key that seals but does not come back the same would lock the file for good.
#[test]
fn a_sealed_key_that_does_not_come_back_is_dropped_for_a_key_file() {
    for (decrypt, reason) in [
        (
            "echo another-key",
            "systemd-creds did not give back the key it was given",
        ),
        ("exit 1", "systemd-creds decrypt failed for"),
    ] {
        let host = Host::new(Platform::Linux);
        install(&host, "echo 'systemd 256'", ENCRYPT, decrypt);
        let settings = host.settings(&[("HOME", &home(&host))]);
        assert!(matches!(turn_on(&settings).unwrap(), KeyPlace::File(_)));
        assert!(!host.support().join("token-key.cred").exists());
        assert!(host.logged()[0].contains(reason), "{:?}", host.logged());
    }
}

// testTurningEncryptionOnNeverDropsAKeyAlreadyInUse
#[test]
fn a_sealed_key_in_use_is_kept_when_the_tool_breaks() {
    let host = Host::new(Platform::Linux);
    install_working(&host);
    let settings = host.settings(&[("HOME", &home(&host))]);
    turn_on(&settings).unwrap();
    let store = host.store(&[]);
    store.set(&github("github"), &secret("one")).unwrap();
    remove(&host);
    assert!(matches!(turn_on(&settings).unwrap_err(), StoreError::Tool(_)));
    install_working(&host);
    assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("one"));
}

#[test]
fn without_a_usable_home_directory_no_key_is_made() {
    let host = Host::new(Platform::Linux);
    let error = turn_on(&host.settings(&[])).unwrap_err();
    assert_eq!(error.to_string(), "there is no home directory to keep the token key in");
    fs::write(host.root.path().join("home"), "a file").unwrap();
    let error = turn_on(&host.settings(&[("HOME", &home(&host))])).unwrap_err();
    assert!(matches!(error, StoreError::File(_)), "{error:?}");
    assert!(SystemOs.metadata(&host.support().join("token-key.cred")).is_err());
}
