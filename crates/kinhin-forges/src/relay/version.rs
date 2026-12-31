//! Which versions of kinhin a Relay server accepts. `RelayClientVersions.swift`.

use serde_json::Value;

/// A version such as `0.0.1-beta-9`. The order follows the fields: the numbers first, then a pre-release comes before its
/// release, then the parts of the pre-release.
#[derive(Debug, PartialEq, Eq, PartialOrd, Ord)]
struct Version {
    numbers: Vec<u64>,
    is_release: bool,
    parts: Vec<Part>,
}

/// A number comes before a word, as in semantic versioning.
#[derive(Debug, PartialEq, Eq, PartialOrd, Ord)]
enum Part {
    Number(u64),
    Word(String),
}

impl Version {
    fn parse(text: &str) -> Option<Self> {
        let text = text.strip_prefix('v').unwrap_or(text);
        let (numbers, rest) = text.split_once('-').unwrap_or((text, ""));
        let numbers: Option<Vec<u64>> = numbers.split('.').map(|number| number.parse().ok()).collect();
        let mut numbers = numbers?;
        // 1.2 is 1.2.0.
        while numbers.last() == Some(&0) {
            numbers.pop();
        }
        let parts = rest.split(['.', '-']).filter(|part| !part.is_empty());
        let parts: Vec<_> = parts
            .map(|part| part.parse().map_or_else(|_| Part::Word(part.to_owned()), Part::Number))
            .collect();
        Some(Self {
            numbers,
            is_release: parts.is_empty(),
            parts,
        })
    }
}

/// The oldest kinhin that the server with this `OpenAPI` document accepts, when that is newer than `current`. A version that
/// cannot be read is never too old.
pub(super) fn needed(document: &Value, current: &str) -> Option<String> {
    let clients = document
        .pointer("/info/x-clients")
        .or_else(|| document.get("x-clients"))?;
    let minimum = clients.pointer("/kinhin/min")?.as_str()?;
    let is_older = Version::parse(current)? < Version::parse(minimum)?;
    is_older.then(|| minimum.to_owned())
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    // RelayClientVersionsTests
    #[test]
    fn versions_sort_as_releases_do() {
        let versions = [
            "0.0.1-beta",
            "0.0.1-beta-9",
            "v0.0.1-beta-10",
            "0.0.1-rc.1",
            "0.0.1",
            "0.2",
            "0.10.0",
            "1.0.0",
        ];
        let versions = versions.map(|text| Version::parse(text).unwrap());
        assert!(versions.is_sorted_by(|a, b| a < b), "{versions:?}");
        assert_eq!(Version::parse("1.2"), Version::parse("1.2.0"));
        assert!(Version::parse("1-2") < Version::parse("1-beta"));
    }

    #[test]
    fn only_a_minimum_above_this_version_asks_for_an_update() {
        let named = |minimum: &str| json!({"info": {"x-clients": {"kinhin": {"min": minimum, "max": "1.x"}}}});
        assert_eq!(needed(&named("0.3.0"), "0.2.0").as_deref(), Some("0.3.0"));
        assert_eq!(
            needed(&json!({"x-clients": {"kinhin": {"min": "2"}}}), "1.9").as_deref(),
            Some("2")
        );
        for (document, current) in [
            (named("0.3.0"), "0.3.0"),
            (named("0.3.0"), "a build of mine"),
            (named("soon"), "0.2.0"),
            (json!({"info": {"x-clients": {"kinhin": {"min": 3}}}}), "0.2.0"),
            (json!({"info": {"x-clients": {"other": {}}}}), "0.2.0"),
            (Value::Null, "0.2.0"),
        ] {
            assert_eq!(needed(&document, current), None, "{document}");
        }
    }
}
