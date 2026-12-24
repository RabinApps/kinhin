//! The version of Linux, read as Foundation reads it (`ProcessInfo.operatingSystemVersion`).

use kinhin_domain::OsVersion;

/// The version in the release name of a kernel, such as `6.8.0-45-generic`. A part that is missing is 0.
pub(super) fn version(release: &str) -> OsVersion {
    let numbers = release.split('-').next().unwrap_or_default().split('.');
    let mut numbers = numbers.filter_map(|part| part.parse().ok());
    let mut next = || numbers.next().unwrap_or_default();
    OsVersion {
        major: next(),
        minor: next(),
        patch: next(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_version_is_what_comes_before_the_first_dash() {
        for (release, expected) in [
            ("6.8.0-45-generic", "6.8"),
            ("5.15.167.4-microsoft-standard-WSL2", "5.15.167"),
            ("6.1", "6.1"),
            ("7", "7.0"),
            ("6.12.1+deb13", "6.12"),
            ("", "0.0"),
        ] {
            assert_eq!(version(release).to_string(), expected, "{release:?}");
        }
    }
}
