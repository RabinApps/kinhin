//! The parts of a runtime whose runners differ: a Tart image, or a named container pool.

use std::cmp::Ordering;
use std::fmt;

use kinhin_domain::RuntimeId;

/// A runtime, one Tart image, or one named container pool: what an idle runner counts for, and what `min_idle` keeps a
/// floor of. Ordered by the runtime's name, then by image or pool.
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub struct IdleKey {
    runtime: RuntimeId,
    name: String,
}

impl IdleKey {
    /// A whole runtime. For Tart that is the base image, and for Apple container the unnamed pool of a config without
    /// `pools:`.
    #[must_use]
    pub const fn runtime(runtime: RuntimeId) -> Self {
        Self {
            runtime,
            name: String::new(),
        }
    }

    /// A Tart image. "" is the base image.
    #[must_use]
    pub fn image(name: impl Into<String>) -> Self {
        Self {
            runtime: RuntimeId::Tart,
            name: name.into(),
        }
    }

    /// A named container pool.
    #[must_use]
    pub fn container_pool(name: impl Into<String>) -> Self {
        Self {
            runtime: RuntimeId::AppleContainer,
            name: name.into(),
        }
    }

    /// The runtime it is on.
    #[must_use]
    pub const fn on(&self) -> RuntimeId {
        self.runtime
    }

    /// The Tart image or the container pool; `None` for the base image and for a whole runtime.
    #[must_use]
    pub fn name(&self) -> Option<&str> {
        Some(self.name.as_str()).filter(|name| !name.is_empty())
    }

    pub(super) fn member(&self) -> Member<'_> {
        Member::new(self.runtime, &self.name)
    }
}

impl PartialOrd for IdleKey {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

impl Ord for IdleKey {
    fn cmp(&self, other: &Self) -> Ordering {
        (self.runtime.as_str(), &self.name).cmp(&(other.runtime.as_str(), &other.name))
    }
}

impl fmt::Display for IdleKey {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        let runtime = self.runtime.as_str();
        if self.name.is_empty() {
            formatter.write_str(runtime)
        } else {
            write!(formatter, "{runtime}/{}", self.name)
        }
    }
}

/// An [`IdleKey`] that borrows its name.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct Member<'a> {
    pub(super) runtime: RuntimeId,
    /// The Tart image or the container pool; "" for the base image, and on a runtime without members.
    pub(super) name: &'a str,
}

impl<'a> Member<'a> {
    pub(super) const fn new(runtime: RuntimeId, name: &'a str) -> Self {
        Self { runtime, name }
    }

    pub(super) fn to_key(self) -> IdleKey {
        IdleKey {
            runtime: self.runtime,
            name: self.name.to_owned(),
        }
    }

    /// Whether this is a named container pool.
    pub(super) fn is_container_pool(self) -> bool {
        self.runtime == RuntimeId::AppleContainer && !self.name.is_empty()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_key_reads_as_its_runtime_and_member() {
        assert_eq!(IdleKey::container_pool("big").to_string(), "appleContainer/big");
        assert_eq!(IdleKey::image("xcode").to_string(), "tart/xcode");
        assert_eq!(
            IdleKey::runtime(RuntimeId::AppleContainer).to_string(),
            "appleContainer"
        );
    }

    #[test]
    fn keys_are_ordered_by_the_names_of_their_runtimes() {
        let mut keys = [
            IdleKey::image("a"),
            IdleKey::image(""),
            IdleKey::runtime(RuntimeId::Host),
            IdleKey::runtime(RuntimeId::Docker),
            IdleKey::container_pool("z"),
        ];
        keys.sort();
        assert_eq!(
            keys.map(|key| key.to_string()),
            ["appleContainer/z", "docker", "host", "tart", "tart/a"]
        );
        assert!(IdleKey::image("a") < IdleKey::image("b"));
        assert_eq!(
            (IdleKey::image("a").name(), IdleKey::image("").name()),
            (Some("a"), None)
        );
        assert_eq!(IdleKey::image("a").on(), RuntimeId::Tart);
    }
}
