//! Releases of the runner agents.

use std::borrow::Cow;

use serde::Deserialize;

use crate::BootstrapError;

/// The version of a runner release, without its leading `v`. It becomes part of scripts and download URLs, so only a
/// plain dotted version with an optional `-pre.release` is one.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RunnerVersion(Cow<'static, str>);

/// Where GitLab's API lists the newest releases of its runner, for [`RunnerVersion::newest_of_gitlab`]. Fixes for older
/// versions are often published last, so `permalink/latest` is not the newest version.
pub const GITLAB_RUNNER_FEED: &str = "/projects/gitlab-org%2Fgitlab-runner/releases?per_page=50";

impl RunnerVersion {
    /// The Gitea runner to install when the release feed cannot be read. Its commit is pinned too.
    pub const PINNED_GITEA: Self = Self(Cow::Borrowed("3.5.0"));

    /// The same for GitHub's runner. GitHub refuses a runner that is some weeks older than its newest one, so this has to be
    /// raised often: 2.339.1 is of 2026-12-16.
    pub const PINNED_GITHUB: Self = Self(Cow::Borrowed("2.339.1"));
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

    /// The highest finished version in the answer to [`GITLAB_RUNNER_FEED`].
    ///
    /// # Errors
    /// Why there is none.
    pub fn newest_of_gitlab(feed: &[u8]) -> Result<Self, String> {
        #[derive(Deserialize)]
        struct Release {
            tag_name: String,
        }
        let releases: Vec<Release> = serde_json::from_slice(feed).map_err(|error| error.to_string())?;
        let versions = releases.iter().filter_map(|release| {
            let version = Self::new(release.tag_name.strip_prefix('v')?).ok()?;
            // A version that is not finished has a dash, so it has no numbers here.
            let numbers: Result<Vec<u64>, _> = version.as_str().split('.').map(str::parse).collect();
            Some((numbers.ok()?, version))
        });
        let newest = versions.max_by(|(left, _), (right, _)| left.cmp(right));
        newest
            .map(|(_, version)| version)
            .ok_or_else(|| "no release has a stable v-prefixed version".to_owned())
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

    #[test]
    fn the_newest_runner_of_gitlab_is_the_highest_version_not_the_last_one_published() {
        let newest = |tags: &[&str]| {
            let releases: Vec<_> = tags.iter().map(|tag| serde_json::json!({ "tag_name": tag })).collect();
            RunnerVersion::newest_of_gitlab(&serde_json::to_vec(&releases).unwrap())
        };
        for (tags, expected) in [
            // As published on 2026-12-16.
            (vec!["v19.5.6", "v19.6.3", "v19.7.0", "v19.5.5"], "19.7.0"),
            (vec!["v19.9.1", "v19.10.0"], "19.10.0"),
            (vec!["v20.0.0-rc1", "21.0.0", "vnightly", "v19.7.0"], "19.7.0"),
        ] {
            assert_eq!(newest(&tags).unwrap().as_str(), expected, "{tags:?}");
        }
        for tags in [vec![], vec!["v20.0.0-rc1"], vec!["v99999999999999999999.0"]] {
            let why = newest(&tags).unwrap_err();
            assert_eq!(why, "no release has a stable v-prefixed version", "{tags:?}");
        }
        let why = RunnerVersion::newest_of_gitlab(b"<html>").unwrap_err();
        assert!(why.starts_with("expected value"), "{why}");
    }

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
