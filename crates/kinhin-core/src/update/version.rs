//! The versions of releases. `ReleaseVersion.swift`.

use std::fmt;

/// A stable release sorts after every beta of the same three numbers, as `scripts/bundle-version.sh` has it.
const STABLE: u64 = 9_999;

/// The version of a release, `X.Y.Z` or `X.Y.Z-beta-N`. A later one is greater: beta 10 comes after beta 9.
#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub struct ReleaseVersion {
    /// First, because the order follows the fields.
    order: Vec<u64>,
    text: String,
}

impl ReleaseVersion {
    /// Reads `text`, which can start with a `v`. `None` when it is no version of a release.
    #[must_use]
    pub fn parse(text: &str) -> Option<Self> {
        let text = text.strip_prefix('v').unwrap_or(text);
        let (numbers, beta) = match text.split_once("-beta-") {
            Some((numbers, beta)) => (numbers, Some(beta)),
            None => (text, None),
        };
        let order: Option<Vec<_>> = numbers.split('.').chain(beta).map(number).collect();
        let mut order = order.filter(|_| numbers.split('.').count() == 3)?;
        if beta.is_none() {
            order.push(STABLE);
        }
        Some(Self {
            order,
            text: text.to_owned(),
        })
    }

    /// The tag of the release.
    #[must_use]
    pub fn tag(&self) -> String {
        format!("v{}", self.text)
    }
}

/// Only digits: `+1` is a number for Rust, too.
fn number(text: &str) -> Option<u64> {
    let is_plain = text.bytes().all(|byte| byte.is_ascii_digit());
    text.parse().ok().filter(|_| is_plain)
}

impl fmt::Display for ReleaseVersion {
    fn fmt(&self, text: &mut fmt::Formatter<'_>) -> fmt::Result {
        text.write_str(&self.text)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `ReleaseVersionTests`
    #[test]
    fn a_later_release_is_greater() {
        let versions = [
            "0.0.1-beta-9",
            "0.0.1-beta-10",
            "0.0.1",
            "0.0.2-beta-1",
            "0.1.0",
            "0.10.0",
            "1.0.0",
        ];
        let versions = versions.map(|text| ReleaseVersion::parse(text).unwrap());
        assert!(versions.is_sorted_by(|a, b| a < b));
        let tagged = ReleaseVersion::parse("v0.1.0").unwrap();
        assert_eq!((tagged.to_string(), tagged.tag()), ("0.1.0".into(), "v0.1.0".into()));
        assert_eq!(tagged, versions[4]);
    }

    #[test]
    fn anything_else_is_no_version() {
        for text in [
            "",
            "1.2",
            "1.2.3.4",
            "1.2.x",
            "1.2.+3",
            "1..3",
            "1.2.3-beta-",
            "1.2.3-beta-1-beta-2",
            "1.2.3-rc-1",
            "1.2.3/../../x",
            "99999999999999999999.0.0",
        ] {
            assert_eq!(ReleaseVersion::parse(text), None, "{text}");
        }
    }
}
