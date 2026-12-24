//! Where the key comes from: `testReadsTheKeyFromAFileOrASystemdCredential`, and the order and the errors.

use std::fs;
use std::io;

use kinhin_core::credentials::encryption::has_key;
use kinhin_core::credentials::{CredentialStore, StoreError};
use kinhin_core::paths::Platform;
use kinhin_domain::Redactor;

use super::fake_creds::{install_working, remove};
use super::{Host, github, secret};

/// Whether `store` opens a file that was written with `key`.
fn opens(host: &Host, store: &dyn CredentialStore, key: &str) -> bool {
    let writer = host.store(&[("KINHIN_TOKEN_KEY", key)]);
    let _ = fs::remove_file(host.support().join("tokens-com.kinhin.runner.json"));
    writer.set(&github("github"), &secret("one")).unwrap();
    store.get(&github("github")).is_ok()
}

#[test]
fn the_operators_key_comes_first_then_the_sealed_one_then_the_key_file() {
    let host = Host::new(Platform::Linux);
    install_working(&host);
    let root = host.root.path();
    let path = |name: &str| root.join(name).into_os_string().into_string().unwrap();
    for folder in ["creds", "empty", "home/.config/kinhin", "Kinhin"] {
        fs::create_dir_all(root.join(folder)).unwrap();
    }
    // Line breaks at the end of a file are not part of the key; anything else is.
    fs::write(root.join("named"), "named key \r\n\n").unwrap();
    fs::write(root.join("creds/kinhin-token-key"), "credential-key").unwrap();
    fs::write(root.join("Kinhin/token-key.cred"), "SEALED:sealed-key").unwrap();
    fs::write(root.join("home/.config/kinhin/token-key"), "own-made-key\n").unwrap();

    let (named, creds, empty, home) = (path("named"), path("creds"), path("empty"), path("home"));
    let all = [
        ("KINHIN_TOKEN_KEY", "variable-key\n"),
        ("KINHIN_TOKEN_KEY_FILE", named.as_str()),
        ("CREDENTIALS_DIRECTORY", creds.as_str()),
        ("HOME", home.as_str()),
    ];
    let without_credential = [("CREDENTIALS_DIRECTORY", empty.as_str()), all[3]];
    let blank = [
        ("KINHIN_TOKEN_KEY", ""),
        ("KINHIN_TOKEN_KEY_FILE", ""),
        ("CREDENTIALS_DIRECTORY", ""),
        all[3],
    ];
    let check = |variables: &[(&str, &str)], key: &str| {
        assert!(has_key(&host.settings(variables)));
        assert!(opens(&host, host.store(variables).as_ref(), key), "{key}");
        assert!(!opens(&host, host.store(variables).as_ref(), "another"), "{key}");
        assert_eq!(host.redactor.redact(key.trim_end()), "[REDACTED]");
    };
    check(&all, "variable-key\n");
    check(&all[1..], "named key ");
    check(&all[2..], "credential-key");
    check(&without_credential, "sealed-key");
    check(&blank, "sealed-key");
    fs::remove_file(root.join("Kinhin/token-key.cred")).unwrap();
    remove(&host);
    check(&blank, "own-made-key");

    // A home that is not an absolute path is none.
    for variables in [&[][..], &[("HOME", "home")], &[("HOME", "")]] {
        assert!(!has_key(&host.settings(variables)), "{variables:?}");
    }
}

#[test]
fn a_key_file_that_cannot_be_used_is_an_error_that_does_not_name_its_path() {
    let host = Host::new(Platform::Linux);
    let file = host.root.path().join("k3y-pasted-by-mistake");
    let named = file.to_str().unwrap();
    let store = host.store(&[("KINHIN_TOKEN_KEY_FILE", named)]);
    let failure = || store.set(&github("github"), &secret("one")).unwrap_err();

    let missing = failure();
    let StoreError::KeyFile { source, .. } = missing.reason() else {
        panic!("{missing:?}");
    };
    assert_eq!(source.to_string(), io::Error::from_raw_os_error(2).to_string());
    assert!(!format!("{missing} {missing:?}").contains("k3y"), "{missing:?}");
    assert!(
        missing
            .to_string()
            .starts_with("the token key in the file that KINHIN_TOKEN_KEY_FILE names cannot be read: ")
    );
    for content in ["", "\n\r\n"] {
        fs::write(&file, content).unwrap();
        assert_eq!(
            failure().to_string(),
            "the token key in the file that KINHIN_TOKEN_KEY_FILE names is empty"
        );
    }
    let tokens = host.support().join("tokens-com.kinhin.runner.json");
    assert!(!tokens.exists(), "never written in plain form instead");
}
