//! The key that `systemd-creds` seals: `TokenKeySealTests`.

use std::fs;

use kinhin_core::credentials::StoreError;
use kinhin_core::credentials::encryption::has_key;
use kinhin_core::paths::Platform;
use kinhin_domain::Redactor;

use super::fake_creds::{DECRYPT, ENCRYPT, NO_HOST_KEY, OPT_IN, calls, install, install_working, remove};
use super::token_file::{mode, text};
use super::{Host, github, secret, token};

// testSealsOnTheOptedInWriteAndReopensItLater
#[test]
fn the_first_save_after_the_opt_in_seals_a_key_that_later_processes_find() {
    let host = Host::new(Platform::Linux);
    install_working(&host);
    assert!(!has_key(&host.settings(&[OPT_IN])));
    host.store(&[OPT_IN])
        .set(&github("github"), &secret("hunter2"))
        .unwrap();
    assert!(has_key(&host.settings(&[])));
    assert!(text(&host).contains("AES-256-GCM") && !text(&host).contains("hunter2"));
    let sealed = host.support().join("token-key.cred");
    assert_eq!(mode(&sealed), 0o600);
    let key = fs::read_to_string(&sealed).unwrap();
    let key = key.strip_prefix("SEALED:").unwrap();
    assert_eq!((key.len(), host.redactor.redact(key)), (44, "[REDACTED]".to_owned()));

    let later = host.store(&[]);
    assert_eq!(token(later.as_ref(), &github("github")).as_deref(), Some("hunter2"));
    later.set(&github("work"), &secret("two")).unwrap();
    assert_eq!(fs::read_to_string(&sealed).unwrap(), format!("SEALED:{key}"));
}

#[test]
fn nothing_is_sealed_without_the_exact_opt_in() {
    for variables in [&[][..], &[("KINHIN_TOKEN_SEAL", "1")]] {
        let host = Host::new(Platform::Linux);
        install_working(&host);
        host.store(variables).set(&github("github"), &secret("one")).unwrap();
        assert_eq!(text(&host), r#"{"github-pat":"one"}"#);
        assert!(calls(&host).is_empty());
    }
}

// testUserScopeOnlyFromSystemd256AndTheKeyIsNeverAnArgument
#[test]
fn the_user_scope_is_asked_for_from_systemd_256_and_no_secret_is_an_argument() {
    for (version, scope) in [("256", " --user"), ("300~rc1", ""), ("255", ""), ("250", "")] {
        let host = Host::new(Platform::Linux);
        install(&host, &format!("echo; echo 'systemd {version} (x)'"), ENCRYPT, DECRYPT);
        let store = host.store(&[OPT_IN]);
        store.set(&github("github"), &secret("hunter2")).unwrap();
        let sealed = host.support().join("token-key.cred");
        let name = "--name=kinhin-token-key";
        if version == "300~rc1" {
            assert_eq!(calls(&host), ["--version"], "not a number, so not a version we know");
            continue;
        }
        assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("hunter2"));
        let expected = [
            "--version".to_owned(),
            format!("encrypt {name}{scope} - {}", sealed.display()),
            "--version".to_owned(),
            format!("decrypt {name}{scope} {} -", sealed.display()),
        ];
        assert_eq!(calls(&host), expected);
    }
}

// testAFailingOrMissingToolLeavesThePlainFile, testAHelperThatExitsBeforeReadingKeepsThePlainFile
#[test]
fn where_no_key_can_be_sealed_the_file_stays_plain_and_the_log_says_why() {
    let current = "echo 'systemd 256 (256.1)'";
    let unavailable = "systemd-creds is not available.";
    let half_written = format!(r#"echo half > "$target"; {NO_HOST_KEY}"#);
    let refused = "systemd-creds encrypt failed: Failed to determine local credential key: Permission denied";
    for (version, encrypt, reason) in [
        (current, NO_HOST_KEY, refused),
        (current, half_written.as_str(), refused),
        ("echo 'systemd 249 (249)'", ENCRYPT, unavailable),
        ("echo 'systemd 256'; exit 1", ENCRYPT, unavailable),
        ("echo systemd", ENCRYPT, unavailable),
        ("true", ENCRYPT, unavailable),
    ] {
        let host = Host::new(Platform::Linux);
        install(&host, version, encrypt, DECRYPT);
        let store = host.store(&[OPT_IN]);
        let big = "x".repeat(1 << 20);
        store.set(&github("github"), &secret(&big)).unwrap();
        assert_eq!(token(store.as_ref(), &github("github")), Some(big));
        assert!(!host.support().join("token-key.cred").exists());
        let warning = format!("warn tokens: could not seal a token key with systemd-creds: {reason}");
        assert_eq!(host.logged(), [warning]);
    }
    let host = Host::new(Platform::Linux);
    host.store(&[OPT_IN]).set(&github("github"), &secret("one")).unwrap();
    assert_eq!(text(&host), r#"{"github-pat":"one"}"#, "no tool at all");
}

/// The tool may say what it was given. The key is already known to the redactor then.
#[test]
fn a_tool_that_repeats_the_key_does_not_bring_it_into_the_log() {
    let host = Host::new(Platform::Linux);
    install(&host, "echo 'systemd 256'", "cat >&2; exit 1", DECRYPT);
    host.store(&[OPT_IN]).set(&github("github"), &secret("one")).unwrap();
    assert_eq!(
        host.logged(),
        ["warn tokens: could not seal a token key with systemd-creds: systemd-creds encrypt failed: [REDACTED]"]
    );
}

// testASealedKeyThatWillNotOpenThrowsInsteadOfWritingPlain
#[test]
fn a_sealed_key_that_does_not_open_is_an_error_and_nothing_is_written() {
    let host = Host::new(Platform::Linux);
    install_working(&host);
    host.store(&[OPT_IN]).set(&github("github"), &secret("one")).unwrap();
    let before = text(&host);
    let refuse = |reason: &str| {
        let store = host.store(&[OPT_IN]);
        let errors = [
            store.get(&github("github")).unwrap_err(),
            store.set(&github("work"), &secret("two")).unwrap_err(),
        ];
        for error in errors {
            let StoreError::Tool(message) = error.reason() else {
                panic!("{error:?}");
            };
            let start = format!(
                "systemd-creds decrypt failed for {}: ",
                host.support().join("token-key.cred").display()
            );
            assert!(message.strip_prefix(&start).unwrap().contains(reason), "{message}");
        }
        assert_eq!(text(&host), before);
    };
    install(&host, "echo 'systemd 256'", ENCRYPT, "echo 'no such key' >&2; exit 1");
    refuse("no such key");
    install(&host, "echo 'systemd 256'", ENCRYPT, "true");
    refuse("");
    remove(&host);
    refuse("systemd-creds");
}
