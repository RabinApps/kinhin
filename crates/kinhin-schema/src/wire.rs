//! Values whose JSON form is not what their meaning suggests. Each encoding is its own type, so a wrong one does not
//! compile.

use std::fmt;

use base64::{Engine, engine::general_purpose::STANDARD};
use serde::{Deserialize, Serialize};

/// Why text or a number is not a valid wire value.
#[derive(Clone, Copy, Debug, Eq, PartialEq, thiserror::Error)]
pub enum WireError {
    /// Not standard, padded base64.
    #[error("not base64 text")]
    Base64,
    /// Not of the form `2026-12-20T16:41:32Z`.
    #[error("not a UTC date with whole seconds, such as 2026-12-20T16:41:32Z")]
    Iso8601,
    /// Infinite or not a number, which JSON cannot hold.
    #[error("not a finite number of seconds")]
    NotFinite,
}

/// A date as Swift encodes it by default: a JSON number of seconds since 2001-01-01T00:00:00Z.
#[derive(Clone, Copy, Debug, Deserialize, PartialEq, PartialOrd, Serialize)]
#[serde(try_from = "f64", into = "f64")]
pub struct ReferenceDate(f64);

impl ReferenceDate {
    /// Seconds since 2001-01-01T00:00:00Z.
    #[must_use]
    pub const fn seconds(self) -> f64 {
        self.0
    }
}

impl TryFrom<f64> for ReferenceDate {
    type Error = WireError;

    fn try_from(seconds: f64) -> Result<Self, WireError> {
        if seconds.is_finite() {
            Ok(Self(seconds))
        } else {
            Err(WireError::NotFinite)
        }
    }
}

impl From<ReferenceDate> for f64 {
    fn from(date: ReferenceDate) -> Self {
        date.0
    }
}

/// A date as ISO 8601 text in UTC with whole seconds. On the wire only `bench_status` uses it.
///
/// Values order by time, because the text has a fixed width.
#[derive(Clone, Debug, Deserialize, Eq, Hash, Ord, PartialEq, PartialOrd, Serialize)]
#[serde(try_from = "String", into = "String")]
pub struct Iso8601Date(String);

impl Iso8601Date {
    /// The text, such as `2026-12-20T16:41:32Z`.
    #[must_use]
    pub fn as_str(&self) -> &str {
        &self.0
    }
}

impl TryFrom<String> for Iso8601Date {
    type Error = WireError;

    /// Checks the form only: `2026-02-31T00:00:00Z` passes, as it does in the schema.
    fn try_from(text: String) -> Result<Self, WireError> {
        const FORM: &str = "0000-00-00T00:00:00Z";
        let fits = text.len() == FORM.len()
            && text.bytes().zip(FORM.bytes()).all(|(byte, form)| match form {
                b'0' => byte.is_ascii_digit(),
                _ => byte == form,
            });
        if fits { Ok(Self(text)) } else { Err(WireError::Iso8601) }
    }
}

impl From<Iso8601Date> for String {
    fn from(date: Iso8601Date) -> Self {
        date.0
    }
}

/// An envelope's payload: a JSON document that crosses the wire as base64 text, not as a nested object.
///
/// It holds the document's bytes and does not parse them. A payload can carry a token, so `Debug` shows only its size.
#[derive(Clone, Deserialize, Eq, PartialEq, Serialize)]
#[serde(try_from = "String", into = "String")]
pub struct Base64Json(Vec<u8>);

impl Base64Json {
    /// Wraps the UTF-8 bytes of a JSON document.
    #[must_use]
    pub const fn from_document(json: Vec<u8>) -> Self {
        Self(json)
    }

    /// The UTF-8 bytes of the JSON document.
    #[must_use]
    pub fn document(&self) -> &[u8] {
        &self.0
    }
}

impl TryFrom<String> for Base64Json {
    type Error = WireError;

    fn try_from(text: String) -> Result<Self, WireError> {
        STANDARD.decode(text).map(Self).map_err(|_| WireError::Base64)
    }
}

