//! The token file: `TokenFileTests`.

use std::fs;
use std::os::unix::fs::symlink;
use std::path::Path;
use std::sync::mpsc::channel;
use std::thread;

use kinhin_core::credentials::{Account, CredentialError, CredentialStore, StoreError};
use kinhin_core::os::{Os, SystemOs};
use kinhin_core::paths::Platform;
use kinhin_core::state_file::MAX_BYTES;
use kinhin_domain::{CategorizedError, ErrorCategory, Redactor};
use kinhin_testkit::os::Call;

use super::{Host, github, secret, token};

pub(crate) const FILE: &str = "tokens-com.kinhin.runner.json";
pub(crate) const KEY: (&str, &str) = ("KINHIN_TOKEN_KEY", "s3cret-material");

pub(crate) fn text(host: &Host) -> String {
    fs::read_to_string(host.support().join(FILE)).unwrap()
}

pub(crate) fn mode(path: &Path) -> u32 {
    SystemOs.metadata(path).unwrap().mode
}

/// A host whose token file holds `content`.
fn host_with(content: impl AsRef<[u8]>) -> Host {
    let host = Host::new(Platform::Linux);
    fs::create_dir(host.support()).unwrap();
    fs::write(host.support().join(FILE), content).unwrap();
    host
}

// testStoresReplacesAndRemovesTokensInAnOwnerOnlyFile
#[test]
fn tokens_are_stored_replaced_and_removed_in_an_owner_only_file() {
    let host = Host::new(Platform::Linux);
    let store = host.store(&[]);
    assert!(store.list().unwrap().is_empty());
    assert_eq!(token(store.as_ref(), &github("github")), None);
    assert!(!host.support().exists(), "reading creates nothing");

    store.set(&github("github"), &secret("one")).unwrap();
    store.set(&github("work"), &secret("two/\"é")).unwrap();
    store.set(&github("github"), &secret("three")).unwrap();
    assert_eq!(text(&host), r#"{"github-pat":"three","github-pat:work":"two\/\"é"}"#);
    assert_eq!(mode(&host.support().join(FILE)), 0o600);
    assert_eq!(mode(&host.support()), 0o700);
    assert_eq!(token(store.as_ref(), &github("work")).as_deref(), Some("two/\"é"));

    for _ in 0..2 {
        store.delete(&github("work")).unwrap();
        assert_eq!(store.list().unwrap(), ["github-pat"]);
    }
    let names = fs::read_dir(host.support()).unwrap();
    assert_eq!(names.count(), 2, "the file and its lock");
}

#[test]
fn every_token_read_or_stored_is_masked_from_then_on() {
    let host = host_with(r#"{"task:deploy":"stored-token"}"#);
    let store = host.store(&[]);
    store.set(&Account::alerts("ops"), &secret("entered-token")).unwrap();
    assert_eq!(
        host.redactor.redact("entered-token stored-token"),
        "[REDACTED] stored-token"
    );
    assert_eq!(
        token(store.as_ref(), &Account::task("deploy")).as_deref(),
        Some("stored-token")
    );
    assert_eq!(host.redactor.redact("stored-token"), "[REDACTED]");
}

// `injectedToken` in TokenStore+Environment.swift.
#[test]
fn a_variable_wins_over_the_file_unless_it_is_blank() {
    let host = host_with(r#"{"github-pat:work":"from-file","alerts:ops":"alert-file"}"#);
    let variables = [
        ("KINHIN_TOKEN_WORK", " injected-token\n"),
        ("KINHIN_TOKEN_ALERTS_OPS", " "),
    ];
    let store = host.store(&variables);
    assert_eq!(
        token(store.as_ref(), &github("work")).as_deref(),
        Some("injected-token")
    );
    assert_eq!(host.redactor.redact("injected-token"), "[REDACTED]");
    assert_eq!(
        token(store.as_ref(), &Account::alerts("ops")).as_deref(),
        Some("alert-file")
    );
}

// testTightensALooseFileAndNeverOverwritesAMalformedOne
#[test]
fn a_file_that_is_open_to_others_is_closed_when_it_is_read() {
    let host = host_with(r#"{"github-pat":"one"}"#);
    let path = host.support().join(FILE);
    SystemOs.set_mode(&path, 0o644).unwrap();
    assert_eq!(
        token(host.store(&[]).as_ref(), &github("github")).as_deref(),
        Some("one")
    );
    assert_eq!(mode(&path), 0o600);
}

#[test]
fn a_file_that_is_not_ours_is_an_error_and_is_never_overwritten() {
    let sealed = |version, algorithm, data| format!(r#"{{"v":{version},"alg":"{algorithm}","data":"{data}"}}"#);
    for (content, message) in [
        (String::new(), "is not a token file (line 1, column 0)"),
        ("not json".into(), "is not a token file (line 1, column 2)"),
        (
            r#"{"github-pat":"hunter2-to"#.into(),
            "is not a token file (line 1, column 25)",
        ),
        (r#""hunter2-token""#.into(), "is not a token file (line 1, column 15)"),
        (r#"["hunter2-token"]"#.into(), "is not a token file (line 1, column 0)"),
        (
            r#"{"github-pat":["hunter2-token"]}"#.into(),
            "is not a token file (line 1, column 14)",
        ),
        (
            r#"{"hunter2-token":1}"#.into(),
            "is not a token file (line 1, column 18)",
        ),
        (
            sealed(2, "AES-256-GCM", "AAAA"),
            "is encrypted in a format that this version of kinhin does not know",
        ),
        (
            sealed(1, "ROT13", "AAAA"),
            "is encrypted in a format that this version of kinhin does not know",
        ),
        (
            sealed(1, "AES-256-GCM", "*"),
            "is encrypted in a format that this version of kinhin does not know",
        ),
        (
            sealed(1, "AES-256-GCM", "AAAA"),
            "cannot be decrypted: the key is not the one it was encrypted with, or the file is damaged",
        ),
        (
            sealed(1, "AES-256-GCM", "AAAAAAAAAAAAAAAAAAAA"),
            "cannot be decrypted: the key is not the one it was encrypted with, or the file is damaged",
        ),
    ] {
        let host = host_with(&content);
        let store = host.store(&[KEY]);
        let errors = [
            store.list().unwrap_err(),
            store.set(&github("github"), &secret("two")).unwrap_err(),
            store.delete(&github("github")).unwrap_err(),
            store.repair().unwrap_err(),
            store.delete_all().unwrap_err(),
        ];
        for error in &errors {
            assert_eq!(error.to_string(), format!("{FILE} {message}"), "{content}");
            assert_eq!(error.category(), ErrorCategory::Other);
        }
        let error = store.get(&github("github")).unwrap_err();
        assert_eq!(
            error.to_string(),
            format!("couldn't read the github-pat token from the Keychain: {FILE} {message}")
        );
        assert_eq!(error.category(), ErrorCategory::Auth);
        assert!(
            !format!("{error:?} {errors:?} {:?}", host.logged()).contains("hunter2"),
            "{content}"
        );
        assert_eq!(text(&host), content);
    }
}

// testEncryptsWithAKeyMigratesPlainFilesAndNeverDowngrades, testTheSaveMessageSaysWhetherTheFileIsEncrypted
#[test]
fn a_key_encrypts_the_whole_file_at_the_next_save_and_it_never_becomes_plain_again() {
    let host = Host::new(Platform::Linux);
    let plain = host.store(&[]);
    plain.set(&github("github"), &secret("one")).unwrap();
    assert_eq!(
        plain.saved_place(),
        "the token file (only you can read it; it is not encrypted, set KINHIN_TOKEN_KEY_FILE to encrypt it)"
    );

    let store = host.store(&[KEY]);
    assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("one"));
    assert_eq!(text(&host), r#"{"github-pat":"one"}"#, "reading does not rewrite it");
    store.set(&github("work"), &secret("two")).unwrap();
    let encrypted = text(&host);
    assert!(encrypted.starts_with(r#"{"alg":"AES-256-GCM","data":""#), "{encrypted}");
    assert!(
        !encrypted.contains("\"one\"") && !encrypted.contains("github-pat"),
        "{encrypted}"
    );
    assert_eq!(store.saved_place(), "the token file (encrypted)");
    assert_eq!(mode(&host.support().join(FILE)), 0o600);
    assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("one"));
    assert_eq!(host.redactor.redact(KEY.1), "[REDACTED]");

    let refused = |store: &dyn CredentialStore| {
        let errors = [
            store.get(&github("github")).unwrap_err(),
            store.set(&github("new"), &secret("three")).unwrap_err(),
        ];
        assert_eq!(text(&host), encrypted);
        errors
    };
    for error in refused(host.store(&[("KINHIN_TOKEN_KEY", "other-material")]).as_ref()) {
        assert!(matches!(error.reason(), StoreError::WrongKey { .. }), "{error}");
        assert!(!format!("{error:?}{error}").contains("material"));
    }
    for error in refused(host.store(&[("KINHIN_TOKEN_KEY", "")]).as_ref()) {
        assert!(matches!(error.reason(), StoreError::Locked { .. }), "{error:?}");
        assert!(error.to_string().ends_with(
            "tokens-com.kinhin.runner.json is encrypted and its key is missing; set KINHIN_TOKEN_KEY or \
             KINHIN_TOKEN_KEY_FILE, or restore ~/.config/kinhin/token-key."
        ));
    }
}

#[test]
fn equal_content_is_encrypted_differently_each_time() {
    let host = Host::new(Platform::Linux);
    let store = host.store(&[KEY]);
    store.set(&github("github"), &secret("one")).unwrap();
    let first = text(&host);
    store.set(&github("github"), &secret("one")).unwrap();
    assert_ne!(text(&host), first, "a nonce is never used twice");
}

#[test]
fn a_directory_or_file_of_another_user_is_refused() {
    let host = host_with(r#"{"github-pat":"one"}"#);
    let store = host.store(&[]);
    host.os.act_as(501);
    host.os.report_owner(502);
    let error = store.set(&github("github"), &secret("two")).unwrap_err();
    assert!(
        matches!(error, CredentialError::Store(StoreError::Denied(_))),
        "{error:?}"
    );
    assert_eq!(
        error.to_string(),
        "a private directory belongs to another user (uid 502); not using it"
    );
    // What the system says when the file is someone else's.
    host.os.fail(Call::SetMode, 1, std::io::ErrorKind::PermissionDenied);
    let error = store.get(&github("github")).unwrap_err();
    assert!(matches!(error.reason(), StoreError::Denied(_)), "{error:?}");
    assert_eq!(text(&host), r#"{"github-pat":"one"}"#);
}

#[test]
fn a_symbolic_link_is_read_through_and_replaced_by_a_save() {
    let host = host_with("");
    let path = host.support().join(FILE);
    let target = host.root.path().join("elsewhere.json");
    fs::write(&target, r#"{"github-pat":"one"}"#).unwrap();
    fs::remove_file(&path).unwrap();
    symlink(&target, &path).unwrap();
    let store = host.store(&[]);
    assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("one"));

    store.set(&github("github"), &secret("two")).unwrap();
    assert!(!path.is_symlink());
    assert_eq!(text(&host), r#"{"github-pat":"two"}"#);
    assert_eq!(fs::read_to_string(&target).unwrap(), r#"{"github-pat":"one"}"#);

    // One that leads nowhere is no file, as in Swift.
    fs::remove_file(&path).unwrap();
    symlink(host.root.path().join("missing"), &path).unwrap();
    assert!(store.list().unwrap().is_empty());
}

#[test]
fn a_directory_or_a_file_without_end_is_refused() {
    let host = host_with("");
    let path = host.support().join(FILE);
    fs::File::create(&path).unwrap().set_len(MAX_BYTES + 1).unwrap();
    let store = host.store(&[]);
    let error = store.list().unwrap_err();
    assert_eq!(error.to_string(), "67108865 bytes is over the 67108864-byte limit");
    fs::remove_file(&path).unwrap();
    fs::create_dir(&path).unwrap();
    assert_eq!(store.list().unwrap_err().to_string(), "not a regular file");
    assert!(store.saved_place().contains("not encrypted"));
    SystemOs.set_mode(&path, 0o700).unwrap();
}

/// The second writer starts when the first has read the file and is about to replace it. Without the lock the second would
/// finish first and its token would be lost.
#[test]
fn a_second_writer_waits_so_that_neither_change_is_lost() {
    let host = Host::new(Platform::Linux);
    let store = host.store(&[]);
    let rival = host.store(&[]);
    let (started, rival_thread) = channel();
    host.os.before(Call::Rename, 1, move || {
        let (locking, is_locking) = channel();
        let writing = thread::spawn(move || {
            locking.send(()).unwrap();
            rival.set(&github("rival"), &secret("two")).unwrap();
        });
        is_locking.recv().unwrap();
        started.send(writing).unwrap();
    });

    store.set(&github("github"), &secret("one")).unwrap();
    rival_thread.recv().unwrap().join().unwrap();

    assert_eq!(text(&host), r#"{"github-pat":"one","github-pat:rival":"two"}"#);
    let lock = host.support().join(format!("{FILE}.lock"));
    assert_eq!(mode(&lock), 0o600);
    assert_eq!(host.os.count(Call::LockExclusive), 2);
}

#[test]
fn many_writers_at_once_keep_every_token() {
    let host = Host::new(Platform::Linux);
    thread::scope(|scope| {
        for writer in 0..4 {
            let store = host.store(&[KEY]);
            scope.spawn(move || {
                for number in 0..5 {
                    let account = Account::task(&format!("{writer}-{number}"));
                    store.set(&account, &secret("value")).unwrap();
                }
            });
        }
    });
    assert_eq!(host.store(&[KEY]).list().unwrap().len(), 20);
}
