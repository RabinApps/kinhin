//! The environment as the store, in debug builds: `TokenStoreEnvTests`.
#![cfg(debug_assertions)]

use kinhin_core::credentials::{Account, Environment};
use kinhin_core::paths::Platform;
use kinhin_domain::Redactor;

use super::{Host, github, secret, token};

const MODE: (&str, &str) = ("KINHIN_TOKEN_STORE", "env");

// testLoadReturnsTheTrimmedValue, testMissingEmptyAndBlankReadAsNoToken
#[test]
fn a_token_is_the_trimmed_value_of_its_variable_and_a_blank_one_is_none() {
    let host = Host::new(Platform::MacOs);
    assert_eq!(token(host.store(&[MODE]).as_ref(), &github("work")), None);
    for (value, expected) in [("  ghp_abc123\n", Some("ghp_abc123")), ("", None), ("   \n", None)] {
        let store = host.store(&[MODE, ("KINHIN_TOKEN_WORK", value)]);
        assert_eq!(token(store.as_ref(), &github("work")).as_deref(), expected, "{value:?}");
    }
    assert_eq!(host.redactor.redact("got ghp_abc123."), "got [REDACTED].");
}

// testSavedTokensLastForTheSessionAndBeatTheEnvironment
#[test]
fn a_saved_token_wins_until_it_is_deleted_and_the_variable_stays() {
    let host = Host::new(Platform::Linux);
    let store = host.store(&[MODE, ("KINHIN_TOKEN_WORK", "from-env")]);
    store.set(&github("work"), &secret("typed-in-ui")).unwrap();
    assert_eq!(host.redactor.redact("typed-in-ui"), "[REDACTED]");
    assert_eq!(token(store.as_ref(), &github("work")).as_deref(), Some("typed-in-ui"));

    store.delete(&github("work")).unwrap();
    assert_eq!(token(store.as_ref(), &github("work")).as_deref(), Some("from-env"));
}

// testNothingReachesTheKeychainInEnvironmentMode
#[test]
fn nothing_is_written_and_another_store_does_not_see_it() {
    let host = Host::new(Platform::Linux);
    let store = host.store(&[MODE]);
    store.set(&github("work"), &secret("must-not-persist")).unwrap();
    store.set(&Account::alerts("ops"), &secret("must-not-persist")).unwrap();

    assert!(!host.support().exists());
    assert!(host.os.calls().is_empty());
    assert_eq!(token(host.store(&[MODE]).as_ref(), &github("work")), None);
    assert_eq!(store.saved_place(), "memory, until this process ends");
}

/// A daemon opens the store for each request.
#[test]
fn the_next_store_of_the_same_settings_has_what_was_saved() {
    let host = Host::new(Platform::MacOs);
    let settings = host.settings(&[MODE]);
    let open = || kinhin_core::credentials::open(settings.clone()).unwrap();
    open().set(&github("work"), &secret("typed-in-ui")).unwrap();
    assert_eq!(token(open().as_ref(), &github("work")).as_deref(), Some("typed-in-ui"));
    assert_eq!(host.logged().len(), 2, "each line once: {:?}", host.logged());
    assert_eq!(format!("{:?}", settings.session), "SessionTokens");
}

#[test]
fn a_reset_forgets_what_was_saved_and_there_is_nothing_to_repair() {
    let host = Host::new(Platform::Linux);
    let store = host.store(&[MODE, ("KINHIN_TOKEN_OTHER", "from-env")]);
    store.set(&github("work"), &secret("one")).unwrap();
    store.set(&Account::alerts("ops"), &secret("two")).unwrap();
    assert_eq!(store.list().unwrap(), ["alerts:ops", "github-pat:work"]);
    assert_eq!(store.repair().unwrap(), []);

    assert_eq!(store.delete_all().unwrap(), ["alerts:ops", "github-pat:work"]);
    assert!(store.list().unwrap().is_empty());
    assert_eq!(token(store.as_ref(), &github("work")), None);
    assert_eq!(token(store.as_ref(), &github("other")).as_deref(), Some("from-env"));
}

#[test]
fn the_log_says_once_that_the_environment_is_used_and_that_a_saved_token_will_not_last() {
    let host = Host::new(Platform::MacOs);
    let store = host.store(&[MODE]);
    for text in ["first-token", "second-token"] {
        store.set(&github("work"), &secret(text)).unwrap();
    }
    assert_eq!(
        host.logged(),
        [
            "info keychain: token store: environment (KINHIN_TOKEN_STORE=env, debug build) — the Keychain is not used",
            "warn keychain: environment token mode: tokens entered now last for this run only — set the env var to \
             keep one",
        ]
    );
}

#[test]
fn on_windows_the_log_is_not_about_the_keychain() {
    let host = Host::new(Platform::Windows);
    host.store(&[MODE]);
    assert_eq!(
        host.logged(),
        [
            "info keychain: token store: environment (KINHIN_TOKEN_STORE=env, debug build) — the Windows Credential \
             Manager is not used"
        ]
    );
}

/// Messages must not send someone to a token file that nobody reads.
#[test]
fn the_environment_is_the_place_of_the_tokens() {
    let host = Host::new(Platform::Linux);
    let names = |variables: &[_]| {
        let settings = host.settings(variables);
        (settings.place(), settings.item_noun())
    };
    assert_eq!(names(&[MODE]), ("the environment", "environment variable"));
    assert_eq!(names(&[]), ("the token file", "stored item"));
}

#[test]
fn printing_an_environment_shows_no_value() {
    let environment = Environment::from_iter([("KINHIN_TOKEN_WORK", "ghp_abc123")]);
    assert_eq!(format!("{environment:?}"), r#"{"KINHIN_TOKEN_WORK"}"#);
}
