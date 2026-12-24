//! The other spellings of a credential that a server can echo: percent-encoded, and inside the base64 of a
//! `Basic user:token` header. Ported from `SecretForms.swift`.

use std::collections::BTreeSet;
use std::fmt::Write;

use base64::{Engine, engine::general_purpose::STANDARD};

/// Every other form of `secret`.
pub(super) fn derived_forms(secret: &str) -> BTreeSet<String> {
    let mut forms = base64_cores(secret);
    // In either case of the hex digits, and with only what a query must encode.
    let strict = percent_encoded(secret, |_| false);
    forms.insert(with_lowercase_escapes(&strict));
    forms.insert(strict);
    forms.insert(percent_encoded(secret, |byte| b"!$&'()*+,/:;=?@".contains(&byte)));
    forms.remove(secret);
    forms
}

/// Encodes everything but the unreserved characters and what `is_kept`.
fn percent_encoded(secret: &str, is_kept: impl Fn(u8) -> bool) -> String {
    secret.bytes().fold(String::new(), |mut encoded, byte| {
        if byte.is_ascii_alphanumeric() || b"-._~".contains(&byte) || is_kept(byte) {
            encoded.push(char::from(byte));
        } else {
            // Writing to a `String` cannot fail.
            let _ = write!(encoded, "%{byte:02X}");
        }
        encoded
    })
}

fn with_lowercase_escapes(encoded: &str) -> String {
    let mut parts = encoded.split('%');
    let first = parts.next().unwrap_or_default().to_owned();
    parts.fold(first, |text, part| {
        let (digits, rest) = part.split_at_checked(2).unwrap_or((part, ""));
        text + "%" + &digits.to_ascii_lowercase() + rest
    })
}

/// The user in front of the token is not known here, but it only shifts the token by 0, 1 or 2 bytes against base64's
/// groups of 3. For each shift, the characters that depend on the token alone; the one on either side holds at most 4 of
/// its bits.
fn base64_cores(secret: &str) -> BTreeSet<String> {
    let cores = (0..3).map(|shift| {
        let mut bytes = vec![0; shift];
        bytes.extend(secret.bytes());
        let first = (shift * 8).div_ceil(6);
        let end = bytes.len() * 8 / 6;
        let encoded = STANDARD.encode(bytes);
        encoded.get(first..end).unwrap_or_default().to_owned()
    });
    cores
        .flat_map(|core| [core.replace('+', "-").replace('/', "_"), core])
        .collect()
}
