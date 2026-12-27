//! What an image for Tart is made from. `TartBaseImage.swift` and `ImagePreparer+BakedDigest.swift`.

use kinhin_domain::HostOs;

/// Cirrus Labs publishes images for Tart with macOS and with Linux. Each has a user `admin` whom kinhin can reach.
const REPOSITORY: &str = "ghcr.io/cirruslabs/";
/// The base when the config names none.
const DEFAULT: &str = "macos-tahoe-base";
const MACOS: [&str; 4] = ["golden-gate", "tahoe", "sequoia", "sonoma"];
const FLAVORS: [&str; 3] = ["base", "vanilla", "xcode"];
const LINUX: [&str; 3] = ["ubuntu", "debian", "fedora"];

/// What a VM image is made from: an image in a registry, or another VM on this Mac.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TartBase {
    /// Its name, as the user wrote it, without a digest. Only that of an image in a registry has a `/`.
    pub reference: String,
    /// The version of it to take, when it is fixed to one: `sha256:…`.
    pub digest: Option<String>,
}

impl TartBase {
    /// Exactly `name`.
    #[must_use]
    pub fn new(name: &str) -> Self {
        let (reference, digest) = name.split_once('@').unzip();
        Self {
            reference: reference.unwrap_or(name).to_owned(),
            digest: digest.map(str::to_owned),
        }
    }

    /// What `base_image` in the config stands for. The short name of an image that Cirrus Labs publishes is that image. Any
    /// other name without a `/` is a VM on this Mac. Swift takes the default image for one that it does not know.
    #[must_use]
    pub fn configured(name: Option<&str>) -> Self {
        let name = name.unwrap_or(DEFAULT);
        if is_published(name) {
            Self::new(&format!("{REPOSITORY}{name}:latest"))
        } else {
            Self::new(name)
        }
    }

    /// Whether Cirrus Labs publishes it: `isKnownSource` in Swift. Any version of their macOS images counts, also one whose
    /// tag is gone.
    #[must_use]
    pub fn is_known(&self) -> bool {
        self.reference.strip_prefix(REPOSITORY).is_some_and(|name| {
            let is_pinned = self.digest.is_some() && name.starts_with("macos-");
            is_pinned || name.strip_suffix(":latest").is_some_and(is_published)
        })
    }

    /// The system in it, when it is one that Cirrus Labs publishes.
    #[must_use]
    pub fn system(&self) -> Option<HostOs> {
        let name = self.reference.strip_prefix(REPOSITORY)?.strip_suffix(":latest")?;
        let system = if LINUX.contains(&name) {
            HostOs::Linux
        } else {
            HostOs::MacOs
        };
        is_published(name).then_some(system)
    }

    /// Whether the same name can be another image tomorrow: `isMutableTag` in Swift.
    #[must_use]
    pub fn drifts(&self) -> bool {
        let has_tag = untagged(&self.reference) != self.reference;
        self.digest.is_none() && !self.is_local() && (!has_tag || self.reference.ends_with(":latest"))
    }

    /// Whether it is another VM on this Mac.
    pub(crate) fn is_local(&self) -> bool {
        !self.reference.contains('/')
    }

    /// What Tart is told: the version `digest`, if that is known. Tart takes no name with both a tag and a digest.
    pub(crate) fn argument(&self, digest: Option<&str>) -> String {
        digest.map_or_else(
            || self.reference.clone(),
            |digest| format!("{}@{digest}", untagged(&self.reference)),
        )
    }
}

fn is_published(name: &str) -> bool {
    let is_macos = |name: &str| {
        let parts = name.rsplit_once('-');
        parts.is_some_and(|(series, flavor)| MACOS.contains(&series) && FLAVORS.contains(&flavor))
    };
    LINUX.contains(&name) || name.strip_prefix("macos-").is_some_and(is_macos)
}

