//! Reading a server's JSON.

use std::fmt;

use kinhin_domain::ForgeId;
use serde::de::DeserializeOwned;
use serde::{Deserialize, Deserializer};
use serde_json::Value;
use serde_json::error::Category;

use crate::Error;

/// Where a server's JSON stops being what was asked for. It leaves out what `serde_json` quotes from the document, which
/// can be a token the server has just made and nobody has registered for masking yet.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct JsonError {
    problem: &'static str,
    line: usize,
    column: usize,
}

impl fmt::Display for JsonError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(
            formatter,
            "{} at line {}, column {}",
            self.problem, self.line, self.column
        )
    }
}

impl std::error::Error for JsonError {}

impl From<serde_json::Error> for JsonError {
    fn from(error: serde_json::Error) -> Self {
        Self {
            problem: match error.classify() {
                Category::Io | Category::Syntax => "not valid JSON",
                Category::Data => "JSON of an unexpected shape",
                Category::Eof => "JSON that is cut off",
            },
            line: error.line(),
            column: error.column(),
        }
    }
}

/// Reads `body` as a `T`. `what` names the answer in the error.
pub(crate) fn decode<T: DeserializeOwned>(forge: ForgeId, what: &'static str, body: &[u8]) -> Result<T, Error> {
    serde_json::from_slice(body).map_err(|error| Error::Decoding {
        forge,
        what,
        source: error.into(),
    })
}

/// For a field that is only shown and whose type differs between server versions: a value of another type counts as
/// missing, instead of making the whole answer unreadable.
pub(crate) fn lenient<'de, D, T>(deserializer: D) -> Result<Option<T>, D::Error>
where
    D: Deserializer<'de>,
    T: DeserializeOwned,
{
    let value = Value::deserialize(deserializer)?;
    Ok(T::deserialize(value).ok())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[derive(Debug, Deserialize)]
    struct Entry {
        id: i64,
        #[serde(default, deserialize_with = "lenient")]
        title: Option<String>,
    }

    fn entry(json: &str) -> Result<Entry, Error> {
        decode(ForgeId::Gitea, "entry", json.as_bytes())
    }

    #[test]
    fn a_lenient_field_of_another_type_counts_as_missing() {
        for (json, title) in [
            (r#"{"id":1,"title":"a"}"#, Some("a")),
            (r#"{"id":1,"title":{"a":[1]}}"#, None),
            (r#"{"id":1,"title":null}"#, None),
            (r#"{"id":1}"#, None),
        ] {
            let entry = entry(json).unwrap();
            assert_eq!((entry.id, entry.title.as_deref()), (1, title), "{json}");
        }
    }

    // GiteaClientTests.testTasksSurfaceDecodingFailure, the message.
    #[test]
    fn an_error_says_where_and_never_quotes_the_document() {
        for (json, problem) in [
            ("<html>", "not valid JSON at line 1, column 1"),
            (
                r#"{"id":1,"title":["secret""#,
                "JSON that is cut off at line 1, column 25",
            ),
            (
                "{\n\"id\":\"secret\"}",
                "JSON of an unexpected shape at line 2, column 13",
            ),
            ("", "JSON that is cut off at line 1, column 0"),
        ] {
            let error = entry(json).unwrap_err();
            assert_eq!(
                error.to_string(),
                format!("Could not decode Gitea response: entry: {problem}")
            );
            assert!(!format!("{error:?}").contains("secret"), "{error:?}");
        }
    }
}