impl From<Base64Json> for String {
    fn from(payload: Base64Json) -> Self {
        STANDARD.encode(payload.0)
    }
}

impl fmt::Debug for Base64Json {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "Base64Json({} bytes)", self.0.len())
    }
}

/// A token inside a request. `Debug` does not show it.
#[derive(Clone, Deserialize, Eq, PartialEq, Serialize)]
#[serde(transparent)]
pub struct SecretText(String);

impl SecretText {
    /// Wraps a secret.
    #[must_use]
    pub const fn new(secret: String) -> Self {
        Self(secret)
    }

    /// The secret itself. Never log it.
    #[must_use]
    pub fn expose(&self) -> &str {
        &self.0
    }
}

impl fmt::Debug for SecretText {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("SecretText(redacted)")
    }
}

#[cfg(test)]
mod tests {
    use serde_json::{from_value, json, to_value};

    use super::*;

    #[test]
    fn a_reference_date_is_a_json_number() {
        let date: ReferenceDate = from_value(json!(800_000_000.5)).unwrap();
        assert!((date.seconds() - 800_000_000.5).abs() < f64::EPSILON);
        assert_eq!(to_value(date).unwrap(), json!(800_000_000.5));
        assert!(
            from_value::<ReferenceDate>(json!(818_692_800)).is_ok(),
            "Swift writes whole seconds as an integer"
        );
        assert!(from_value::<ReferenceDate>(json!("2026-12-20T16:41:32Z")).is_err());
    }

    #[test]
    fn a_reference_date_is_finite() {
        for seconds in [f64::NAN, f64::INFINITY, f64::NEG_INFINITY] {
            assert_eq!(ReferenceDate::try_from(seconds), Err(WireError::NotFinite));
        }
        assert_eq!(WireError::NotFinite.to_string(), "not a finite number of seconds");
    }

    #[test]
    fn an_iso_date_is_utc_text_with_whole_seconds() {
        let date: Iso8601Date = from_value(json!("2026-12-20T16:41:32Z")).unwrap();
        assert_eq!(date.as_str(), "2026-12-20T16:41:32Z");
        assert_eq!(to_value(&date).unwrap(), json!("2026-12-20T16:41:32Z"));

        for text in [
            "",
            "2026-12-20",
            "2026-12-20T16:41:32.5Z",
            "2026-12-20T16:41:32+",
            "2026-12-2xT16:41:32Z",
        ] {
            let error = from_value::<Iso8601Date>(json!(text)).unwrap_err();
            assert_eq!(error.to_string(), WireError::Iso8601.to_string(), "{text}");
        }
        assert!(from_value::<Iso8601Date>(json!(818_692_800)).is_err());
    }

    #[test]
    fn a_payload_is_base64_text_of_the_document() {
        let payload = Base64Json::from_document(br#"{"includeUsage":false}"#.to_vec());
        let text = json!("eyJpbmNsdWRlVXNhZ2UiOmZhbHNlfQ==");
        assert_eq!(to_value(&payload).unwrap(), text);
        assert_eq!(from_value::<Base64Json>(text).unwrap().document(), payload.document());
    }

    #[test]
    fn a_payload_that_is_not_base64_text_is_rejected() {
        let error = from_value::<Base64Json>(json!("{}")).unwrap_err();
        assert_eq!(error.to_string(), "not base64 text");
        assert!(
            from_value::<Base64Json>(json!({"includeUsage": false})).is_err(),
            "a nested object is not a payload"
        );
    }

    #[test]
    fn debug_output_never_shows_a_secret() {
        let secret = SecretText::new("ghp_example".to_owned());
        assert_eq!(secret.expose(), "ghp_example");
        assert_eq!(format!("{secret:?}"), "SecretText(redacted)");
        assert_eq!(to_value(&secret).unwrap(), json!("ghp_example"));

        let payload = Base64Json::from_document(br#"{"pat":"ghp_example"}"#.to_vec());
        assert_eq!(format!("{payload:?}"), "Base64Json(21 bytes)");
    }
}
