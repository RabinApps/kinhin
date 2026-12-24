//! The machine refuses one call, whichever it is: a full disk, a failing one, a refused permission.

use std::fs;
use std::io::ErrorKind;

use kinhin_core::credentials::encryption::turn_on;
use kinhin_core::credentials::{CredentialError, StoreError};
use kinhin_core::paths::Platform;
use kinhin_testkit::os::Call;

use super::fake_creds::{ENCRYPT, NO_HOST_KEY, OPT_IN, install, install_working};
use super::token_file::{FILE, KEY, text};
use super::{Host, github, secret, token};

/// Every call that a write makes and whose failure it can see. A failed `Metadata` reads as "no file", as in Swift.
const CALLS: [Call; 9] = [
    Call::Open,
    Call::Read,
    Call::Write,
    Call::Rename,
    Call::CreateDir,
    Call::SetMode,
    Call::SetFileMode,
    Call::FileMetadata,
    Call::Random,
];

fn names(host: &Host) -> Vec<String> {
    let entries = fs::read_dir(host.support()).unwrap();
    let mut names: Vec<_> = entries
        .map(|entry| entry.unwrap().file_name().into_string().unwrap())
        .collect();
    names.sort();
    names
}

#[test]
fn a_refused_call_fails_the_save_and_leaves_the_stored_tokens_as_they_were() {
    let mut failed = 0;
    for call in CALLS.into_iter().chain([Call::LockExclusive]) {
        for nth in 1.. {
            let host = Host::new(Platform::Linux);
            let store = host.store(&[KEY]);
            store.set(&github("github"), &secret("one")).unwrap();
            let before = text(&host);
            let made = host.os.count(call);
            host.os.fail(call, nth, ErrorKind::StorageFull);

            let result = store.set(&github("github"), &secret("two"));
            if host.os.count(call) < made + nth {
                break;
            }
            let error = result.unwrap_err();
            assert!(
                matches!(error, CredentialError::Store(StoreError::File(_))),
                "{call:?} {error:?}"
            );
            assert_eq!(text(&host), before, "{call:?} {nth}");
            assert_eq!(
                names(&host),
                [FILE.to_owned(), format!("{FILE}.lock")],
                "{call:?} {nth}"
            );
            failed += 1;
        }
    }
    assert!(failed >= 8, "{failed}");
}

#[test]
fn a_directory_that_cannot_be_made_fails_the_save() {
    let host = Host::new(Platform::Linux);
    host.os.fail(Call::CreateDir, 1, ErrorKind::PermissionDenied);
    let error = host.store(&[]).set(&github("github"), &secret("one")).unwrap_err();
    assert!(matches!(error.reason(), StoreError::Denied(_)), "{error:?}");
}

/// Sealing is best effort: whatever fails there, the save either works or changes nothing.
#[test]
fn a_refused_call_while_a_key_is_sealed_never_loses_a_token() {
    let mut plain = 0;
    for call in CALLS.into_iter().chain([Call::LockExclusive]) {
        for nth in 1.. {
            let host = Host::new(Platform::Linux);
            install_working(&host);
            host.store(&[]).set(&github("github"), &secret("one")).unwrap();
            let made = host.os.count(call);
            host.os.fail(call, nth, ErrorKind::StorageFull);

            let store = host.store(&[OPT_IN]);
            let result = store.set(&github("github"), &secret("two"));
            if host.os.count(call) < made + nth {
                break;
            }
            let expected = if result.is_ok() { "two" } else { "one" };
            assert_eq!(
                token(store.as_ref(), &github("github")).as_deref(),
                Some(expected),
                "{call:?} {nth}"
            );
            if result.is_ok() && text(&host).contains("two") {
                let warning = "warn tokens: could not seal a token key with systemd-creds: no storage space";
                assert!(host.logged().contains(&warning.to_owned()), "{:?}", host.logged());
                plain += 1;
            }
        }
    }
    assert!(plain >= 3, "{plain}");
}

#[test]
fn a_refused_call_while_encryption_is_turned_on_leaves_no_copy_of_the_key() {
    let mut failed = 0;
    for call in CALLS.into_iter().chain([Call::RemoveFile]) {
        for nth in 1.. {
            let host = Host::new(Platform::Linux);
            // Seals a key that does not open, so that the sealed file has to be removed.
            install(&host, "echo 'systemd 256'", ENCRYPT, NO_HOST_KEY);
            let home = host.root.path().join("home").into_os_string().into_string().unwrap();
            let settings = host.settings(&[("HOME", &home)]);
            host.os.fail(call, nth, ErrorKind::StorageFull);

            let result = turn_on(&settings);
            if host.os.count(call) < nth {
                break;
            }
            let folder = host.root.path().join("home/.config/kinhin");
            let left = fs::read_dir(&folder).map(Iterator::count).unwrap_or_default();
            if result.is_err() {
                assert_eq!(left, 0, "{call:?} {nth}");
                failed += 1;
            } else if left > 1 {
                assert_eq!(call, Call::RemoveFile);
                let warning = "warn tokens: removing a temporary file failed: no storage space";
                assert_eq!(host.logged().last().unwrap(), warning);
            }
        }
    }
    assert!(failed >= 6, "{failed}");
}
