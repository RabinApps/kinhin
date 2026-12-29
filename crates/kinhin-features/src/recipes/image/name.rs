//! The name of an image, in the two spellings that the runtimes use. `RecipeImageName.swift`.

use super::RecipeImageError;
use super::error::unusable;
use crate::recipes::pattern::{Pattern, is_match, pattern};
use crate::recipes::visible;

/// A registry with a port, folders, and a tag. Not a digest: an image that gets one keeps it from another.
static NAME: Pattern = pattern!(
    "^[a-z0-9][A-Za-z0-9.-]*(?::[0-9]+/[a-z0-9._-]+)?(?:/?[a-z0-9._-]+)*(?::[A-Za-z0-9_][A-Za-z0-9_.-]{0,127})?$"
);

#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct ImageName {
    /// With its tag: `kinhin-ci:latest`.
    pub(super) tagged: String,
    /// With its registry too, as a runtime keeps it: `docker.io/library/kinhin-ci:latest`.
    pub(super) full: String,
    pub(super) tag: String,
}

impl ImageName {
    /// It becomes an argument and goes into JSON, so it is checked.
    pub(super) fn new(name: &str) -> Result<Self, RecipeImageError> {
        if name.len() > 255 || !is_match(&NAME, name) {
            let name = visible(name);
            return Err(unusable(format!("'{name}' can't be the name of an image here")));
        }
        // A colon before the last slash is that of a port.
        let tagged = name.rsplit_once(':').filter(|(_, tag)| !tag.contains('/'));
        let (repository, tag) = tagged.unwrap_or((name, "latest"));
        let tagged = format!("{repository}:{tag}");
        let full = match repository.split_once('/') {
            None => format!("docker.io/library/{tagged}"),
            Some((first, _)) if first.contains(['.', ':']) || first == "localhost" => tagged.clone(),
            Some(_) => format!("docker.io/{tagged}"),
        };
        Ok(Self {
            tagged,
            full,
            tag: tag.to_owned(),
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_name_has_two_spellings() {
        for (name, tagged, full) in [
            ("kinhin-ci", "kinhin-ci:latest", "docker.io/library/kinhin-ci:latest"),
            ("acme/ci:v2", "acme/ci:v2", "docker.io/acme/ci:v2"),
            ("ghcr.io/acme/ci", "ghcr.io/acme/ci:latest", "ghcr.io/acme/ci:latest"),
            ("localhost/ci", "localhost/ci:latest", "localhost/ci:latest"),
            ("localhost:5000/ci:1", "localhost:5000/ci:1", "localhost:5000/ci:1"),
            (
                "localhost:5000/ci",
                "localhost:5000/ci:latest",
                "localhost:5000/ci:latest",
            ),
        ] {
            let read = ImageName::new(name).unwrap();
            assert_eq!((read.tagged.as_str(), read.full.as_str()), (tagged, full));
        }
        let digest = format!("ci@sha256:{}", "a".repeat(64));
        for name in [
            "",
            "-o",
            "--help",
            "a b",
            &digest,
            "a\nb",
            "ci\n",
            "/ci",
            "ci:",
            &"a".repeat(256),
        ] {
            assert!(ImageName::new(name).is_err(), "{name}");
        }
    }
}
