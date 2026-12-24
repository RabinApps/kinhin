//! References to container images.

use std::borrow::Cow;

use crate::error::Result;
use crate::text::{is_word, trim_spaces};

/// Why `reference` cannot be what an image is made from, or `None` when it can. It becomes one argument of a command,
/// so it may not read as an option or as several arguments.
pub(crate) fn problem(reference: &str) -> Option<&'static str> {
    if reference.is_empty() {
        Some("must not be empty")
    } else if reference.starts_with('-') {
        Some("must not start with '-'")
    } else if reference.contains(char::is_whitespace) {
        Some("must not contain spaces")
    } else {
        None
    }
}

/// The `base_image` of a container image, trimmed.
pub(crate) fn base_image(raw: Option<&str>, key: &str) -> Result<Option<String>> {
    let Some(base) = raw.map(trim_spaces) else {
        return Ok(None);
    };
    if let Some(problem) = problem(base) {
        invalid!("{key} {problem} (an image like ubuntu:24.04 or debian:12)");
    }
    Ok(Some(base.to_owned()))
}

/// The image a container runs, which is an argument of `container run` or `docker run`.
pub(crate) fn runner_image(image: &str, key: &str) -> Result<String> {
    let is_allowed = |c: char| c.is_ascii_alphanumeric() || "._/:@+-".contains(c);
    if !is_word(image, |c| c.is_ascii_alphanumeric(), is_allowed) {
        invalid!("{key} '{image}' is not a valid image reference (letters, digits and . _ / : @ + -; no leading dash)");
    }
    Ok(image.to_owned())
}

/// The tag a container started from `reference` runs: `:latest` when it names neither a tag nor a digest, so `runner` and
/// `runner:latest` are one image.
pub(crate) fn runnable(reference: &str) -> Cow<'_, str> {
    // A `:` before the last `/` is the port of a registry.
    let name = reference.rsplit('/').find(|part| !part.is_empty()).unwrap_or(reference);
    if reference.contains('@') || name.contains(':') {
        reference.into()
    } else {
        format!("{reference}:latest").into()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_image_without_a_tag_runs_latest() {
        for (reference, expected) in [
            ("runner", "runner:latest"),
            ("runner:latest", "runner:latest"),
            ("runner@sha256:0", "runner@sha256:0"),
            ("localhost:5000/runner", "localhost:5000/runner:latest"),
            ("localhost:5000/runner:1", "localhost:5000/runner:1"),
            ("/", "/:latest"),
        ] {
            assert_eq!(runnable(reference), expected);
        }
    }
}
