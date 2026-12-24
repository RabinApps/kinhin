//! Text that was masked before it was kept.

use std::fmt;

use serde::{Deserialize, Serialize};

/// Masks credentials in text. `kinhin-core` implements it: it holds the patterns and the known secrets.
pub trait Redactor {
    /// `text` with every credential replaced.
    fn redact(&self, text: &str) -> String;
}

/// Text that went through a [`Redactor`]. Forge response bodies and guest stderr end up in records and errors, which
/// reach the RPC, the app and Shortcuts, so a plain `String` is not accepted there.
///
/// Reading one from JSON does not mask it again, as in Swift: it was masked before it was written.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(transparent)]
pub struct RedactedText(String);

impl RedactedText {
    /// Masks `raw`. Cut a long text only after masking it: a cut through a token leaves a piece nothing recognises.
    #[must_use]
    pub fn new(raw: &str, redactor: &dyn Redactor) -> Self {
        Self(redactor.redact(raw))
    }

    /// The masked text.
    #[must_use]
    pub fn as_str(&self) -> &str {
        &self.0
    }
}

impl fmt::Display for RedactedText {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str(&self.0)
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    /// Masks the one token the tests use.
    pub(crate) struct MaskToken;

    impl Redactor for MaskToken {
        fn redact(&self, text: &str) -> String {
            text.replace("ghp_token", "[REDACTED]")
        }
    }

    #[test]
    fn the_raw_text_is_masked_on_the_way_in() {
        let text = RedactedText::new("bad token ghp_token", &MaskToken);
        assert_eq!(text.as_str(), "bad token [REDACTED]");
        assert_eq!(text.to_string(), "bad token [REDACTED]");
        assert_eq!(serde_json::to_string(&text).unwrap(), "\"bad token [REDACTED]\"");
    }
}
