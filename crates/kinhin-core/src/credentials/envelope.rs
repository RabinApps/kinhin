//! The encrypted form of the token file: `{"v":1,"alg":"AES-256-GCM","data":"<base64>"}`, where the data are a nonce of
//! 12 bytes, the ciphertext and a tag of 16 bytes. The Swift engine reads and writes the same.

use aes_gcm::aead::Aead;
use aes_gcm::{Aes256Gcm, KeyInit, Nonce};
use base64::{Engine, engine::general_purpose::STANDARD};
use hkdf::Hkdf;
use kinhin_domain::Secret;
use serde_json::{Map, Value};
use sha2::Sha256;

use super::error::StoreError;

const VERSION: i64 = 1;
const ALGORITHM: &str = "AES-256-GCM";
const KEY_INFO: &[u8] = b"kinhin token file v1";
pub(super) const NONCE_LENGTH: usize = 12;

/// What a key is derived from: any bytes, however many.
pub(super) type KeyMaterial = Secret<Vec<u8>>;

/// An encrypted file, not yet opened.
pub(super) struct Envelope {
    version: i64,
    algorithm: String,
    data: String,
}

impl Envelope {
    /// The envelope in `raw`. `None` when it is a plain file, whose values are all texts, or neither of them.
    pub(super) fn parse(raw: &[u8]) -> Option<Self> {
        let value: Value = serde_json::from_slice(raw).ok()?;
        let version = value.get("v").and_then(Value::as_i64);
        let text = |name| value.get(name).and_then(Value::as_str).map(str::to_owned);
        let ((version, algorithm), data) = version.zip(text("alg")).zip(text("data"))?;
        Some(Self {
            version,
            algorithm,
            data,
        })
    }

    /// The nonce, ciphertext and tag. `None` when this version does not know the format.
    pub(super) fn sealed(&self) -> Option<Vec<u8>> {
        let is_known = self.version == VERSION && self.algorithm == ALGORITHM;
        is_known.then(|| STANDARD.decode(&self.data).ok()).flatten()
    }
}

/// Decrypts what [`Envelope::sealed`] returned. `None` when the key is wrong or anything was changed.
pub(super) fn decrypt(sealed: &[u8], key: &KeyMaterial) -> Option<Secret<Vec<u8>>> {
    let (nonce, ciphertext) = sealed.split_first_chunk::<NONCE_LENGTH>()?;
    let plain = cipher(key).and_then(|cipher| cipher.decrypt(&Nonce::from(*nonce), ciphertext).ok());
    plain.map(Secret::new)
}

/// The text of a file that holds `plain` encrypted. A nonce must never be used twice with the same key.
pub(super) fn encrypt(plain: &str, key: &KeyMaterial, nonce: [u8; NONCE_LENGTH]) -> Result<String, StoreError> {
    let ciphertext = cipher(key).and_then(|cipher| cipher.encrypt(&Nonce::from(nonce), plain.as_bytes()).ok());
    let file = ciphertext.map(|ciphertext| {
        let data = STANDARD.encode([nonce.as_slice(), &ciphertext].concat());
        let members = [("v", VERSION.into()), ("alg", ALGORITHM.into()), ("data", data.into())];
        json(members)
    });
    file.ok_or(StoreError::NotEncrypted)
}

/// A JSON object as Swift's `JSONEncoder` writes it, which escapes slashes.
pub(super) fn json<K: Into<String>>(members: impl IntoIterator<Item = (K, Value)>) -> String {
    let members = members.into_iter().map(|(name, value)| (name.into(), value));
    let object = Value::Object(members.collect::<Map<_, _>>());
    object.to_string().replace('/', "\\/")
}

fn cipher(key: &KeyMaterial) -> Option<Aes256Gcm> {
    let mut derived = [0; 32];
    let expanded = Hkdf::<Sha256>::new(None, key.expose()).expand(KEY_INFO, &mut derived);
    expanded.ok().map(|()| Aes256Gcm::new(&derived.into()))
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Made with Python's `cryptography` 50.0.1. That library's `AESGCM` and `HKDF` are OpenSSL's.
    #[test]
    fn it_writes_the_bytes_that_another_implementation_writes() {
        let key = Secret::new(b"s3cret".to_vec());
        let plain = json([("github-pat", "one".into()), ("gitea-pat", "two".into())]);
        assert_eq!(plain, r#"{"gitea-pat":"two","github-pat":"one"}"#);
        let file = encrypt(&plain, &key, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]).unwrap();
        assert_eq!(
            file,
            concat!(
                r#"{"alg":"AES-256-GCM","data":"AAECAwQFBgcICQoLftVk55ueq7S9C82\/nEwAER1EkFqG12ivj\/agQf\/s6wwkkbVNfk"#,
                r#"+nFoFN8fiyXDSRMznaSbCk","v":1}"#
            )
        );
    }

    #[test]
    fn a_change_to_any_byte_is_noticed() {
        let key = Secret::new(b"s3cret".to_vec());
        let file = encrypt("{}", &key, [7; NONCE_LENGTH]).unwrap();
        let sealed = Envelope::parse(file.as_bytes()).and_then(|envelope| envelope.sealed());
        let sealed = sealed.unwrap();
        assert_eq!(decrypt(&sealed, &key).unwrap().expose(), b"{}");
        for position in 0..sealed.len() {
            let mut changed = sealed.clone();
            changed[position] ^= 1;
            assert!(decrypt(&changed, &key).is_none(), "{position}");
            assert!(decrypt(&sealed[..position], &key).is_none(), "{position}");
        }
    }
}
