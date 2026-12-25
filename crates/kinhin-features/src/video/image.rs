//! The container image with the video tool. `VideoImage.swift`.

/// Where every release publishes it.
const REPOSITORY: &str = "ghcr.io/rabinapps/kinhin-video";
/// The version of a build that nobody released, and the image that goes with it: the one of the main branch.
const UNRELEASED: &str = "0.0.0";
const NEWEST: &str = "edge";

/// The variable with another image.
pub const IMAGE_VARIABLE: &str = "KINHIN_VIDEO_IMAGE";

/// The image to run: `chosen` with a flag, else that of [`IMAGE_VARIABLE`], else the one released with this `version`.
#[must_use]
pub fn video_image(chosen: Option<&str>, variable: Option<&str>, version: &str) -> String {
    let named = [chosen, variable].into_iter().flatten().find(|name| !name.is_empty());
    let tag = if version == UNRELEASED { NEWEST } else { version };
    named.map_or_else(|| format!("{REPOSITORY}:{tag}"), str::to_owned)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `VideoTests.testImageReferencePrefersTheFlagThenTheEnvironmentThenTheReleasedImage`
    #[test]
    fn the_flag_counts_before_the_variable_and_that_before_the_release() {
        assert_eq!(video_image(Some("mine:1"), Some("env:2"), "1.2.3"), "mine:1");
        assert_eq!(video_image(Some(""), Some("env:2"), "1.2.3"), "env:2");
        let released = "ghcr.io/rabinapps/kinhin-video:1.2.3";
        assert_eq!(video_image(None, Some(""), "1.2.3"), released);
        assert_eq!(video_image(None, None, "0.0.0"), "ghcr.io/rabinapps/kinhin-video:edge");
    }
}
