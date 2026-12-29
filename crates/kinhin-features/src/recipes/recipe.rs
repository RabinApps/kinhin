//! What an image is made from.

use kinhin_domain::{HostOs, LinuxPlatform, RuntimeId, ToolchainsConfig};
use serde::{Deserialize, Serialize};

/// Enough for another machine to make the same image itself. It holds no part of the image.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Recipe {
    /// What runs the image.
    pub runtime: RecipeRuntime,
    /// The system in it.
    pub guest: RecipeGuest,
    /// The published image it is made from.
    pub base: RecipeBase,
    /// Only for `container` and `docker`.
    pub platform: Option<LinuxPlatform>,
    /// The labels of its runners.
    pub labels: Vec<String>,
    /// The toolchains in it.
    pub toolchains: Option<ToolchainsConfig>,
    /// Whether Docker is installed in it. Only for `container`.
    pub docker_inside: Option<bool>,
    /// The text of the setup script, which runs with administrator rights while the image is made.
    pub provision_script: Option<String>,
}

/// What runs an image.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum RecipeRuntime {
    /// Tart, on a Mac.
    Tart,
    /// Apple's `container`.
    Container,
    /// Docker.
    Docker,
}

impl RecipeRuntime {
    /// Its name in a recipe.
    #[must_use]
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Tart => "tart",
            Self::Container => "container",
            Self::Docker => "docker",
        }
    }

    /// The runtime of the fleet.
    #[must_use]
    pub const fn id(self) -> RuntimeId {
        match self {
            Self::Tart => RuntimeId::Tart,
            Self::Container => RuntimeId::AppleContainer,
            Self::Docker => RuntimeId::Docker,
        }
    }
}

/// The system in an image.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum RecipeGuest {
    /// macOS, which only Tart runs.
    MacOs,
    /// Linux.
    Linux,
}

impl RecipeGuest {
    /// The same as a system of a host.
    #[must_use]
    pub const fn os(self) -> HostOs {
        match self {
            Self::MacOs => HostOs::MacOs,
            Self::Linux => HostOs::Linux,
        }
    }
}

/// The published image that another one is made from.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct RecipeBase {
    /// `sha256:` and 64 lowercase hexadecimal digits, or `None` when the exact version is not known.
    // In the order of the alphabet, as in every document.
    #[serde(
        default,
        deserialize_with = "super::document::present",
        skip_serializing_if = "Option::is_none"
    )]
    pub digest: Option<String>,
    /// Its name, without a digest.
    pub reference: String,
}

impl RecipeBase {
    /// `reference@digest`, the form that `base_image:` takes.
    #[must_use]
    pub fn pinned(&self) -> String {
        match &self.digest {
            Some(digest) => format!("{}@{digest}", self.reference),
            None => self.reference.clone(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_guest_is_a_system() {
        let systems = [RecipeGuest::MacOs, RecipeGuest::Linux].map(RecipeGuest::os);
        assert_eq!(systems, [HostOs::MacOs, HostOs::Linux]);
    }
}
