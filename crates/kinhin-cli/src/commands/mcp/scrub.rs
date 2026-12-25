//! What a tool answers, without what must not reach a model or a terminal. `MCPServer.scrub`.

use kinhin_core::redact::LogRedactor;
use serde_json::Value;

use crate::commands::live::clean;

/// `value` with each of its texts and keys like that. It is done before the document is written, so that a mask cannot break
/// it.
pub(super) fn value(value: Value, redactor: &LogRedactor) -> Value {
    let clean = |text: &str| clean(text, redactor);
    match value {
        Value::String(text) => Value::String(clean(&text)),
        Value::Array(entries) => entries.into_iter().map(|entry| self::value(entry, redactor)).collect(),
        Value::Object(fields) => {
            let fields = fields.into_iter();
            fields
                .map(|(key, entry)| (clean(&key), self::value(entry, redactor)))
                .collect()
        }
        other @ (Value::Null | Value::Bool(_) | Value::Number(_)) => other,
    }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    /// `testToolOutputCarryingForgeTextIsSanitizedAndRedacted` and `testCleanPayloadKeepsItsExactBytes`
    #[test]
    fn a_document_has_no_token_and_no_control_character() {
        let redactor = LogRedactor::new().unwrap();
        let token = format!("ghp_{}", "a".repeat(36));
        let job = format!("build\u{1b}]0;x\u{7}\u{9b}31m token={token}");
        let dirty = json!({"jobs": [{"name": job}], "n": 1, token.clone(): null, "ok": true});
        let clean = value(dirty, &redactor).to_string();
        for bad in ["\\u", "\u{1b}", "\u{9b}", "ghp_aaaa"] {
            assert!(!clean.contains(bad), "{clean}");
        }
        let clean: Value = serde_json::from_str(&clean).unwrap();
        assert_eq!((&clean["n"], &clean["ok"]), (&json!(1), &json!(true)));
        let harmless = json!({"a": 1.0, "b": ["CI › build\n", {"日本": "語"}]});
        assert_eq!(value(harmless.clone(), &redactor), harmless);
    }
}