/// `reference` without its tag. A colon before the last slash is that of a port.
fn untagged(reference: &str) -> &str {
    match reference.rsplit_once(':') {
        Some((image, tag)) if !tag.contains('/') => image,
        _ => reference,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_system_of_a_published_image_is_known() {
        for (name, system) in [
            (None, Some(HostOs::MacOs)),
            (
                Some("ghcr.io/cirruslabs/macos-sonoma-xcode:latest"),
                Some(HostOs::MacOs),
            ),
            (Some("ubuntu"), Some(HostOs::Linux)),
            (Some("ghcr.io/cirruslabs/fedora:latest@sha256:aa"), Some(HostOs::Linux)),
            (Some("ghcr.io/cirruslabs/macos-sonoma-xcode:16"), None),
            (Some("ghcr.io/cirruslabs/other:latest"), None),
            (Some("ghcr.io/me/ubuntu:latest"), None),
            (Some("my-vm"), None),
        ] {
            assert_eq!(TartBase::configured(name).system(), system, "{name:?}");
        }
    }

    // TartBaseImageTests
    #[test]
    fn a_short_name_is_a_published_image_and_any_other_one_a_vm() {
        for (name, expected) in [
            (None, "ghcr.io/cirruslabs/macos-tahoe-base:latest"),
            (
                Some("macos-golden-gate-xcode"),
                "ghcr.io/cirruslabs/macos-golden-gate-xcode:latest",
            ),
            (Some("ubuntu"), "ghcr.io/cirruslabs/ubuntu:latest"),
            (Some("macos-tahoe"), "macos-tahoe"),
            (Some("macos-ventura-base"), "macos-ventura-base"),
            (Some("macos-tahoe-big"), "macos-tahoe-big"),
            (Some("macos-x"), "macos-x"),
            (Some("xcode-base"), "xcode-base"),
            (Some("me/base:1"), "me/base:1"),
        ] {
            let base = TartBase::configured(name);
            assert_eq!((base.reference.as_str(), base.digest), (expected, None));
        }
        assert!(TartBase::new("ubuntu").is_local());
        assert!(!TartBase::configured(Some("ubuntu")).is_local());
    }

    // TartBaseImageTests on isKnownSource and isMutableTag
    #[test]
    fn a_published_image_is_known_and_a_latest_one_drifts() {
        for (name, is_known, drifts) in [
            ("macos-tahoe-base", true, true),
            ("ghcr.io/cirruslabs/ubuntu:latest", true, true),
            ("ghcr.io/cirruslabs/ubuntu:latest@sha256:aa", true, false),
            ("ghcr.io/cirruslabs/macos-tahoe-xcode:26@sha256:aa", true, false),
            ("ghcr.io/cirruslabs/macos-tahoe-xcode:26", false, false),
            ("ghcr.io/cirruslabs/arch:latest", false, true),
            ("localhost:5000/base", false, true),
            ("me/base:1", false, false),
            ("my-vm", false, false),
        ] {
            let base = TartBase::configured(Some(name));
            assert_eq!((base.is_known(), base.drifts()), (is_known, drifts), "{name}");
        }
    }

    #[test]
    fn a_version_takes_the_place_of_the_tag() {
        for (name, expected) in [
            ("ghcr.io/x/base:latest", "ghcr.io/x/base@sha256:aa"),
            ("ghcr.io/x/base", "ghcr.io/x/base@sha256:aa"),
            ("localhost:5000/base", "localhost:5000/base@sha256:aa"),
            ("base", "base@sha256:aa"),
        ] {
            let base = TartBase::new(name);
            assert_eq!(base.argument(Some("sha256:aa")), expected);
            assert_eq!(base.argument(None), name);
        }
        let pinned = TartBase::new("ghcr.io/x/base:latest@sha256:bb");
        assert_eq!(pinned.reference, "ghcr.io/x/base:latest");
        assert_eq!(pinned.digest.as_deref(), Some("sha256:bb"));
    }
}
