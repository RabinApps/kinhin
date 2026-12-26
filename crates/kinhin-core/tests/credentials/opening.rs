//! Which store a host gets, and what accounts and places are called.

use kinhin_core::credentials::{Account, CredentialError, Repaired, StoreError, item_noun, open, place};
use kinhin_core::paths::Platform;
use kinhin_domain::{AccountName, ForgeId};

use super::Host;

#[test]
fn a_system_without_a_store_says_so_and_touches_nothing() {
    let other = if cfg!(windows) {
        (Platform::Linux, "Linux")
    } else {
        (Platform::Windows, "Windows")
    };
    for (platform, name) in [(Platform::MacOs, "macOS"), other] {
        let host = Host::new(platform);
        let error = open(host.settings(&[])).err().unwrap();
        let unavailable = StoreError::Unavailable { platform };
        assert_eq!(format!("{:?}", error.reason()), format!("{unavailable:?}"));
        assert!(matches!(error, CredentialError::Store(_)));
        assert_eq!(
            error.to_string(),
            format!("this build of kinhin cannot keep tokens on {name}")
        );
        assert!(!host.support().exists());
    }
}

/// Only opens it: its entries are kinhin's own.
#[cfg(windows)]
#[test]
fn windows_keeps_tokens_in_the_credential_manager() {
    let store = Host::new(Platform::Windows).store(&[]);
    assert_eq!(store.saved_place(), "the Windows Credential Manager");
}

// KeychainAccountNameTests, and the alert, telemetry and task accounts of `TokenStore.swift` and
// `KeychainTaskSecrets.swift`.
#[test]
fn accounts_have_the_keys_and_variables_of_the_swift_engine() {
    let forge = |forge, name: &str| Account::forge(forge, &AccountName::new(name).unwrap());
    for (account, key, variable) in [
        (forge(ForgeId::GitHub, "github"), "github-pat", "KINHIN_TOKEN_GITHUB"),
        (forge(ForgeId::Gitea, "gitea"), "gitea-pat", "KINHIN_TOKEN_GITEA"),
        (
            forge(ForgeId::Forgejo, "forgejo"),
            "forgejo-pat",
            "KINHIN_TOKEN_FORGEJO",
        ),
        (forge(ForgeId::GitHub, "work"), "github-pat:work", "KINHIN_TOKEN_WORK"),
        (forge(ForgeId::Gitea, "work"), "gitea-pat:work", "KINHIN_TOKEN_WORK"),
        (
            forge(ForgeId::Gitea, "github"),
            "gitea-pat:github",
            "KINHIN_TOKEN_GITHUB",
        ),
        (Account::alerts("ops"), "alerts:ops", "KINHIN_TOKEN_ALERTS_OPS"),
        (Account::hyperv(), "hyperv:guest", "KINHIN_TOKEN_HYPERV_GUEST"),
        (
            Account::telemetry("otel.eu"),
            "telemetry:otel.eu",
            "KINHIN_TOKEN_TELEMETRY_OTEL_EU",
        ),
        (
            Account::task("my-api-key"),
            "task:my-api-key",
            "KINHIN_TOKEN_TASK_MY_API_KEY",
        ),
    ] {
        assert_eq!((account.key(), account.variable()), (key, variable));
    }
}

#[test]
fn places_have_the_names_that_swift_gives_them_and_windows_its_own() {
    assert_eq!(place(Platform::MacOs), "the Keychain");
    assert_eq!(item_noun(Platform::MacOs), "Keychain item");
    for (platform, name) in [
        (Platform::Linux, "the token file"),
        (Platform::Windows, "the Windows Credential Manager"),
    ] {
        assert_eq!(place(platform), name);
        assert_eq!(item_noun(platform), "stored item");
    }
}

// KeychainRepairAccountsTests.testLegacyLabelMatchesResetSpelling
#[test]
fn a_legacy_token_is_labelled_as_a_reset_labels_it() {
    for (is_legacy, label) in [(true, "legacy:github-pat"), (false, "github-pat")] {
        let account = "github-pat".to_owned();
        let row = Repaired {
            account,
            is_legacy,
            is_readable: true,
        };
        assert_eq!(row.label(), label);
    }
}
