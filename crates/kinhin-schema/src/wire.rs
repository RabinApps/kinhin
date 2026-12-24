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
