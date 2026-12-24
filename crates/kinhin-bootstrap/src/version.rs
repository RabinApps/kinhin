//! Releases of the runner agents.

use std::borrow::Cow;

use crate::BootstrapError;

/// The version of a runner release, without its leading `v`. It becomes part of scripts and download URLs, so only a
/// plain dotted version with an optional `-pre.release` is one.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RunnerVersion(Cow<'static, str>);

impl RunnerVersion {
    /// The Gitea runner to install when the release feed cannot be read. Its commit is pinned too.
    pub const PINNED_GITEA: Self = Self(Cow::Borrowed("3.5.0"));

    /// The same for GitHub's runner.
    pub const PINNED_GITHUB: Self = Self(Cow::Borrowed("2.325.0"));
    /// The same for GitLab's runner.
    pub const PINNED_GITLAB: Self = Self(Cow::Borrowed("19.4.1"));
    /// The same for Buildkite's agent.
    pub const PINNED_BUILDKITE: Self = Self(Cow::Borrowed("4.0.9"));
    /// The same for the Azure Pipelines agent.
    pub const PINNED_AZURE: Self = Self(Cow::Borrowed("5.279.0"));

    /// The only one of Bitbucket's runner: Atlassian has no list of releases that a program could read. Its digest is
    /// pinned too.
    pub const PINNED_BITBUCKET: Self = Self(Cow::Borrowed("6.0.8"));

    /// Checks a version from a release feed.
    ///
    /// # Errors
    /// [`BootstrapError::InvalidVersion`] unless it is two or more numbers with dots between them, optionally followed
    /// by `-` and letters, digits and dots.
    pub fn new(version: &str) -> Result<Self, BootstrapError> {
        let (numbers, pre_release) = version
            .split_once('-')
            .map_or((version, None), |(numbers, rest)| (numbers, Some(rest)));
        let is_number = |part: &str| !part.is_empty() && part.bytes().all(|byte| byte.is_ascii_digit());
        let is_plain = |part: &str| {
            let is_allowed = |byte: u8| byte.is_ascii_alphanumeric() || byte == b'.';
            !part.is_empty() && part.bytes().all(is_allowed)
        };
        if numbers.contains('.') && numbers.split('.').all(is_number) && pre_release.is_none_or(is_plain) {
            Ok(Self(Cow::Owned(version.to_owned())))
        } else {
            Err(BootstrapError::InvalidVersion(version.to_owned()))
        }
    }

    /// The version as text.
    #[must_use]
    pub fn as_str(&self) -> &str {
        &self.0
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // RunnerVersionResolver.stableTag, whose pattern is `^v[0-9]+(\.[0-9]+)+(-[A-Za-z0-9.]+)?\z` with the `v`.
    #[test]
    fn only_a_plain_dotted_version_is_accepted() {
        for version in ["3.5.0", "19.4", "1.2.3.4", "19.5.0-rc1", "4.1.0-beta.1"] {
            assert_eq!(RunnerVersion::new(version).unwrap().as_str(), version);
        }
        for version in [
            "",
            "3",
            "v3.5.0",
            "3.",
            ".5",
            "3..5",
            "3.5.0\n",
            "3.5.0-",
            "3.5.0-a-b",
            "3.5.0-$(id)",
            "3.5 .0",
            "３.5",
        ] {
            assert_eq!(
                RunnerVersion::new(version),
                Err(BootstrapError::InvalidVersion(version.to_owned()))
            );
        }
        for pinned in [
            RunnerVersion::PINNED_GITEA,
            RunnerVersion::PINNED_GITHUB,
            RunnerVersion::PINNED_GITLAB,
            RunnerVersion::PINNED_BUILDKITE,
            RunnerVersion::PINNED_AZURE,
            RunnerVersion::PINNED_BITBUCKET,
        ] {
            assert_eq!(RunnerVersion::new(pinned.as_str()), Ok(pinned));
        }
    }
}
