//! What a Linux image is made from. `LinuxBaseImage.swift`.

use kinhin_domain::DockerPlatform;

/// The base when neither the config nor a flag names one. The install scripts use `apt-get`, so every base has to be
/// Debian or Ubuntu.
pub const DEFAULT_BASE_IMAGE: &str = "ubuntu:24.04";
/// The same for Windows containers. A PC runs images of its own version of Windows and of older ones, so this is not the
/// newest. The install scripts are for Windows PowerShell, which Nano Server has not.
pub const DEFAULT_WINDOWS_BASE_IMAGE: &str = "mcr.microsoft.com/windows/servercore:ltsc2022";

/// The image that another one is made from.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BaseImage {
    /// Its name, as the user wrote it.
    pub reference: String,
    /// The version to take, when it is not whatever the name stands for on this machine: `sha256:…`.
    pub digest: Option<String>,
}

impl BaseImage {
    /// The first of `candidates` that is not blank, or [`DEFAULT_BASE_IMAGE`].
    #[must_use]
    pub fn choose(candidates: &[Option<&str>]) -> Self {
        Self::choose_or(candidates, DEFAULT_BASE_IMAGE)
    }

    /// The same for containers of this `platform`, which has a default of its own.
    #[must_use]
    pub fn choose_for(platform: DockerPlatform, candidates: &[Option<&str>]) -> Self {
        let usual = if platform.is_windows() {
            DEFAULT_WINDOWS_BASE_IMAGE
        } else {
            DEFAULT_BASE_IMAGE
        };
        Self::choose_or(candidates, usual)
    }

    fn choose_or(candidates: &[Option<&str>], usual: &str) -> Self {
        let mut named = candidates.iter().flatten().map(|name| name.trim());
        let reference = named.find(|name| !name.is_empty()).unwrap_or(usual);
        Self {
            reference: reference.to_owned(),
            digest: None,
        }
    }

    /// What `docker run` is told to start.
    pub(crate) fn argument(&self) -> String {
        match &self.digest {
            Some(digest) => format!("{}@{digest}", self.reference),
            None => self.reference.clone(),
        }
    }
}

/// Why `reference` cannot be a base, or `None`. It becomes an argument of a command, where it must not be an option.
#[must_use]
pub fn base_image_problem(reference: &str) -> Option<&'static str> {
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

#[cfg(test)]
mod tests {
    use super::*;

    // LinuxBaseImageTests
    #[test]
    fn a_flag_wins_over_the_config_and_blank_is_nothing() {
        let choose = |candidates: &[Option<&str>]| BaseImage::choose(candidates).reference;
        assert_eq!(choose(&[Some("debian:13"), Some("ubuntu:22.04")]), "debian:13");
        assert_eq!(choose(&[Some("  "), Some(" ubuntu:22.04 ")]), "ubuntu:22.04");
        let windows =
            |candidates: &[Option<&str>]| BaseImage::choose_for(DockerPlatform::WindowsAmd64, candidates).reference;
        assert_eq!(windows(&[Some("mine")]), "mine");
        assert_eq!(windows(&[None]), "mcr.microsoft.com/windows/servercore:ltsc2022");
        assert_eq!(choose(&[None, None]), "ubuntu:24.04");
    }

    #[test]
    fn a_base_must_be_one_plain_word() {
        assert_eq!(base_image_problem(""), Some("must not be empty"));
        assert_eq!(base_image_problem("--privileged"), Some("must not start with '-'"));
        assert_eq!(base_image_problem("a b"), Some("must not contain spaces"));
        assert_eq!(base_image_problem("ghcr.io/me/base:1"), None);
    }
}
