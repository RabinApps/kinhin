//! What may stand in an address as it is. The rest is encoded, so that a value cannot aim the request elsewhere.

use kinhin_domain::ForgeId;
use percent_encoding::{AsciiSet, NON_ALPHANUMERIC, utf8_percent_encode};

use crate::Error;

/// What a query value may hold as it is. It cannot add a parameter or end the query.
pub(crate) const QUERY_VALUE: &AsciiSet = &NON_ALPHANUMERIC.remove(b'-').remove(b'.').remove(b'_').remove(b'~');
/// What `URLComponents` leaves as it is in a path.
pub(crate) const PATH: &AsciiSet = &QUERY_VALUE
    .remove(b'!')
    .remove(b'$')
    .remove(b'&')
    .remove(b'\'')
    .remove(b'(')
    .remove(b')')
    .remove(b'*')
    .remove(b'+')
    .remove(b',')
    .remove(b'/')
    .remove(b':')
    .remove(b'=')
    .remove(b'@');

/// `name`, which `forge` answered with, as one part of a path. An address drops the parts `.` and `..`, however they are
/// written.
pub(crate) fn segment(forge: ForgeId, name: &str) -> Result<String, Error> {
    if matches!(name, "" | "." | "..") {
        let what = "a name in the answer is not usable in an address";
        return Err(Error::UnusableAnswer { forge, what });
    }
    Ok(utf8_percent_encode(name, QUERY_VALUE).to_string())
}

/// `id`, an id that `forge` answered with, when it has only letters, digits, `-` and `_`. Anything else could lead the
/// request elsewhere. `what` says what is wrong then.
pub(crate) fn identifier<'a>(forge: ForgeId, id: &'a str, what: &'static str) -> Result<&'a str, Error> {
    let is_plain = |byte: u8| byte.is_ascii_alphanumeric() || matches!(byte, b'-' | b'_');
    if id.is_empty() || !id.bytes().all(is_plain) {
        return Err(Error::UnusableAnswer { forge, what });
    }
    Ok(id)
}

#[cfg(test)]
mod tests {
    use super::*;

    // BuildkiteClient.url
    #[test]
    fn what_an_answer_names_cannot_lead_elsewhere() {
        let forge = ForgeId::Buildkite;
        assert_eq!(segment(forge, "a b/../c?#%").unwrap(), "a%20b%2F..%2Fc%3F%23%25");
        for bad in ["", ".", ".."] {
            assert!(segment(forge, bad).is_err(), "{bad}");
        }
    }

    // ForgePathIDTests
    #[test]
    fn an_id_cannot_lead_elsewhere() {
        let forge = ForgeId::Buildkite;
        assert_eq!(identifier(forge, "0190-a_B", "").unwrap(), "0190-a_B");
        for bad in ["", "a/b", "..", "a%2fb", "é"] {
            assert!(identifier(forge, bad, "").is_err(), "{bad}");
        }
    }
}
