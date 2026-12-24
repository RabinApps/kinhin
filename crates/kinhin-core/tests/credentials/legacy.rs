//! Tokens from before kinhin had its name: `loadStored`, `deleteAll` and `repairAccounts` in Swift. Its tests never run
//! them, because there they would reach the developer's own tokens.

use std::fs;
use std::io::ErrorKind;

use kinhin_core::credentials::{Account, Repaired};
use kinhin_core::paths::Platform;
use kinhin_domain::Redactor;
use kinhin_testkit::os::Call;

use super::token_file::{FILE, text};
use super::{Host, github, secret, token};

const LEGACY_FILE: &str = "tokens-com.orchard.runner.json";

fn host_with_legacy(content: &str) -> Host {
    let host = Host::new(Platform::Linux);
    fs::create_dir(host.support()).unwrap();
    fs::write(host.support().join(LEGACY_FILE), content).unwrap();
    host
}

fn legacy_text(host: &Host) -> String {
    fs::read_to_string(host.support().join(LEGACY_FILE)).unwrap()
}

#[test]
fn a_forge_token_is_moved_at_its_first_read() {
    let host = host_with_legacy(r#"{"github-pat":"old-token","gitea-pat":"other","alerts:ops":"x"}"#);
    let store = host.store(&[]);
    assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("old-token"));
    assert_eq!(text(&host), r#"{"github-pat":"old-token"}"#);
    assert_eq!(legacy_text(&host), r#"{"alerts:ops":"x","gitea-pat":"other"}"#);
    assert_eq!(host.redactor.redact("old-token"), "[REDACTED]");
    assert!(host.logged().is_empty());

    assert_eq!(token(store.as_ref(), &github("work")), None);
    // Old builds had forge tokens only.
    assert_eq!(token(store.as_ref(), &Account::alerts("ops")), None);
}

#[test]
fn a_current_token_wins_over_the_old_one() {
    let host = host_with_legacy(r#"{"github-pat":"old-token"}"#);
    let store = host.store(&[]);
    store.set(&github("github"), &secret("new")).unwrap();
    assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("new"));
    assert_eq!(legacy_text(&host), r#"{"github-pat":"old-token"}"#);
}

#[test]
fn a_move_that_fails_still_gives_the_token_and_keeps_the_old_one() {
    for (nth, warning) in [
        (1, "warn keychain: legacy token migration failed: no storage space"),
        // The rules of the redactor take the first word after "token:" for one, in Swift too.
        (
            2,
            "warn tokens: couldn't remove the github-pat token: [REDACTED] storage space",
        ),
    ] {
        let host = host_with_legacy(r#"{"github-pat":"old-token"}"#);
        host.os.fail(Call::Rename, nth, ErrorKind::StorageFull);
        let store = host.store(&[]);
        assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("old-token"));
        assert_eq!(legacy_text(&host), r#"{"github-pat":"old-token"}"#);
        assert_eq!(host.logged(), [warning]);
        assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("old-token"));
    }
}

#[test]
fn a_damaged_old_file_is_an_error_not_a_missing_token() {
    let host = host_with_legacy("{");
    let store = host.store(&[]);
    let malformed = format!("{LEGACY_FILE} is not a token file (line 1, column 1)");
    assert_eq!(
        store.get(&github("github")).unwrap_err().to_string(),
        format!("couldn't read the github-pat token from the Keychain: {malformed}")
    );
    assert_eq!(store.repair().unwrap_err().to_string(), malformed);
    assert_eq!(store.delete_all().unwrap_err().to_string(), malformed);
}

#[test]
fn repair_reports_old_tokens_that_are_still_used() {
    let host = host_with_legacy(r#"{"github-pat":"old-token","gitea-pat":"other"}"#);
    let store = host.store(&[]);
    store.set(&github("github"), &secret("new")).unwrap();
    let row = |account: &str, is_legacy| Repaired {
        account: account.to_owned(),
        is_legacy,
        is_readable: true,
    };
    assert_eq!(
        store.repair().unwrap(),
        [row("github-pat", false), row("gitea-pat", true)]
    );
    assert_eq!(store.list().unwrap(), ["github-pat"]);
}

#[test]
fn a_reset_removes_all_of_them() {
    let host = host_with_legacy(r#"{"github-pat":"old-token"}"#);
    let store = host.store(&[]);
    store.set(&github("work"), &secret("one")).unwrap();
    store.set(&Account::task("deploy"), &secret("two")).unwrap();
    assert_eq!(
        store.delete_all().unwrap(),
        ["github-pat:work", "task:deploy", "legacy:github-pat"]
    );
    assert_eq!((text(&host), legacy_text(&host)), ("{}".to_owned(), "{}".to_owned()));
    let renames = host.os.count(Call::Rename);
    assert!(store.delete_all().unwrap().is_empty());
    assert_eq!(host.os.count(Call::Rename), renames, "nothing to write");
}

#[test]
fn a_reset_that_fails_says_so() {
    let host = Host::new(Platform::Linux);
    let store = host.store(&[]);
    store.set(&github("work"), &secret("one")).unwrap();
    host.os.fail(Call::Rename, 1, ErrorKind::StorageFull);
    assert_eq!(store.delete_all().unwrap_err().to_string(), "no storage space");
    assert!(host.support().join(FILE).exists());
}
