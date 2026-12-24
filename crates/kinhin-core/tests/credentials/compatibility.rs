//! Files that the other engine writes. Swift has no fixture of an encrypted file, so these were made with Python's
//! `cryptography` 50.0.1 from the format in `docs/state-format.md`; `openssl kdf` derived the same key. That what Rust
//! writes is the same, byte by byte, is a test in `envelope.rs`.

use std::fs;

use kinhin_core::credentials::Account;
use kinhin_core::paths::Platform;

use super::{Host, github, token};

const DATA: &str = "AAECAwQFBgcICQoLftVk55ueq7S9C82/nEwAER1EkFqG12ivj/agQf/s6wwkkbVNfk+nFoFN8fiyXDSRMznaSbCk";

fn host_with(content: &str) -> Host {
    let host = Host::new(Platform::Linux);
    fs::create_dir(host.support()).unwrap();
    fs::write(host.support().join("tokens-com.kinhin.runner.json"), content).unwrap();
    host
}

#[test]
fn an_encrypted_file_opens_however_its_json_is_spelled() {
    let escaped = DATA.replace('/', "\\/");
    for content in [
        // JSONEncoder with sorted keys, as Swift writes it.
        format!(r#"{{"alg":"AES-256-GCM","data":"{escaped}","v":1}}"#),
        // As the documentation shows it.
        format!(r#"{{"v": 1, "alg": "AES-256-GCM", "data": "{DATA}"}}"#),
        // A later version may add members.
        format!("{{\n  \"data\": \"{DATA}\",\n  \"v\": 1, \"note\": null, \"alg\": \"AES-256-GCM\"\n}}\n"),
    ] {
        let host = host_with(&content);
        let store = host.store(&[("KINHIN_TOKEN_KEY", "s3cret")]);
        assert_eq!(store.list().unwrap(), ["gitea-pat", "github-pat"], "{content}");
        assert_eq!(token(store.as_ref(), &github("github")).as_deref(), Some("one"));
    }
}

#[test]
fn escapes_and_characters_beyond_ascii_survive_encryption() {
    let data = "ZGVmZ2hpamtsbW5voM5P8qAxsq+dIKmzIR+yuHJ1O9ogMv/ba5c/1qP5FqLiKgN/wZeKgtDhfsLAc82+q+b+Zits1wDRu/DRvjGOgtxvzB5mr\
                FIGehRpFOojMoSeaByNk0vHVMBeaFuPbHJ1ig==";
    let host = host_with(&format!(r#"{{"alg":"AES-256-GCM","data":"{data}","v":1}}"#));
    let key = host.root.path().join("key");
    fs::write(&key, "filekey\n").unwrap();
    let store = host.store(&[("KINHIN_TOKEN_KEY_FILE", key.to_str().unwrap())]);
    for (account, expected) in [
        (Account::alerts("ops"), "a/b\"c"),
        (github("work"), "grüß 🔑"),
        (Account::task("key"), "line\nbreak"),
    ] {
        assert_eq!(token(store.as_ref(), &account).as_deref(), Some(expected));
    }
}

/// An account may be called like a member of the envelope: its token is a text, and the version is a number.
#[test]
fn a_plain_file_with_the_names_of_an_envelope_is_plain() {
    let host = host_with(r#"{"v":"1","alg":"AES-256-GCM","data":"AAAA"}"#);
    assert_eq!(host.store(&[]).list().unwrap(), ["alg", "data", "v"]);
}
